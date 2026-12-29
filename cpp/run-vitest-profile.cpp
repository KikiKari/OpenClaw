// abstraction-provenance: {"artifact_sha256": "e9bd128ea5226ff444b9eca42568a140309178d5a1672eda977d203128ecdba4", "source_sha256": "047c165dbfdfa71d13cb6cf0b23d2b60439a2e0ec23e6951411b25fd91c6dcab", "target_language": "cpp"}
// run-vitest-profile.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest-profile.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>

#ifdef _WIN32
#define NOMINMAX
#include <windows.h>
#else
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

namespace fs = std::filesystem;

struct Arguments {
    std::string mode;
    std::string outputDir;
};

struct CommandPlan {
    std::string command;
    std::vector<std::string> args;
};

static std::string trim(const std::string& value) {
    const std::string whitespace = " \t\n\r\f\v";
    const auto begin = value.find_first_not_of(whitespace);
    if (begin == std::string::npos) {
        return "";
    }
    const auto end = value.find_last_not_of(whitespace);
    return value.substr(begin, end - begin + 1);
}

Arguments parseArgs(const std::vector<std::string>& argv) {
    Arguments result;
    if (const char* envValue = std::getenv("OPENCLAW_VITEST_PROFILE_DIR")) {
        result.outputDir = trim(envValue);
    }

    for (std::size_t i = 0; i < argv.size(); ++i) {
        const std::string& arg = argv[i];
        if (arg == "--output-dir") {
            result.outputDir = i + 1 < argv.size() ? argv[i + 1] : "";
            ++i;
            continue;
        }
        if (result.mode.empty()) {
            result.mode = arg;
            continue;
        }
        throw std::runtime_error("Unknown argument: " + arg);
    }

    if (result.mode != "main" && result.mode != "runner") {
        throw std::runtime_error(
            "Usage: node scripts/run-vitest-profile.mjs <main|runner> [--output-dir <dir>]");
    }

    return result;
}

std::string resolveVitestProfileDir(const Arguments& args) {
    if (!args.outputDir.empty() && !trim(args.outputDir).empty()) {
        return fs::absolute(fs::path(args.outputDir)).lexically_normal().string();
    }

    const fs::path base = fs::temp_directory_path();
    const std::string prefix = "openclaw-vitest-" + args.mode + "-profile-";

    for (unsigned int attempt = 0; attempt < 1000; ++attempt) {
        const auto stamp = std::chrono::steady_clock::now().time_since_epoch().count();
        const fs::path candidate =
            base / (prefix + std::to_string(stamp) + "-" + std::to_string(attempt));
        std::error_code error;
        if (fs::create_directory(candidate, error)) {
            return candidate.string();
        }
        if (error && error != std::errc::file_exists) {
            throw std::runtime_error("Unable to create temporary profile directory: " +
                                     error.message());
        }
    }

    throw std::runtime_error("Unable to create temporary profile directory");
}

CommandPlan buildVitestProfileCommand(const std::string& mode,
                                      const std::string& outputDir) {
    if (mode == "main") {
        return {
            "node",
            {
                "--cpu-prof",
                "--cpu-prof-dir=" + outputDir,
                "./node_modules/vitest/vitest.mjs",
                "run",
                "--config",
                "test/vitest/vitest.unit.config.ts",
                "--no-file-parallelism",
            },
        };
    }

    return {
        "pnpm",
        {
            "vitest",
            "run",
            "--config",
            "test/vitest/vitest.unit.config.ts",
            "--no-file-parallelism",
            "--execArgv=--cpu-prof",
            "--execArgv=--cpu-prof-dir=" + outputDir,
            "--execArgv=--heap-prof",
            "--execArgv=--heap-prof-dir=" + outputDir,
        },
    };
}

