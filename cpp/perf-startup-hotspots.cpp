// abstraction-provenance: {"artifact_sha256": "9ca347bc9d1ae24222c7f042ae94e21840ebf1285ff488b3c32f972b504c0d18", "source_sha256": "55408b572fd0e3d68f1f7059db797774eafe6728c992409ac3d2eab75e6710aa", "target_language": "cpp"}
// perf-startup-hotspots.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/apps/android/scripts/perf-startup-hotspots.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <regex>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <unistd.h>
#include <vector>

namespace fs = std::filesystem;

static int exitCode(int status) {
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 1;
}

static bool executableOnPath(const std::string& command) {
    const char* pathEnv = std::getenv("PATH");
    const std::string path = pathEnv ? pathEnv : "";
    std::size_t begin = 0;
    while (begin <= path.size()) {
        const std::size_t end = path.find(':', begin);
        const std::string directory = path.substr(begin, end == std::string::npos ? std::string::npos : end - begin);
        const fs::path candidate = (directory.empty() ? fs::path(".") : fs::path(directory)) / command;
        if (::access(candidate.c_str(), X_OK) == 0) return true;
        if (end == std::string::npos) break;
        begin = end + 1;
    }
    return false;
}

static int runCommand(const std::vector<std::string>& args,
                      const fs::path* cwd = nullptr,
                      const fs::path* stdoutFile = nullptr,
                      const fs::path* stderrFile = nullptr,
                      bool mergeStderr = false) {
    if (args.empty()) return 1;

    pid_t pid = ::fork();
    if (pid < 0) return 1;

    if (pid == 0) {
        if (cwd && ::chdir(cwd->c_str()) != 0) _exit(126);

        if (stdoutFile) {
            int fd = ::open(stdoutFile->c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0666);
            if (fd < 0 || ::dup2(fd, STDOUT_FILENO) < 0) _exit(126);
            if (fd != STDOUT_FILENO) ::close(fd);
        }

        if (mergeStderr) {
            if (::dup2(STDOUT_FILENO, STDERR_FILENO) < 0) _exit(126);
        } else if (stderrFile) {
            int fd = ::open(stderrFile->c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0666);
            if (fd < 0 || ::dup2(fd, STDERR_FILENO) < 0) _exit(126);
            if (fd != STDERR_FILENO) ::close(fd);
        }

        std::vector<char*> argv;
        argv.reserve(args.size() + 1);
        for (const auto& arg : args) argv.push_back(const_cast<char*>(arg.c_str()));
        argv.push_back(nullptr);
        ::execvp(argv[0], argv.data());
        std::cerr << args[0] << ": " << std::strerror(errno) << '\n';
        _exit(errno == ENOENT ? 127 : 126);
    }

    int status = 0;
    while (::waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return 1;
    }
    return exitCode(status);
}

static bool captureCommand(const std::vector<std::string>& args, std::string& output, int& result) {
    int pipefd[2];
    if (::pipe(pipefd) != 0) return false;

    pid_t pid = ::fork();
    if (pid < 0) {
        ::close(pipefd[0]);
        ::close(pipefd[1]);
        return false;
    }

    if (pid == 0) {
        ::close(pipefd[0]);
        if (::dup2(pipefd[1], STDOUT_FILENO) < 0) _exit(126);
        ::close(pipefd[1]);
        std::vector<char*> argv;
        for (const auto& arg : args) argv.push_back(const_cast<char*>(arg.c_str()));
        argv.push_back(nullptr);
        ::execvp(argv[0], argv.data());
        std::cerr << args[0] << ": " << std::strerror(errno) << '\n';
        _exit(errno == ENOENT ? 127 : 126);
    }

    ::close(pipefd[1]);
    char buffer[8192];
    for (;;) {
        const ssize_t n = ::read(pipefd[0], buffer, sizeof(buffer));
        if (n > 0) output.append(buffer, static_cast<std::size_t>(n));
        else if (n == 0) break;
        else if (errno != EINTR) {
            ::close(pipefd[0]);
            return false;
        }
    }
    ::close(pipefd[0]);

    int status = 0;
    while (::waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return false;
    }
    result = exitCode(status);
    return true;
}

static void usage() {
    std::cout
        << "Usage:\n"
        << "  ./scripts/perf-startup-hotspots.sh [--package <pkg>] [--activity <activity>] [--duration <sec>] [--out <perf.data>]\n"
        << "\n"
        << "Captures startup CPU profile via simpleperf (app_profiler.py), then prints concise hotspot summaries.\n"
        << "Default package/activity target OpenClaw Android startup.\n";
}

