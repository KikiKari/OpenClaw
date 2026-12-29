// abstraction-provenance: {"artifact_sha256": "7bf9172baccbc5b45e5ba271b760bc94acb1b7567e7aa814aa2d54e465f512b5", "source_sha256": "eb329c9ad90fe7f2c211dd5d35aed9557a4387c1092c4569ebb4e3f4db2d3557", "target_language": "c"}
// setup-secret-write.sh — portiert nach c
// Quelle: shell, workspace@local:scripts/setup-secret-write.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

static void fail(const char *message)
{
    perror(message);
    exit(EXIT_FAILURE);
}

static int wait_for_success(pid_t pid)
{
    int status;

    while (waitpid(pid, &status, 0) == -1) {
        if (errno != EINTR)
            fail("waitpid");
    }

    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        errno = EIO;
        fail("command");
    }

    return 0;
}

static void run_command(char *const argv[])
{
    pid_t pid = fork();

    if (pid == -1)
        fail("fork");
    if (pid == 0) {
        execvp(argv[0], argv);
        perror(argv[0]);
        _exit(127);
    }

    wait_for_success(pid);
}

static char *read_environment_values(void)
{
    int pipefd[2];

    if (pipe(pipefd) == -1)
        fail("pipe");

    pid_t pid = fork();
    if (pid == -1)
        fail("fork");

    if (pid == 0) {
        close(pipefd[0]);
        if (dup2(pipefd[1], 3) == -1) {
            perror("dup2");
            _exit(127);
        }
        if (pipefd[1] != 3)
            close(pipefd[1]);

        execl("/bin/bash", "bash", "-c",
              "set -euo pipefail; "
              "source /home/openclaw/.config/openclaw/env; "
              "printf '%s\\0%s\\0' \"$OPENROUTER_API_KEY\" "
              "\"$OPENAI_API_KEY\" >&3",
              (char *)NULL);
        perror("/bin/bash");
        _exit(127);
    }

    close(pipefd[1]);

    size_t capacity = 256;
    size_t length = 0;
    char *data = malloc(capacity);
    if (data == NULL)
        fail("malloc");

    for (;;) {
        if (length == capacity) {
            if (capacity > (size_t)-1 / 2) {
                errno = ENOMEM;
                fail("realloc");
            }
            capacity *= 2;
            char *grown = realloc(data, capacity);
            if (grown == NULL)
                fail("realloc");
            data = grown;
        }

        ssize_t count = read(pipefd[0], data + length, capacity - length);
        if (count > 0) {
            length += (size_t)count;
        } else if (count == 0) {
            break;
        } else if (errno != EINTR) {
            fail("read");
        }
    }

    close(pipefd[0]);
    wait_for_success(pid);

    if (length < 2 || data[length - 1] != '\0') {
        errno = EINVAL;
        fail("environment output");
    }

    return data;
}

static void write_sudo_file(const char *path, const char *content)
{
    int pipefd[2];

    if (pipe(pipefd) == -1)
        fail("pipe");

    pid_t pid = fork();
    if (pid == -1)
        fail("fork");

    if (pid == 0) {
        close(pipefd[1]);
        if (dup2(pipefd[0], STDIN_FILENO) == -1) {
            perror("dup2");
            _exit(127);
        }
        close(pipefd[0]);

        int nullfd = open("/dev/null", O_WRONLY);
        if (nullfd == -1) {
            perror("/dev/null");
            _exit(127);
        }
        if (dup2(nullfd, STDOUT_FILENO) == -1) {
            perror("dup2");
            _exit(127);
        }
        close(nullfd);

        execlp("sudo", "sudo", "tee", path, (char *)NULL);
        perror("sudo");
        _exit(127);
    }

    close(pipefd[0]);

    size_t remaining = strlen(content);
    const char *cursor = content;
    while (remaining > 0) {
        ssize_t count = write(pipefd[1], cursor, remaining);
        if (count > 0) {
            cursor += count;
            remaining -= (size_t)count;
        } else if (count == -1 && errno == EINTR) {
            continue;
        } else {
            fail("write");
        }
    }

    if (close(pipefd[1]) == -1)
        fail("close");

    wait_for_success(pid);
}

int main(void)
{
    const char *secrets_dir = "/secret-store";
    const char *yaml_path =
        "/home/openclaw/.openclaw/workspace/memory/model-pools.yaml";

    char *environment = read_environment_values();
    char *openrouter_key = environment;
    char *openai_key = openrouter_key + strlen(openrouter_key) + 1;

    char *mkdir_args[] = {"sudo", "mkdir", "-p", (char *)secrets_dir, NULL};
    run_command(mkdir_args);

    char *chmod_dir_args[] = {"sudo", "chmod", "750", (char *)secrets_dir, NULL};
    run_command(chmod_dir_args);

    char *chown_args[] = {
        "sudo", "chown", "openclaw:openclaw", (char *)secrets_dir, NULL
    };
    run_command(chown_args);

    size_t default_size = strlen(openrouter_key) + 64;
    char *default_content = malloc(default_size);
    if (default_content == NULL)
        fail("malloc");
    snprintf(default_content, default_size,
             "{ \"provider\": \"openrouter\", \"token\": \"%s\" }\n",
             openrouter_key);

    size_t proxy_size = strlen(openai_key) + 61;
    char *proxy_content = malloc(proxy_size);
    if (proxy_content == NULL)
        fail("malloc");
    snprintf(proxy_content, proxy_size,
             "{ \"provider\": \"openai\", \"token\": \"%s\" }\n",
             openai_key);

    write_sudo_file("/secret-store/default-model.json", default_content);
    write_sudo_file("/secret-store/proxy-model.json", proxy_content);

    char *chmod_files_args[] = {
        "sudo", "chmod", "600",
        "/secret-store/default-model.json",
        "/secret-store/proxy-model.json",
        NULL
    };
    run_command(chmod_files_args);

    static const char yaml_content[] =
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

    FILE *yaml = fopen(yaml_path, "w");
    if (yaml == NULL)
        fail(yaml_path);
    if (fputs(yaml_content, yaml) == EOF)
        fail("write YAML");
    if (fclose(yaml) == EOF)
        fail("close YAML");

    puts("=== ERLEDIGT ===");
    puts("Secrets:");
    fflush(stdout);

    char *list_secrets_args[] = {
        "sudo", "ls", "-la", "/secret-store/", NULL
    };
    run_command(list_secrets_args);

    puts("");
    printf("YAML: %s\n", yaml_path);
    fflush(stdout);

    char *list_yaml_args[] = {"ls", "-la", (char *)yaml_path, NULL};
    run_command(list_yaml_args);

    free(proxy_content);
    free(default_content);
    free(environment);
    return 0;
}
