// abstraction-provenance: {"artifact_sha256": "760869bc56817902853e51b56a1369d0f16b886d159e5cb3d63af988182b13e9", "source_sha256": "d3300ba4e9de67693d9b48d74a23cb8af1dbdb0cdb126acf48178f9d3b36b39a", "target_language": "cpp"}
// mobile-reauth.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/mobile-reauth.sh
// Erzeugt: 2026-12-14 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <climits>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

namespace fs = std::filesystem;

// Colors
static const std::string RED = "\033[0;31m";
static const std::string GREEN = "\033[0;32m";
static const std::string YELLOW = "\033[1;33m";
static const std::string CYAN = "\033[0;36m";
static const std::string NC = "\033[0m";

struct CaptureResult {
    std::string output;
    int exitCode;
};

static int waitExitCode(pid_t pid) {
    int status = 0;
    while (waitpid(pid, &status, 0) == -1) {
        if (errno == EINTR) {
            continue;
        }
        return 1;
    }
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return 1;
}

static std::vector<char*> makeArgv(const std::string& program, const std::vector<std::string>& args) {
    std::vector<char*> argv;
    argv.reserve(args.size() + 2);
    argv.push_back(const_cast<char*>(program.c_str()));
    for (const auto& arg : args) {
        argv.push_back(const_cast<char*>(arg.c_str()));
    }
    argv.push_back(nullptr);
    return argv;
}

static CaptureResult runCapture(const std::string& program, const std::vector<std::string>& args, bool discardStderr) {
    int pipefd[2];
    if (pipe(pipefd) == -1) {
        return {"", 1};
    }

    pid_t pid = fork();
    if (pid == -1) {
        close(pipefd[0]);
        close(pipefd[1]);
        return {"", 1};
    }

    if (pid == 0) {
        close(pipefd[0]);
        if (dup2(pipefd[1], STDOUT_FILENO) == -1) {
            _exit(127);
        }
        close(pipefd[1]);

        if (discardStderr) {
            int devNull = open("/dev/null", O_WRONLY);
            if (devNull != -1) {
                dup2(devNull, STDERR_FILENO);
                close(devNull);
            }
        }

        std::vector<char*> argv = makeArgv(program, args);
        execvp(program.c_str(), argv.data());
        _exit(127);
    }

    close(pipefd[1]);
    std::string output;
    char buffer[4096];
    ssize_t bytesRead = 0;
    while ((bytesRead = read(pipefd[0], buffer, sizeof(buffer))) > 0) {
        output.append(buffer, static_cast<size_t>(bytesRead));
    }
    close(pipefd[0]);

    int exitCode = waitExitCode(pid);
    return {output, exitCode};
}

static int runInherited(const std::string& program, const std::vector<std::string>& args) {
    pid_t pid = fork();
    if (pid == -1) {
        return 1;
    }

    if (pid == 0) {
        std::vector<char*> argv = makeArgv(program, args);
        execvp(program.c_str(), argv.data());
        _exit(127);
    }

    return waitExitCode(pid);
}

static int runQuiet(const std::string& program, const std::vector<std::string>& args) {
    pid_t pid = fork();
    if (pid == -1) {
        return 1;
    }

    if (pid == 0) {
        int devNull = open("/dev/null", O_WRONLY);
        if (devNull != -1) {
            dup2(devNull, STDOUT_FILENO);
            dup2(devNull, STDERR_FILENO);
            close(devNull);
        }
        std::vector<char*> argv = makeArgv(program, args);
        execvp(program.c_str(), argv.data());
        _exit(127);
    }

    return waitExitCode(pid);
}

static std::string executableDir(const char* argv0) {
    char buffer[PATH_MAX];
    ssize_t length = readlink("/proc/self/exe", buffer, sizeof(buffer) - 1);
    if (length != -1) {
        buffer[length] = '\0';
        return fs::path(buffer).parent_path().string();
    }

    try {
        fs::path invoked(argv0 ? argv0 : "");
        if (invoked.has_parent_path()) {
            return fs::weakly_canonical(invoked).parent_path().string();
        }
        return fs::current_path().string();
    } catch (...) {
        return ".";
    }
}

static std::string trimTrailingNewlines(std::string value) {
    while (!value.empty() && (value.back() == '\n' || value.back() == '\r')) {
        value.pop_back();
    }
    return value;
}

int main(int argc, char** argv) {
    (void)argc;

    const std::string scriptDir = executableDir(argv[0]);
    const std::string statusScript = (fs::path(scriptDir) / "claude-auth-status.sh").string();

    std::cout << "=== Claude Code Mobile Re-Auth ===\n";
    std::cout << "\n";

    // Check current auth status
    std::cout << "Checking auth status...\n";
    CaptureResult auth = runCapture(statusScript, {"simple"}, true);
    std::string authStatus = trimTrailingNewlines(auth.output);
    if (auth.exitCode != 0) {
        authStatus = "ERROR";
    }

    if (authStatus == "OK") {
        std::cout << GREEN << "Auth is valid!" << NC << "\n";
        int fullCode = runInherited(statusScript, {"full"});
        if (fullCode != 0) {
            return fullCode;
        }
        return 0;
    } else if (authStatus == "CLAUDE_EXPIRING" || authStatus == "OPENCLAW_EXPIRING") {
        std::cout << YELLOW << "Auth is expiring soon." << NC << "\n";
        std::cout << "\n";
    } else {
        std::cout << RED << "Auth needs refresh." << NC << "\n";
        std::cout << "\n";
    }

    std::cout << "Starting long-lived token setup...\n";
    std::cout << "\n";
    std::cout << CYAN << "Instructions:" << NC << "\n";
    std::cout << "1. Open this URL on your phone:\n";
    std::cout << "\n";
    std::cout << "   " << CYAN << "https://console.anthropic.com/settings/api-keys" << NC << "\n";
    std::cout << "\n";
    std::cout << "2. Sign in if needed\n";
    std::cout << "3. Create a new API key or use existing 'Claude Code' key\n";
    std::cout << "4. Copy the key (starts with sk-ant-...)\n";
    std::cout << "5. When prompted below, paste the key\n";
    std::cout << "\n";
    std::cout << "Press Enter when ready to continue...\n" << std::flush;

    std::string line;
    if (!std::getline(std::cin, line)) {
        return 1;
    }

    // Run setup-token interactively
    std::cout << "\n";
    std::cout << "Running 'claude setup-token'...\n";
    std::cout << "(Follow the prompts and paste your API key when asked)\n";
    std::cout << "\n";

    if (runInherited("claude", {"setup-token"}) == 0) {
        std::cout << "\n";
        std::cout << GREEN << "Authentication successful!" << NC << "\n";
        std::cout << "\n";
        int fullCode = runInherited(statusScript, {"full"});
        if (fullCode != 0) {
            return fullCode;
        }

        // Restart openclaw service if running
        if (runQuiet("systemctl", {"--user", "is-active", "openclaw"}) == 0) {
            std::cout << "\n";
            std::cout << "Restarting openclaw service...\n";
            int restartCode = runInherited("systemctl", {"--user", "restart", "openclaw"});
            if (restartCode != 0) {
                return restartCode;
            }
            std::cout << GREEN << "Service restarted." << NC << "\n";
        }
        return 0;
    }

    std::cout << "\n";
    std::cout << RED << "Authentication failed." << NC << "\n";
    std::cout << "Please try again or check the Claude Code documentation.\n";
    return 1;
}