static std::string naturalKey(const std::string& value) {
    return value;
}

static bool versionLess(const fs::path& a, const fs::path& b) {
    const std::string x = naturalKey(a.string());
    const std::string y = naturalKey(b.string());
    std::size_t i = 0, j = 0;

    while (i < x.size() && j < y.size()) {
        const bool xd = x[i] >= '0' && x[i] <= '9';
        const bool yd = y[j] >= '0' && y[j] <= '9';

        if (xd && yd) {
            std::size_t xe = i, ye = j;
            while (xe < x.size() && x[xe] >= '0' && x[xe] <= '9') ++xe;
            while (ye < y.size() && y[ye] >= '0' && y[ye] <= '9') ++ye;

            std::size_t xs = i, ys = j;
            while (xs < xe && x[xs] == '0') ++xs;
            while (ys < ye && y[ys] == '0') ++ys;

            const std::size_t xlen = xe - xs, ylen = ye - ys;
            if (xlen != ylen) return xlen < ylen;
            const int cmp = x.compare(xs, xlen, y, ys, ylen);
            if (cmp != 0) return cmp < 0;
            i = xe;
            j = ye;
        } else {
            const unsigned char xc = static_cast<unsigned char>(x[i]);
            const unsigned char yc = static_cast<unsigned char>(y[j]);
            if (xc != yc) return xc < yc;
            ++i;
            ++j;
        }
    }
    return i == x.size() && j != y.size();
}

static std::vector<std::string> readLines(const fs::path& file) {
    std::ifstream input(file);
    std::vector<std::string> lines;
    std::string line;
    while (std::getline(input, line)) {
        if (!line.empty() && line.back() == '\r') line.pop_back();
        lines.push_back(line);
    }
    return lines;
}

static std::vector<std::string> cleanCsvLines(const fs::path& file) {
    const auto lines = readLines(file);
    std::vector<std::string> cleaned;
    bool printing = false;
    for (const auto& line : lines) {
        if (line.rfind("Overhead|", 0) == 0) printing = true;
        if (printing) cleaned.push_back(line);
    }
    return cleaned;
}

static std::vector<std::string> splitPipe(const std::string& line) {
    std::vector<std::string> fields;
    std::size_t begin = 0;
    for (;;) {
        const std::size_t end = line.find('|', begin);
        fields.push_back(line.substr(begin, end == std::string::npos ? std::string::npos : end - begin));
        if (end == std::string::npos) break;
        begin = end + 1;
    }
    return fields;
}

static void printCsvSummary(const fs::path& file, std::size_t limit, bool symbols) {
    const auto lines = cleanCsvLines(file);
    std::size_t printed = 0;
    for (std::size_t i = 1; i < lines.size() && printed < limit; ++i, ++printed) {
        const auto fields = splitPipe(lines[i]);
        const std::string first = fields.size() > 0 ? fields[0] : "";
        const std::string second = fields.size() > 1 ? fields[1] : "";
        if (symbols) {
            const std::string third = fields.size() > 2 ? fields[2] : "";
            std::cout << "  " << first << "  " << second << " :: " << third << '\n';
        } else {
            std::cout << "  " << first << "  " << second << '\n';
        }
    }
}

static std::string findProgramPath(const char* argv0) {
    fs::path given(argv0 ? argv0 : "");
    std::error_code ec;

    if (given.has_parent_path()) {
        fs::path resolved = fs::canonical(given, ec);
        if (!ec) return resolved.string();
        return fs::absolute(given, ec).string();
    }

    const char* pathEnv = std::getenv("PATH");
    const std::string path = pathEnv ? pathEnv : "";
    std::size_t begin = 0;
    while (begin <= path.size()) {
        const std::size_t end = path.find(':', begin);
        const std::string directory = path.substr(begin, end == std::string::npos ? std::string::npos : end - begin);
        const fs::path candidate = (directory.empty() ? fs::path(".") : fs::path(directory)) / given;
        if (::access(candidate.c_str(), X_OK) == 0) {
            fs::path resolved = fs::canonical(candidate, ec);
            if (!ec) return resolved.string();
        }
        if (end == std::string::npos) break;
        begin = end + 1;
    }

    return fs::absolute(given, ec).string();
}