#ifndef _WIN32
static int spawnAndWait(const CommandPlan& plan) {
    int errorPipe[2];
    if (pipe(errorPipe) != 0) {
        throw std::runtime_error("Unable to create process pipe");
    }

    const int flags = fcntl(errorPipe[1], F_GETFD);
    if (flags >= 0) {
        fcntl(errorPipe[1], F_SETFD, flags | FD_CLOEXEC);
    }

    const pid_t pid = fork();
    if (pid < 0) {
        close(errorPipe[0]);
        close(errorPipe[1]);
        throw std::runtime_error("Unable to start " + plan.command);
    }

    if (pid == 0) {
        close(errorPipe[0]);

        std::vector<char*> argv;
        argv.reserve(plan.args.size() + 2);
        argv.push_back(const_cast<char*>(plan.command.c_str()));
        for (const auto& arg : plan.args) {
            argv.push_back(const_cast<char*>(arg.c_str()));
        }
        argv.push_back(nullptr);

        execvp(plan.command.c_str(), argv.data());
        const int execError = errno;
        (void)write(errorPipe[1], &execError, sizeof(execError));
        _exit(127);
    }

    close(errorPipe[1]);
    int execError = 0;
    const ssize_t bytesRead = read(errorPipe[0], &execError, sizeof(execError));
    close(errorPipe[0]);

    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) {
            throw std::runtime_error("Unable to wait for " + plan.command);
        }
    }

    if (bytesRead > 0) {
        throw std::runtime_error("Unable to execute " + plan.command + ": " +
                                 std::string(std::strerror(execError)));
    }

    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    return 1;
}
#else
static std::string quoteWindowsArgument(const std::string& argument) {
    if (argument.find_first_of(" \t\n\v\"") == std::string::npos) {
        return argument;
    }

    std::string quoted = "\"";
    std::size_t backslashes = 0;
    for (char ch : argument) {
        if (ch == '\\') {
            ++backslashes;
        } else if (ch == '"') {
            quoted.append(backslashes * 2 + 1, '\\');
            quoted.push_back('"');
            backslashes = 0;
        } else {
            quoted.append(backslashes, '\\');
            backslashes = 0;
            quoted.push_back(ch);
        }
    }
    quoted.append(backslashes * 2, '\\');
    quoted.push_back('"');
    return quoted;
}

static int spawnAndWait(const CommandPlan& plan) {
    std::string commandLine;

    if (plan.command == "pnpm") {
        commandLine = "cmd.exe /d /s /c \"pnpm";
        for (const auto& arg : plan.args) {
            commandLine += " " + quoteWindowsArgument(arg);
        }
        commandLine += "\"";
    } else {
        commandLine = quoteWindowsArgument(plan.command);
        for (const auto& arg : plan.args) {
            commandLine += " " + quoteWindowsArgument(arg);
        }
    }

    STARTUPINFOA startupInfo{};
    startupInfo.cb = sizeof(startupInfo);
    PROCESS_INFORMATION processInfo{};

    if (!CreateProcessA(nullptr, commandLine.data(), nullptr, nullptr, TRUE, 0, nullptr,
                        nullptr, &startupInfo, &processInfo)) {
        throw std::runtime_error("Unable to execute " + plan.command);
    }

    CloseHandle(processInfo.hThread);
    WaitForSingleObject(processInfo.hProcess, INFINITE);

    DWORD exitCode = 1;
    if (!GetExitCodeProcess(processInfo.hProcess, &exitCode)) {
        CloseHandle(processInfo.hProcess);
        return 1;
    }
    CloseHandle(processInfo.hProcess);
    return static_cast<int>(exitCode);
}
#endif

int main(int argc, char* argv[]) {
    try {
        std::vector<std::string> commandLineArgs;
        for (int i = 1; i < argc; ++i) {
            commandLineArgs.emplace_back(argv[i]);
        }

        const Arguments parsed = parseArgs(commandLineArgs);
        const std::string outputDir = resolveVitestProfileDir(parsed);

        std::error_code directoryError;
        fs::create_directories(outputDir, directoryError);
        if (directoryError) {
            throw std::runtime_error("Unable to create output directory: " +
                                     directoryError.message());
        }

        const CommandPlan plan = buildVitestProfileCommand(parsed.mode, outputDir);
        std::cout << "[run-vitest-profile] writing " << parsed.mode
                  << " profiles to " << outputDir << std::endl;

        return spawnAndWait(plan);
    } catch (const std::exception& error) {
        std::cerr << error.what() << std::endl;
        return 1;
    }
}
