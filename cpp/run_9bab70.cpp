// abstraction-provenance: {"artifact_sha256": "f27968d96e7de86a606c33ce9b4f1bf88b300c2a25530e4ff41c6f196c5e6dfe", "source_sha256": "9bab70cc20775da1defcfadbbbef9ceb0f983a51d1a3988a76a20843d64c8471", "target_language": "cpp"}
// run.sh — portiert nach cpp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-nonroot/run.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>

struct CommandResult {
    int status;
    std::string output;
};

static int exitStatus(int status) {
    if (WIFEXITED(status)) {
        return WEXITSTATUS(status);
    }
    if (WIFSIGNALED(status)) {
        return 128 + WTERMSIG(status);
    }
    return 1;
}

static CommandResult runCommand(const std::vector<std::string>& args,
                                bool captureOutput = false) {
    int pipefd[2] = {-1, -1};
    if (captureOutput && pipe(pipefd) == -1) {
        return {1, {}};
    }

    pid_t pid = fork();
    if (pid == -1) {
        if (captureOutput) {
            close(pipefd[0]);
            close(pipefd[1]);
        }
        return {1, {}};
    }

    if (pid == 0) {
        if (captureOutput) {
            close(pipefd[0]);
            if (dup2(pipefd[1], STDOUT_FILENO) == -1) {
                _exit(127);
            }
            close(pipefd[1]);
        }

        std::vector<char*> argv;
        argv.reserve(args.size() + 1);
        for (const auto& arg : args) {
            argv.push_back(const_cast<char*>(arg.c_str()));
        }
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        std::perror(args[0].c_str());
        _exit(errno == ENOENT ? 127 : 126);
    }

    std::string output;
    if (captureOutput) {
        close(pipefd[1]);
        char buffer[4096];
        for (;;) {
            ssize_t count = read(pipefd[0], buffer, sizeof(buffer));
            if (count > 0) {
                output.append(buffer, static_cast<std::size_t>(count));
            } else if (count == 0) {
                break;
            } else if (errno != EINTR) {
                break;
            }
        }
        close(pipefd[0]);
    }

    int status = 0;
    while (waitpid(pid, &status, 0) == -1) {
        if (errno != EINTR) {
            return {1, std::move(output)};
        }
    }
    return {exitStatus(status), std::move(output)};
}

static bool commandExists(const std::string& command) {
    const char* pathValue = std::getenv("PATH");
    if (!pathValue) {
        return false;
    }

    std::string path(pathValue);
    std::size_t start = 0;
    for (;;) {
        std::size_t end = path.find(':', start);
        std::string directory = path.substr(
            start, end == std::string::npos ? std::string::npos : end - start);
        if (directory.empty()) {
            directory = ".";
        }

        std::string candidate = directory + "/" + command;
        if (access(candidate.c_str(), X_OK) == 0) {
            return true;
        }

        if (end == std::string::npos) {
            break;
        }
        start = end + 1;
    }
    return false;
}

static int runInstallerPipeline(const std::string& url) {
    int pipefd[2];
    if (pipe(pipefd) == -1) {
        std::perror("pipe");
        return 1;
    }

    pid_t bashPid = fork();
    if (bashPid == -1) {
        std::perror("fork");
        close(pipefd[0]);
        close(pipefd[1]);
        return 1;
    }
    if (bashPid == 0) {
        close(pipefd[1]);
        if (dup2(pipefd[0], STDIN_FILENO) == -1) {
            _exit(127);
        }
        close(pipefd[0]);
        execlp("bash", "bash", static_cast<char*>(nullptr));
        std::perror("bash");
        _exit(errno == ENOENT ? 127 : 126);
    }

    pid_t curlPid = fork();
    if (curlPid == -1) {
        std::perror("fork");
        close(pipefd[0]);
        close(pipefd[1]);
        int status = 0;
        while (waitpid(bashPid, &status, 0) == -1 && errno == EINTR) {}
        return 1;
    }
    if (curlPid == 0) {
        close(pipefd[0]);
        if (dup2(pipefd[1], STDOUT_FILENO) == -1) {
            _exit(127);
        }
        close(pipefd[1]);
        execlp("curl", "curl", "-fsSL", url.c_str(),
               static_cast<char*>(nullptr));
        std::perror("curl");
        _exit(errno == ENOENT ? 127 : 126);
    }

    close(pipefd[0]);
    close(pipefd[1]);

    int curlStatus = 0;
    int bashStatus = 0;
    while (waitpid(curlPid, &curlStatus, 0) == -1 && errno == EINTR) {}
    while (waitpid(bashPid, &bashStatus, 0) == -1 && errno == EINTR) {}

    int curlExit = exitStatus(curlStatus);
    int bashExit = exitStatus(bashStatus);
    return curlExit != 0 ? curlExit : bashExit;
}