static void printTail(const fs::path& file, std::size_t count) {
    auto lines = readLines(file);
    const std::size_t start = lines.size() > count ? lines.size() - count : 0;
    for (std::size_t i = start; i < lines.size(); ++i) std::cerr << lines[i] << '\n';
}

int main(int argc, char* argv[]) {
    std::string package = "ai.openclaw.app";
    std::string activity = ".MainActivity";
    std::string duration = "10";
    std::string outputPerfData;

    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "--package" || arg == "--activity" || arg == "--duration" || arg == "--out") {
            if (i + 1 >= argc) return 1;
            const std::string value = argv[++i];
            if (arg == "--package") package = value;
            else if (arg == "--activity") activity = value;
            else if (arg == "--duration") duration = value;
            else outputPerfData = value;
        } else if (arg == "-h" || arg == "--help") {
            usage();
            return 0;
        } else {
            std::cerr << "Unknown arg: " << arg << '\n';
            usage();
            return 2;
        }
    }

    if (!executableOnPath("uv")) {
        std::cerr << "uv required but missing.\n";
        return 1;
    }
    if (!executableOnPath("adb")) {
        std::cerr << "adb required but missing.\n";
        return 1;
    }

    if (outputPerfData.empty()) {
        const auto now = std::chrono::system_clock::to_time_t(std::chrono::system_clock::now());
        std::tm local{};
        localtime_r(&now, &local);
        char timestamp[32];
        std::strftime(timestamp, sizeof(timestamp), "%Y%m%d-%H%M%S", &local);
        outputPerfData = std::string("/tmp/openclaw-startup-") + timestamp + ".perf.data";
    }

    std::string adbOutput;
    int adbStatus = 0;
    if (!captureCommand({"adb", "devices"}, adbOutput, adbStatus)) return 1;
    if (adbStatus != 0) return adbStatus;

    std::size_t deviceCount = 0;
    bool firstLine = true;
    std::size_t pos = 0;
    while (pos < adbOutput.size()) {
        const std::size_t end = adbOutput.find('\n', pos);
        std::string line = adbOutput.substr(pos, end == std::string::npos ? std::string::npos : end - pos);
        if (!line.empty() && line.back() == '\r') line.pop_back();
        if (firstLine) {
            firstLine = false;
        } else {
            std::vector<std::string> columns;
            std::size_t p = 0;
            while (p < line.size()) {
                while (p < line.size() && (line[p] == ' ' || line[p] == '\t')) ++p;
                if (p == line.size()) break;
                std::size_t q = p;
                while (q < line.size() && line[q] != ' ' && line[q] != '\t') ++q;
                columns.push_back(line.substr(p, q - p));
                p = q;
            }
            if (columns.size() >= 2 && columns[1] == "device") ++deviceCount;
        }
        if (end == std::string::npos) break;
        pos = end + 1;
    }

    if (deviceCount < 1) {
        std::cerr << "No connected Android device (adb state=device).\n";
        return 1;
    }

    std::string simpleperfDir;
    const char* ndkHome = std::getenv("ANDROID_NDK_HOME");
    const char* ndkRoot = std::getenv("ANDROID_NDK_ROOT");
    if (ndkHome && *ndkHome && fs::is_regular_file(fs::path(ndkHome) / "simpleperf/app_profiler.py")) {
        simpleperfDir = (fs::path(ndkHome) / "simpleperf").string();
    } else if (ndkRoot && *ndkRoot && fs::is_regular_file(fs::path(ndkRoot) / "simpleperf/app_profiler.py")) {
        simpleperfDir = (fs::path(ndkRoot) / "simpleperf").string();
    } else {
        const char* homeEnv = std::getenv("HOME");
        const fs::path ndkDirectory = fs::path(homeEnv ? homeEnv : "") / "Library/Android/sdk/ndk";
        std::vector<fs::path> candidates;
        std::error_code ec;
        if (fs::is_directory(ndkDirectory, ec)) {
            for (fs::directory_iterator it(ndkDirectory, ec), end; !ec && it != end; it.increment(ec)) {
                const fs::path candidate = it->path() / "simpleperf";
                if (fs::exists(candidate, ec)) candidates.push_back(candidate);
                ec.clear();
            }
        }
        std::sort(candidates.begin(), candidates.end(), versionLess);
        if (!candidates.empty() &&
            fs::is_regular_file(candidates.back() / "app_profiler.py")) {
            simpleperfDir = candidates.back().string();
        }
    }

    if (simpleperfDir.empty()) {
        std::cerr << "simpleperf not found. Set ANDROID_NDK_HOME or install NDK under ~/Library/Android/sdk/ndk/.\n";
        return 1;
    }

    const fs::path appProfiler = fs::path(simpleperfDir) / "app_profiler.py";
    const fs::path reportPy = fs::path(simpleperfDir) / "report.py";
    const fs::path ndkPath = fs::path(simpleperfDir).parent_path();

    std::string programPath = findProgramPath(argv[0]);
    fs::path scriptDir = fs::path(programPath).parent_path();
    std::error_code ec;
    scriptDir = fs::canonical(scriptDir, ec);
    if (ec) scriptDir = fs::absolute(scriptDir, ec);
    fs::path androidDir = fs::canonical(scriptDir / "..", ec);
    if (ec) androidDir = fs::absolute(scriptDir / "..", ec);

    std::string tempTemplate = "/tmp/openclaw-android-hotspots.XXXXXX";
    std::vector<char> tempBuffer(tempTemplate.begin(), tempTemplate.end());
    tempBuffer.push_back('\0');
    char* createdTemp = ::mkdtemp(tempBuffer.data());
    if (!createdTemp) {
        std::cerr << "mktemp: " << std::strerror(errno) << '\n';
        return 1;
    }
    const fs::path tempDir(createdTemp);

    const fs::path installLog = tempDir / "install.log";
    const fs::path captureLog = tempDir / "capture.log";
    const fs::path dsoCsv = tempDir / "dso.csv";
    const fs::path symbolsCsv = tempDir / "symbols.csv";
    const fs::path childrenTxt = tempDir / "children.txt";

    int result = runCommand({"./gradlew", ":app:installDebug", "--console=plain"},
                            &androidDir, &installLog, &installLog);
    if (result != 0) {
        fs::remove_all(tempDir, ec);
        return result;
    }

    const std::string recordArgs = "-e task-clock:u -f 1000 -g --duration " + duration;
    result = runCommand({"uv", "run", "--no-project", "python3", appProfiler.string(),
                         "-p", package, "-a", activity, "-o", outputPerfData,
                         "--ndk_path", ndkPath.string(), "-r", recordArgs},
                        nullptr, &captureLog, nullptr, true);
    if (result != 0) {
        std::cerr << "simpleperf capture failed. tail(capture_log):\n";
        printTail(captureLog, 120);
        fs::remove_all(tempDir, ec);
        return 1;
    }

    result = runCommand({"uv", "run", "--no-project", "python3", reportPy.string(),
                         "-i", outputPerfData, "--sort", "dso", "--csv",
                         "--csv-separator", "|", "--include-process-name", package},
                        nullptr, &dsoCsv, &(tempDir / "report-dso.err"));
    if (result != 0) {
        fs::remove_all(tempDir, ec);
        return result;
    }

    result = runCommand({"uv", "run", "--no-project", "python3", reportPy.string(),
                         "-i", outputPerfData, "--sort", "dso,symbol", "--csv",
                         "--csv-separator", "|", "--include-process-name", package},
                        nullptr, &symbolsCsv, &(tempDir / "report-symbols.err"));
    if (result != 0) {
        fs::remove_all(tempDir, ec);
        return result;
    }

    result = runCommand({"uv", "run", "--no-project", "python3", reportPy.string(),
                         "-i", outputPerfData, "--children", "--sort", "dso,symbol",
                         "-n", "--percent-limit", "0.2", "--include-process-name", package},
                        nullptr, &childrenTxt, &(tempDir / "report-children.err"));
    if (result != 0) {
        fs::remove_all(tempDir, ec);
        return result;
    }

    std::cout << "perf_data=" << outputPerfData << "\n\n";
    std::cout << "top_dso_self:\n";
    printCsvSummary(dsoCsv, 10, false);
    std::cout << "\ntop_symbols_self:\n";
    printCsvSummary(symbolsCsv, 20, true);
    std::cout << "\napp_path_clues_children:\n";

    const std::regex clue(R"(androidx\.compose|MainActivity|NodeRuntime|NodeForegroundService|SecurePrefs|WebView|libwebviewchromium)");
    const auto childLines = readLines(childrenTxt);
    std::size_t printed = 0;
    for (const auto& line : childLines) {
        if (std::regex_search(line, clue)) {
            std::cout << line << '\n';
            if (++printed >= 20) break;
        }
    }

    fs::remove_all(tempDir, ec);
    return 0;
}
