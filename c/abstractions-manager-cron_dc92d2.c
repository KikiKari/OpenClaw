// abstraction-provenance: {"artifact_sha256": "4654ab3928ddc3d27e13dedc51d75786dc201736213b636ffb56b1aa018d6d9e", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "c"}
// abstractions-manager-cron.sh — portiert nach c
// Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#define _GNU_SOURCE

#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static const char *const shell_script =
    "set -eo pipefail\n"
    "export PATH=\"/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin\"\n"
    "set -a\n"
    ". /home/openclaw/.openclaw/.env\n"
    "set +a\n"
    ": \"${OPENROUTER_API_KEY:?OPENROUTER_API_KEY fehlt}\"\n"
    "export GITHUB_TOKEN=\"${GITHUB_TOKEN:-${GH_TOKEN:-${GH_ACCESS_TOKEN:-}}}\"\n"
    "/usr/bin/env -0 > \"$1\"\n";

static int run_shell(const char *envfile)
{
    pid_t pid = fork();

    if (pid < 0) {
        perror("fork");
        return -1;
    }

    if (pid == 0) {
        execl("/bin/bash", "abstractions-manager-cron.sh", "-c",
              shell_script, "abstractions-manager-cron.sh", envfile,
              (char *)NULL);
        perror("/bin/bash");
        _exit(127);
    }

    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno == EINTR)
            continue;
        perror("waitpid");
        return -1;
    }

    if (WIFEXITED(status))
        return WEXITSTATUS(status);

    if (WIFSIGNALED(status)) {
        int sig = WTERMSIG(status);
        signal(sig, SIG_DFL);
        raise(sig);
        return 128 + sig;
    }

    return 1;
}

static int load_environment(const char *path)
{
    FILE *file = fopen(path, "rb");
    if (file == NULL) {
        perror("fopen");
        return -1;
    }

    if (fseek(file, 0, SEEK_END) != 0) {
        perror("fseek");
        fclose(file);
        return -1;
    }

    long length = ftell(file);
    if (length < 0 || fseek(file, 0, SEEK_SET) != 0) {
        perror("ftell/fseek");
        fclose(file);
        return -1;
    }

    size_t size = (size_t)length;
    char *data = malloc(size + 1);
    if (data == NULL) {
        perror("malloc");
        fclose(file);
        return -1;
    }

    size_t received = fread(data, 1, size, file);
    if (received != size || ferror(file)) {
        perror("fread");
        free(data);
        fclose(file);
        return -1;
    }
    fclose(file);
    data[size] = '\0';

    if (clearenv() != 0) {
        perror("clearenv");
        free(data);
        return -1;
    }

    size_t offset = 0;
    while (offset < size) {
        char *entry = data + offset;
        size_t remaining = size - offset;
        char *end = memchr(entry, '\0', remaining);
        if (end == NULL) {
            fprintf(stderr, "Invalid environment data\n");
            free(data);
            return -1;
        }

        char *equals = memchr(entry, '=', (size_t)(end - entry));
        if (equals == NULL || equals == entry) {
            fprintf(stderr, "Invalid environment entry\n");
            free(data);
            return -1;
        }

        *equals = '\0';
        if (setenv(entry, equals + 1, 1) != 0) {
            perror("setenv");
            free(data);
            return -1;
        }

        offset += (size_t)(end - entry) + 1;
    }

    free(data);
    return 0;
}

int main(int argc, char **argv)
{
    char envfile[] = "/tmp/abstractions-manager-cron-env-XXXXXX";
    int fd = mkstemp(envfile);
    if (fd < 0) {
        perror("mkstemp");
        return 1;
    }
    if (close(fd) != 0) {
        perror("close");
        unlink(envfile);
        return 1;
    }

    int shell_status = run_shell(envfile);
    if (shell_status != 0) {
        unlink(envfile);
        return shell_status;
    }

    if (load_environment(envfile) != 0) {
        unlink(envfile);
        return 1;
    }
    unlink(envfile);

    size_t user_argc = (size_t)(argc > 1 ? argc - 1 : 0);
    char **args = calloc(user_argc + 6, sizeof(*args));
    if (args == NULL) {
        perror("calloc");
        return 1;
    }

    args[0] = "/usr/bin/flock";
    args[1] = "--wait";
    args[2] = "900";
    args[3] = "/home/openclaw/.openclaw/locks/abstractions-manager.lock";
    args[4] = "/usr/bin/python3";
    args[5] = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py";

    for (size_t i = 0; i < user_argc; i++)
        args[6 + i] = argv[i + 1];

    execv(args[0], args);
    perror("/usr/bin/flock");
    free(args);
    return 127;
}