static std::string environmentOrDefault(const char* name,
                                        const std::string& fallback) {
    const char* value = std::getenv(name);
    return value ? std::string(value) : fallback;
}

static std::string stripTrailingNewlines(std::string value) {
    while (!value.empty() && value.back() == '\n') {
        value.pop_back();
    }
    return value;
}

static bool supportedNodeVersion(const std::string& version) {
    std::size_t start = version.size() > 0 && version[0] == 'v' ? 1 : 0;
    std::size_t firstDot = version.find('.', start);
    if (firstDot == std::string::npos) {
        return false;
    }
    std::size_t secondDot = version.find('.', firstDot + 1);

    try {
        int major = std::stoi(version.substr(start, firstDot - start));
        std::string minorPart = version.substr(
            firstDot + 1,
            secondDot == std::string::npos ? std::string::npos
                                           : secondDot - firstDot - 1);
        int minor = std::stoi(minorPart);
        return major > 22 || (major == 22 && minor >= 16);
    } catch (...) {
        return false;
    }
}

int main() {
    const std::string installUrl =
        environmentOrDefault("OPENCLAW_INSTALL_URL",
                             "https://openclaw.bot/install.sh");
    const std::string packageName =
        environmentOrDefault("OPENCLAW_INSTALL_PACKAGE", "openclaw");

    std::cout << "==> Pre-flight: ensure git absent" << std::endl;
    if (commandExists("git")) {
        std::cerr << "git is present unexpectedly" << std::endl;
        return 1;
    }

    std::cout << "==> Pre-flight: ensure supported Node is already present"
              << std::endl;
    CommandResult node = runCommand({"node", "--version"}, true);
    if (node.status != 0) {
        return node.status;
    }
    std::string nodeVersion = stripTrailingNewlines(std::move(node.output));
    if (!supportedNodeVersion(nodeVersion)) {
        std::cerr << "unsupported node " << nodeVersion << std::endl;
        return 1;
    }

    if (!commandExists("npm")) {
        return 1;
    }

    std::cout << "==> Run installer (non-root user)" << std::endl;
    int installerStatus = runInstallerPipeline(installUrl);
    if (installerStatus != 0) {
        return installerStatus;
    }

    const char* home = std::getenv("HOME");
    const char* oldPath = std::getenv("PATH");
    if (!home || !oldPath) {
        return 1;
    }

    std::string newPath = std::string(home) + "/.npm-global/bin:" + oldPath;
    if (setenv("PATH", newPath.c_str(), 1) != 0) {
        std::perror("setenv");
        return 1;
    }

    std::cout << "==> Verify git installed" << std::endl;
    if (!commandExists("git")) {
        return 1;
    }

    std::string expectedVersion =
        environmentOrDefault("OPENCLAW_INSTALL_EXPECT_VERSION", "");
    std::string latestVersion;

    if (!expectedVersion.empty()) {
        latestVersion = expectedVersion;
    } else {
        CommandResult npmResult =
            runCommand({"npm", "view", packageName, "version", "--silent"},
                       true);
        if (npmResult.status != 0) {
            return npmResult.status;
        }
        latestVersion = stripTrailingNewlines(std::move(npmResult.output));
    }

    std::cout << "==> Verify CLI installed" << std::endl;
    std::string cliName = packageName;
    std::size_t slash = cliName.rfind('/');
    if (slash != std::string::npos) {
        cliName = cliName.substr(slash + 1);
    }

    if (!commandExists(cliName)) {
        std::cerr << "CLI not found: " << cliName << std::endl;
        return 1;
    }

    CommandResult cliVersion =
        runCommand({cliName, "--version"}, true);
    if (cliVersion.status != 0) {
        return cliVersion.status;
    }

    std::string installedVersion =
        stripTrailingNewlines(std::move(cliVersion.output));
    if (installedVersion != latestVersion) {
        std::cerr << "installed " << cliName << " version "
                  << installedVersion << " does not match expected version "
                  << latestVersion << std::endl;
        return 1;
    }

    std::cout << "OK" << std::endl;
    return 0;
}
