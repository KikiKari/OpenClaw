// abstraction-provenance: {"artifact_sha256": "b550f1c0b886e05f44e8871cf999c8cd0127b3566728dff82dcea1a07a7ec5b4", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "cpp"}
// abstractions-manager-cron.sh — portiert nach cpp
// Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <iostream>
#include <string>
#include <thread>
#include <vector>

#include <sys/file.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static int runEnvironmentSource(std::vector<std::string>& output) {
    int pipefd[2];
    if (pipe(pipefd) == -1) {
        std::perror("pipe");
        return -1;
    }

    const pid_t pid = fork();
    if (pid == -1) {
        std::perror("fork");
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }

    if (pid == 0) {
        close(pipefd[0]);
        if (pipefd[1] != 3 && dup2(pipefd[1], 3) == -1) {
            std::perror("dup2");
            _exit(127);
        }
        if (pipefd[1] != 3)
            close(pipefd[1]);

        const char* command =
            "set -eo pipefail; "
            "set -a; "
            ". /home/openclaw/.openclaw/.env; "
            "set +a; "
            "/usr/bin/env -0 >&3";

        execl("/bin/bash", "bash", "--noprofile", "--norc", "-c", command,
              static_cast<char*>(nullptr));
        std::perror("bash");
        _exit(127);
    }

    close(pipefd[1]);
    std::string data;
    char buffer[8192];
    for (;;) {
        const ssize_t count = read(pipefd[0], buffer, sizeof(buffer));
        if (count > 0) {
            data.append(buffer, static_cast<std::size_t>(count));
        } else if (count == 0) {
            break;
        } else if (errno != EINTR) {
            std::perror("read");
            close(pipefd[0]);
            return -1;
        }
    }
    close(pipefd[0]);

    int status = 0;
    while (waitpid(pid, &status, 0) == -1) {
        if (errno != EINTR) {
            std::perror("waitpid");
            return -1;
        }
    }

    if (!WIFEXITED(status))
        return 128 + (WIFSIGNALED(status) ? WTERMSIG(status) : 0);
    if (WEXITSTATUS(status) != 0)
        return WEXITSTATUS(status);

    std::size_t start = 0;
    while (start < data.size()) {
        const std::size_t end = data.find('\0', start);
        if (end == std::string::npos)
            break;
        output.emplace_back(data.substr(start, end - start));
        start = end + 1;
    }
    return 0;
}

int main(int argc, char* argv[]) {
    if (setenv("PATH", "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin", 1) == -1) {
        std::perror("setenv");
        return 1;
    }

    std::vector<std::string> environment;
    const int sourceStatus = runEnvironmentSource(environment);
    if (sourceStatus != 0)
        return sourceStatus;

    if (clearenv() == -1) {
        std::perror("clearenv");
        return 1;
    }

    for (const std::string& entry : environment) {
        const std::size_t equals = entry.find('=');
        if (equals == std::string::npos || equals == 0)
            continue;
        const std::string name = entry.substr(0, equals);
        const std::string value = entry.substr(equals + 1);
        if (setenv(name.c_str(), value.c_str(), 1) == -1) {
            std::perror("setenv");
            return 1;
        }
    }

    const char* apiKey = std::getenv("OPENROUTER_API_KEY");
    if (apiKey == nullptr || *apiKey == '\0') {
        std::fprintf(stderr, "OPENROUTER_API_KEY fehlt\n");
        return 1;
    }

    const char* githubToken = std::getenv("GITHUB_TOKEN");
    if (githubToken == nullptr || *githubToken == '\0') {
        githubToken = std::getenv("GH_TOKEN");
        if (githubToken == nullptr || *githubToken == '\0')
            githubToken = std::getenv("GH_ACCESS_TOKEN");
        if (githubToken == nullptr)
            githubToken = "";
        if (setenv("GITHUB_TOKEN", githubToken, 1) == -1) {
            std::perror("setenv");
            return 1;
        }
    }

    const char* lockPath = "/home/openclaw/.openclaw/locks/abstractions-manager.lock";
    const int lockFd = open(lockPath, O_CREAT | O_RDWR, 0666);
    if (lockFd == -1) {
        std::perror(lockPath);
        return 1;
    }

    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(900);
    for (;;) {
        if (flock(lockFd, LOCK_EX | LOCK_NB) == 0)
            break;

        if (errno == EINTR)
            continue;
        if (errno != EWOULDBLOCK && errno != EAGAIN) {
            std::perror("flock");
            close(lockFd);
            return 1;
        }
        if (std::chrono::steady_clock::now() >= deadline) {
            std::fprintf(stderr, "flock: timeout acquiring lock\n");
            close(lockFd);
            return 1;
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
    }

    std::vector<char*> args;
    args.reserve(static_cast<std::size_t>(argc) + 2);
    args.push_back(const_cast<char*>("/usr/bin/python3"));
    args.push_back(const_cast<char*>(
        "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py"));
    for (int i = 1; i < argc; ++i)
        args.push_back(argv[i]);
    args.push_back(nullptr);

    execv(args[0], args.data());
    std::perror("/usr/bin/python3");
    close(lockFd);
    return 127;
}
