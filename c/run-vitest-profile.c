// abstraction-provenance: {"artifact_sha256": "bbce78eeefd5e2c08022b20e90c5871bec3b916a421886d2d6ef50a623b09746", "source_sha256": "047c165dbfdfa71d13cb6cf0b23d2b60439a2e0ec23e6951411b25fd91c6dcab", "target_language": "c"}
// run-vitest-profile.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest-profile.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#define _POSIX_C_SOURCE 200809
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>
#include <limits.h>
#include <time.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <fcntl.h>
#include <signal.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

#define MAX_ARGS 64
#define MAX_ENV_VARS 256

static char *argv_copy[MAX_ARGS];
static int argc_count = 0;

static char *env_copy[MAX_ENV_VARS];
static int envc_count = 0;

static char *format_error_message(const char *msg) {
    static char buffer[1024];
    snprintf(buffer, sizeof(buffer), "Error: %s", msg);
    return buffer;
}

static char *get_env(const char *name) {
    extern char **environ;
    size_t name_len = strlen(name);
    for (char **ep = environ; *ep != NULL; ep++) {
        if (strncmp(*ep, name, name_len) == 0 && (*ep)[name_len] == '=') {
            return *ep + name_len + 1;
        }
    }
    return NULL;
}

static int mkdtemp(char *template) {
    char *start = template;
    while (*start) start++;
    while (start > template && start[-1] == 'X') {
        start--;
    }
    if (start == template) {
        return -1;
    }
    for (int i = 0; i < 6; i++) {
        start[i] = 'a' + (rand() % 26);
    }
    if (mkdir(template, 0700) == 0) {
        return 0;
    }
    return -1;
}

static int mkdir_p(const char *path, int mode) {
    char tmp[PATH_MAX];
    char *p = NULL;
    size_t len;

    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if (len == 0) return 0;
    if (tmp[len - 1] == '/') tmp[len - 1] = 0;
    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            if (mkdir(tmp, mode) != 0 && errno != EEXIST) {
                return -1;
            }
            *p = '/';
        }
    }
    if (mkdir(tmp, mode) != 0 && errno != EEXIST) {
        return -1;
    }
    return 0;
}

static int spawn_sync(const char *command, char **args, int stdio_inherit, int shell) {
    pid_t pid = fork();
    if (pid < 0) {
        perror("fork");
        return -1;
    }
    if (pid == 0) {
        if (stdio_inherit) {
            // child inherits parent's stdin/stdout/stderr
        }
        if (shell) {
            char *new_argv[4];
            new_argv[0] = "sh";
            new_argv[1] = "-c";
            new_argv[2] = (char *)command;
            new_argv[3] = NULL;
            execvp("sh", new_argv);
        } else {
            execvp(command, args);
        }
        perror("exec");
        _exit(127);
    } else {
        int status;
        waitpid(pid, &status, 0);
        if (WIFEXITED(status)) {
            return WEXITSTATUS(status);
        } else if (WIFSIGNALED(status)) {
            return -1;
        }
        return -1;
    }
}

static int parse_args(int argc, char **argv, char **mode, char **output_dir) {
    *mode = NULL;
    *output_dir = NULL;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--output-dir") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Error: --output-dir requires an argument\n");
                return -1;
            }
            *output_dir = argv[i + 1];
            i++;
            continue;
        }
        if (*mode == NULL) {
            *mode = argv[i];
            continue;
        }
        fprintf(stderr, "Error: Unknown argument: %s\n", argv[i]);
        return -1;
    }

    if (*mode == NULL || (strcmp(*mode, "main") != 0 && strcmp(*mode, "runner") != 0)) {
        fprintf(stderr,
                "Usage: %s <main|runner> [--output-dir <dir>]\n",
                argv[0]);
        return -1;
    }

    return 0;
}

