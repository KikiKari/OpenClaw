// abstraction-provenance: {"artifact_sha256": "682ab4cb773af237078475386fb05e1e3e57b51f519411c581380394c66fe8e5", "source_sha256": "d5650cfb8db68c031d8713854213c5cf622d344b7896036c45c4dbb2560b1314", "target_language": "cpp"}
// run-bundled-extension-oxlint.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-bundled-extension-oxlint.mjs
// Erzeugt: 2026-12-14 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <random>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

#include <sys/wait.h>

namespace fs = std::filesystem;

struct RunExtensionOxlintOptions {
    std::vector<std::string> roots;
    std::string toolName;
    std::string lockName;
    std::string tempDirPrefix;
    std::string emptyMessage;
};

static std::string shellQuote(const std::string& value) {
    std::string out = "'";
    for (char c : value) {
        if (c == '\'') {
            out += "'\\''";
        } else {
            out += c;
        }
    }
    out += "'";
    return out;
}

static bool commandExists(const std::string& name) {
    std::string cmd = "command -v " + shellQuote(name) + " >/dev/null 2>&1";
    return std::system(cmd.c_str()) == 0;
}

static int runCommand(const std::string& command) {
    std::string full = command + " 2>&1";
    FILE* pipe = popen(full.c_str(), "r");
    if (!pipe) {
        return -1;
    }
    char buffer[4096];
    while (std::fgets(buffer, sizeof(buffer), pipe) != nullptr) {
        std::cout << buffer;
    }
    int status = pclose(pipe);
    if (status == -1) {
        return -1;
    }
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    return status;
}

static std::vector<fs::path> collectFiles(const std::vector<std::string>& roots) {
    std::vector<fs::path> files;
    for (const auto& root : roots) {
        std::error_code ec;
        if (!fs::exists(fs::path(root), ec) || ec) {
            continue;
        }
        fs::recursive_directory_iterator it(
            fs::path(root),
            fs::directory_options::skip_permission_denied,
            ec);
        fs::recursive_directory_iterator end;
        while (it != end) {
            if (ec) {
                ec.clear();
                it.increment(ec);
                continue;
            }
            std::error_code fileEc;
            if (it->is_regular_file(fileEc) && !fileEc) {
                files.push_back(it->path());
            }
            it.increment(ec);
        }
    }
    std::sort(files.begin(), files.end());
    return files;
}

class FileLock {
public:
    explicit FileLock(const std::string& name) {
        path_ = fs::temp_directory_path() / (name + ".lock");
        for (int attempt = 0; attempt < 600; ++attempt) {
            std::error_code ec;
            if (fs::create_directory(path_, ec) && !ec) {
                locked_ = true;
                return;
            }
            std::this_thread::sleep_for(std::chrono::milliseconds(100));
        }
        throw std::runtime_error("Could not acquire lock: " + path_.string());
    }

    ~FileLock() {
        if (locked_) {
            std::error_code ec;
            fs::remove_all(path_, ec);
        }
    }

    FileLock(const FileLock&) = delete;
    FileLock& operator=(const FileLock&) = delete;

private:
    fs::path path_;
    bool locked_ = false;
};

static fs::path makeTempDir(const std::string& prefix) {
    fs::path base = fs::temp_directory_path();
    std::random_device rd;
    std::mt19937_64 generator(rd());
    for (int attempt = 0; attempt < 100; ++attempt) {
        fs::path candidate = base / (prefix + std::to_string(generator()));
        std::error_code ec;
        if (fs::create_directory(candidate, ec) && !ec) {
            return candidate;
        }
    }
    throw std::runtime_error("Could not create temporary directory");
}

static int runExtensionOxlint(const RunExtensionOxlintOptions& options) {
    std::vector<fs::path> files = collectFiles(options.roots);
    if (files.empty()) {
        std::cout << options.emptyMessage << std::endl;
        return 0;
    }

    FileLock lock(options.lockName);
    fs::path tempDir = makeTempDir(options.tempDirPrefix);

    std::string tool = commandExists("oxlint") ? "oxlint" : "npx --yes oxlint";
    std::string command = tool;
    for (const auto& file : files) {
        command += " " + shellQuote(file.string());
    }

    int exitCode = runCommand(command);

    std::error_code ec;
    fs::remove_all(tempDir, ec);

    return exitCode;
}

int main() {
    RunExtensionOxlintOptions options{
        {"extensions"},
        "oxlint-bundled-extensions",
        "oxlint-bundled-extensions",
        "openclaw-bundled-extension-oxlint-",
        "No bundled extension files found."
    };
    return runExtensionOxlint(options);
}
