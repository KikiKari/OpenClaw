// abstraction-provenance: {"artifact_sha256": "7fa7f703b04dbc442a37b9bfd706c0c07150213bf990acc9a4f5f64259a7dff8", "source_sha256": "eb329c9ad90fe7f2c211dd5d35aed9557a4387c1092c4569ebb4e3f4db2d3557", "target_language": "cpp"}
// setup-secret-write.sh — portiert nach cpp
// Quelle: shell, workspace@local:scripts/setup-secret-write.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <cerrno>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <fcntl.h>
#include <iostream>
#include <string>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>
#include <fstream>

namespace {
constexpr const char* kSecretsDir = "/secret-store";
constexpr const char* kYamlPath =
    "/home/openclaw/.openclaw/workspace/memory/model-pools.yaml";
constexpr const char* kEnvPath = "/home/openclaw/.config/openclaw/env";

int waitFor(pid_t pid) {
    int status = 0;
    while (waitpid(pid, &status, 0) == -1) {
        if (errno != EINTR) return 1;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 1;
}

int run(const std::vector<std::string>& args) {
    pid_t pid = fork();
    if (pid == -1) return 1;

    if (pid == 0) {
        std::vector<char*> argv;
        argv.reserve(args.size() + 1);
        for (const auto& arg : args) argv.push_back(const_cast<char*>(arg.c_str()));
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        std::perror(args[0].c_str());
        _exit(127);
    }

    return waitFor(pid);
}

int runWithInput(const std::vector<std::string>& args, const std::string& input,
                 bool discardStdout) {
    int pipefd[2];
    if (pipe(pipefd) == -1) return 1;

    pid_t pid = fork();
    if (pid == -1) {
        close(pipefd[0]);
        close(pipefd[1]);
        return 1;
    }

    if (pid == 0) {
        close(pipefd[1]);
        if (dup2(pipefd[0], STDIN_FILENO) == -1) _exit(127);
        close(pipefd[0]);

        if (discardStdout) {
            int nullfd = open("/dev/null", O_WRONLY);
            if (nullfd == -1 || dup2(nullfd, STDOUT_FILENO) == -1) _exit(127);
            close(nullfd);
        }

        std::vector<char*> argv;
        argv.reserve(args.size() + 1);
        for (const auto& arg : args) argv.push_back(const_cast<char*>(arg.c_str()));
        argv.push_back(nullptr);
        execvp(argv[0], argv.data());
        std::perror(args[0].c_str());
        _exit(127);
    }

    close(pipefd[0]);
    std::size_t written = 0;
    while (written < input.size()) {
        ssize_t count = write(pipefd[1], input.data() + written, input.size() - written);
        if (count == -1) {
            if (errno == EINTR) continue;
            close(pipefd[1]);
            return waitFor(pid) == 0 ? 1 : waitFor(pid);
        }
        written += static_cast<std::size_t>(count);
    }
    close(pipefd[1]);
    return waitFor(pid);
}

bool captureSecrets(std::string& openrouter, bool& hasOpenrouter,
                    std::string& openai, bool& hasOpenai) {
    int pipefd[2];
    if (pipe(pipefd) == -1) return false;

    pid_t pid = fork();
    if (pid == -1) {
        close(pipefd[0]);
        close(pipefd[1]);
        return false;
    }

    if (pid == 0) {
        close(pipefd[0]);
        if (dup2(pipefd[1], STDOUT_FILENO) == -1) _exit(127);
        close(pipefd[1]);

        execlp("bash", "bash", "-c",
               "set -euo pipefail; source /home/openclaw/.config/openclaw/env; "
               "printf '%s\\0%s\\0%s\\0%s\\0' "
               "\"${OPENROUTER_API_KEY+x}\" \"${OPENROUTER_API_KEY-}\" "
               "\"${OPENAI_API_KEY+x}\" \"${OPENAI_API_KEY-}\"",
               static_cast<char*>(nullptr));
        std::perror("bash");
        _exit(127);
    }

    close(pipefd[1]);
    std::string output;
    char buffer[4096];
    for (;;) {
        ssize_t count = read(pipefd[0], buffer, sizeof(buffer));
        if (count == 0) break;
        if (count == -1) {
            if (errno == EINTR) continue;
            close(pipefd[0]);
            waitFor(pid);
            return false;
        }
        output.append(buffer, static_cast<std::size_t>(count));
    }
    close(pipefd[0]);

    if (waitFor(pid) != 0) return false;

    std::vector<std::string> fields;
    std::size_t start = 0;
    for (std::size_t i = 0; i < output.size(); ++i) {
        if (output[i] == '\0') {
            fields.emplace_back(output.substr(start, i - start));
            start = i + 1;
        }
    }
    if (fields.size() != 4) return false;

    hasOpenrouter = !fields[0].empty();
    openrouter = std::move(fields[1]);
    hasOpenai = !fields[2].empty();
    openai = std::move(fields[3]);
    return true;
}

int writeSecret(const std::string& path, const std::string& provider,
                const std::string& token) {
    const std::string content =
        "{ \"provider\": \"" + provider + "\", \"token\": \"" + token + "\" }\n";
    return runWithInput({"sudo", "tee", path}, content, true);
}
}  // namespace

int main() {
    std::signal(SIGPIPE, SIG_IGN);

    std::string openrouter;
    std::string openai;
    bool hasOpenrouter = false;
    bool hasOpenai = false;

    if (!captureSecrets(openrouter, hasOpenrouter, openai, hasOpenai)) return 1;

    if (run({"sudo", "mkdir", "-p", kSecretsDir}) != 0) return 1;
    if (run({"sudo", "chmod", "750", kSecretsDir}) != 0) return 1;
    if (run({"sudo", "chown", "openclaw:openclaw", kSecretsDir}) != 0) return 1;

    if (!hasOpenrouter) {
        std::cerr << "OPENROUTER_API_KEY: unbound variable\n";
        return 1;
    }
    if (writeSecret(std::string(kSecretsDir) + "/default-model.json",
                    "openrouter", openrouter) != 0) {
        return 1;
    }

    if (!hasOpenai) {
        std::cerr << "OPENAI_API_KEY: unbound variable\n";
        return 1;
    }
    if (writeSecret(std::string(kSecretsDir) + "/proxy-model.json",
                    "openai", openai) != 0) {
        return 1;
    }

    if (run({"sudo", "chmod", "600",
             std::string(kSecretsDir) + "/default-model.json",
             std::string(kSecretsDir) + "/proxy-model.json"}) != 0) {
        return 1;
    }

    const std::string yaml =
        "pools:\n"
        "  - name: pool_default\n"
        "    id: default\n"
        "    model: openrouter/moonshotai/kimi-k3\n"
        "    weight: 0.8\n"
        "    secretsPath: /secret-store/default-model.json\n"
        "\n"
        "  - name: pool_proxy\n"
        "    id: proxy\n"
        "    model: openrouter/auto\n"
        "    weight: 0.2\n"
        "    secretsPath: /secret-store/proxy-model.json\n"
        "\n"
        "routing:\n"
        "  - name: latency_and_error_based\n"
        "    criteria:\n"
        "      - latency_ms: \"< 200\"\n"
        "      - error_rate_pct: \"< 1\"\n"
        "    route_to: pool_default\n"
        "  - name: fallback_if_issues\n"
        "    criteria:\n"
        "      - latency_ms: \">= 200\"\n"
        "      - error_rate_pct: \">= 1\"\n"
        "    route_to: pool_proxy\n"
        "\n"
        "fallbacks:\n"
        "  - model: openrouter/moonshotai/kimi-k3\n"
        "  - model: openai/gpt-5.6-luna\n"
        "\n"
        "logging:\n"
        "  events:\n"
        "    request_decisions: true\n"
        "    memory_store_path: /memory/logs/model-routing.log\n"
        "  retention_days: 14\n"
        "\n"
        "security:\n"
        "  secrets_encryption: true\n"
        "  access_control:\n"
        "    - role: model-operator\n"
        "      allow: [read, write]\n"
        "    - role: monitor\n"
        "      allow: [read]\n";

    {
        std::ofstream file(kYamlPath, std::ios::binary | std::ios::trunc);
        if (!file) {
            std::perror(kYamlPath);
            return 1;
        }
        file << yaml;
        if (!file) {
            std::perror(kYamlPath);
            return 1;
        }
    }

    std::cout << "=== ERLEDIGT ===\n";
    std::cout << "Secrets:\n" << std::flush;
    if (run({"sudo", "ls", "-la", std::string(kSecretsDir) + "/"}) != 0) return 1;
    std::cout << '\n';
    std::cout << "YAML: " << kYamlPath << '\n' << std::flush;
    if (run({"ls", "-la", kYamlPath}) != 0) return 1;

    return 0;
}