static int resolve_vitest_profile_dir(const char *mode, const char *output_dir, char *out_path, size_t out_size) {
    if (output_dir && strlen(output_dir) > 0) {
        char *resolved = realpath(output_dir, NULL);
        if (resolved) {
            snprintf(out_path, out_size, "%s", resolved);
            free(resolved);
            return 0;
        }
    }

    const char *tmpdir = getenv("TMPDIR");
    if (!tmpdir) tmpdir = "/tmp";

    char template[PATH_MAX];
    snprintf(template, sizeof(template), "%s/openclaw-vitest-%s-profile-XXXXXX", tmpdir, mode);
    if (mkdtemp(template) == 0) {
        snprintf(out_path, out_size, "%s", template);
        return 0;
    }

    return -1;
}

static int build_vitest_profile_command(const char *mode, const char *output_dir, char **command, char ***args, int *arg_count) {
    if (strcmp(mode, "main") == 0) {
        *command = getenv("NODE_PATH") ? getenv("NODE_PATH") : "node";
        *args = argv_copy;
        *arg_count = 0;
        (*args)[(*arg_count)++] = "--cpu-prof";
        char prof_dir[PATH_MAX];
        snprintf(prof_dir, sizeof(prof_dir), "--cpu-prof-dir=%s", output_dir);
        (*args)[(*arg_count)++] = prof_dir;
        (*args)[(*arg_count)++] = "./node_modules/vitest/vitest.mjs";
        (*args)[(*arg_count)++] = "run";
        (*args)[(*arg_count)++] = "--config";
        (*args)[(*arg_count)++] = "test/vitest/vitest.unit.config.ts";
        (*args)[(*arg_count)++] = "--no-file-parallelism";
        return 0;
    } else {
        *command = "pnpm";
        *args = argv_copy;
        *arg_count = 0;
        (*args)[(*arg_count)++] = "vitest";
        (*args)[(*arg_count)++] = "run";
        (*args)[(*arg_count)++] = "--config";
        (*args)[(*arg_count)++] = "test/vitest/vitest.unit.config.ts";
        (*args)[(*arg_count)++] = "--no-file-parallelism";
        char exec_argv[PATH_MAX];
        snprintf(exec_argv, sizeof(exec_argv), "--execArgv=--cpu-prof");
        (*args)[(*arg_count)++] = exec_argv;
        snprintf(exec_argv, sizeof(exec_argv), "--execArgv=--cpu-prof-dir=%s", output_dir);
        (*args)[(*arg_count)++] = exec_argv;
        snprintf(exec_argv, sizeof(exec_argv), "--execArgv=--heap-prof");
        (*args)[(*arg_count)++] = exec_argv;
        snprintf(exec_argv, sizeof(exec_argv), "--execArgv=--heap-prof-dir=%s", output_dir);
        (*args)[(*arg_count)++] = exec_argv;
        return 0;
    }
}

int main(int argc, char **argv) {
    char *mode = NULL;
    char *output_dir = NULL;

    if (parse_args(argc, argv, &mode, &output_dir) != 0) {
        return 1;
    }

    char profile_dir[PATH_MAX];
    if (resolve_vitest_profile_dir(mode, output_dir, profile_dir, sizeof(profile_dir)) != 0) {
        fprintf(stderr, "Error: Failed to create profile directory\n");
        return 1;
    }

    if (mkdir_p(profile_dir, 0755) != 0) {
        fprintf(stderr, "Error: Failed to create directory %s: %s\n", profile_dir, strerror(errno));
        return 1;
    }

    char *command = NULL;
    char **args = NULL;
    int arg_count = 0;

    if (build_vitest_profile_command(mode, profile_dir, &command, &args, &arg_count) != 0) {
        fprintf(stderr, "Error: Failed to build command\n");
        return 1;
    }

    printf("[run-vitest-profile] writing %s profiles to %s\n", mode, profile_dir);

    int shell = (strcmp(command, "pnpm") == 0);
    int status = spawn_sync(command, args, 1, shell);

    if (status < 0) {
        fprintf(stderr, "Error: Command failed\n");
        return 1;
    }

    return status == 0 ? 0 : 1;
}
