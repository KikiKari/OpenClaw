// abstraction-provenance: {"artifact_sha256": "63fec729089893128a251b7cd0be6b469fe3a06c4864fbdbcfa85c6bd9478c69", "source_sha256": "4c4552ce0adb2754080969f00b761c1c118766771e0595b8c9b416ee0842fbae", "target_language": "c"}
// find-sessions.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <regex.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

static const char *usage_text =
    "Usage: find-sessions.sh [-L socket-name|-S socket-path|-A] [-q pattern]\n"
    "\n"
    "List tmux sessions on a socket (default tmux socket if none provided).\n"
    "\n"
    "Options:\n"
    "  -L, --socket       tmux socket name (passed to tmux -L)\n"
    "  -S, --socket-path  tmux socket path (passed to tmux -S)\n"
    "  -A, --all          scan all sockets under OPENCLAW_TMUX_SOCKET_DIR\n"
    "  -q, --query        case-insensitive substring to filter session names\n"
    "  -h, --help         show this help\n";

static void usage(void) {
    fputs(usage_text, stdout);
}

static bool executable_in_path(const char *name) {
    const char *path = getenv("PATH");
    if (!path || !*path) {
        path = "";
    }

    const char *part = path;
    for (;;) {
        const char *end = strchr(part, ':');
        size_t len = end ? (size_t)(end - part) : strlen(part);
        char *candidate;

        if (len == 0) {
            candidate = strdup(name);
        } else {
            candidate = malloc(len + strlen(name) + 2);
            if (candidate) {
                memcpy(candidate, part, len);
                candidate[len] = '/';
                strcpy(candidate + len + 1, name);
            }
        }

        if (candidate) {
            bool found = access(candidate, X_OK) == 0;
            free(candidate);
            if (found) {
                return true;
            }
        }

        if (!end) {
            break;
        }
        part = end + 1;
    }

    return false;
}

static char *capture_tmux(char *const args[], int *status) {
    int pipefd[2];
    if (pipe(pipefd) < 0) {
        *status = 1;
        return NULL;
    }

    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        *status = 1;
        return NULL;
    }

    if (pid == 0) {
        close(pipefd[0]);
        if (dup2(pipefd[1], STDOUT_FILENO) < 0) {
            _exit(127);
        }
        close(pipefd[1]);

        int devnull = open("/dev/null", O_WRONLY);
        if (devnull >= 0) {
            dup2(devnull, STDERR_FILENO);
            close(devnull);
        }

        execvp("tmux", args);
        _exit(127);
    }

    close(pipefd[1]);

    size_t capacity = 4096;
    size_t length = 0;
    char *buffer = malloc(capacity);
    if (!buffer) {
        close(pipefd[0]);
        waitpid(pid, NULL, 0);
        *status = 1;
        return NULL;
    }

    for (;;) {
        if (length + 2048 + 1 > capacity) {
            size_t new_capacity = capacity * 2;
            char *grown = realloc(buffer, new_capacity);
            if (!grown) {
                free(buffer);
                close(pipefd[0]);
                waitpid(pid, NULL, 0);
                *status = 1;
                return NULL;
            }
            buffer = grown;
            capacity = new_capacity;
        }

        ssize_t n = read(pipefd[0], buffer + length, capacity - length - 1);
        if (n > 0) {
            length += (size_t)n;
        } else if (n == 0) {
            break;
        } else if (errno != EINTR) {
            free(buffer);
            close(pipefd[0]);
            waitpid(pid, NULL, 0);
            *status = 1;
            return NULL;
        }
    }

    close(pipefd[0]);
    buffer[length] = '\0';

    int wait_status = 0;
    while (waitpid(pid, &wait_status, 0) < 0 && errno == EINTR) {
    }

    if (WIFEXITED(wait_status)) {
        *status = WEXITSTATUS(wait_status);
    } else {
        *status = 1;
    }

    while (length > 0 && buffer[length - 1] == '\n') {
        buffer[--length] = '\0';
    }

    return buffer;
}

static char *filter_sessions(const char *sessions, const char *query) {
    regex_t regex;
    int result = regcomp(&regex, query, REG_ICASE);
    if (result != 0) {
        char message[256];
        regerror(result, &regex, message, sizeof(message));
        fprintf(stderr, "grep: %s: %s\n", query, message);
        return strdup("");
    }

    size_t capacity = strlen(sessions) + 1;
    char *filtered = malloc(capacity);
    if (!filtered) {
        regfree(&regex);
        return NULL;
    }
    size_t used = 0;

    const char *line = sessions;
    while (*line) {
        const char *end = strchr(line, '\n');
        size_t line_length = end ? (size_t)(end - line) : strlen(line);

        char *copy = malloc(line_length + 1);
        if (!copy) {
            free(filtered);
            regfree(&regex);
            return NULL;
        }
        memcpy(copy, line, line_length);
        copy[line_length] = '\0';

        if (regexec(&regex, copy, 0, NULL, 0) == 0) {
            size_t needed = used + line_length + 2;
            if (needed > capacity) {
                size_t new_capacity = capacity ? capacity : 1;
                while (new_capacity < needed) {
                    new_capacity *= 2;
                }
                char *grown = realloc(filtered, new_capacity);
                if (!grown) {
                    free(copy);
                    free(filtered);
                    regfree(&regex);
                    return NULL;
                }
                filtered = grown;
                capacity = new_capacity;
            }
            memcpy(filtered + used, line, line_length);
            used += line_length;
            filtered[used++] = '\n';
        }

        free(copy);
        if (!end) {
            break;
        }
        line = end + 1;
    }

    filtered[used] = '\0';
    regfree(&regex);
    return filtered;
}

static void print_session_line(const char *line) {
    char *fields[3] = {NULL, NULL, NULL};
    char *copy = strdup(line);
    if (!copy) {
        return;
    }

    char *p = copy;
    while (*p == '\t') {
        p++;
    }

    for (int i = 0; i < 3 && *p; i++) {
        fields[i] = p;
        char *tab = strchr(p, '\t');
        if (!tab) {
            break;
        }
        *tab = '\0';
        p = tab + 1;
        while (*p == '\t') {
            p++;
        }
    }

    const char *name = fields[0] ? fields[0] : "";
    const char *attached = fields[1] ? fields[1] : "";
    const char *created = fields[2] ? fields[2] : "";
    printf("  - %s (%s, started %s)\n",
           name,
           strcmp(attached, "1") == 0 ? "attached" : "detached",
           created);
    free(copy);
}

static int list_sessions(const char *label, const char *query,
                         const char *socket_option, const char *socket_value) {
    char *args[8];
    int argc = 0;
    args[argc++] = "tmux";
    if (socket_option) {
        args[argc++] = (char *)socket_option;
        args[argc++] = (char *)socket_value;
    }
    args[argc++] = "list-sessions";
    args[argc++] = "-F";
    args[argc++] = "#{session_name}\t#{session_attached}\t#{session_created_string}";
    args[argc] = NULL;

    int status = 0;
    char *sessions = capture_tmux(args, &status);
    if (!sessions || status != 0) {
        free(sessions);
        fprintf(stderr, "No tmux server found on %s\n", label);
        return 1;
    }

    if (*query) {
        char *filtered = filter_sessions(sessions, query);
        free(sessions);
        sessions = filtered;
        if (!sessions) {
            return 1;
        }
    }

    if (*sessions == '\0') {
        printf("No sessions found on %s\n", label);
        free(sessions);
        return 0;
    }

    printf("Sessions on %s:\n", label);
    const char *line = sessions;
    while (*line) {
        const char *end = strchr(line, '\n');
        size_t len = end ? (size_t)(end - line) : strlen(line);
        char *copy = malloc(len + 1);
        if (!copy) {
            free(sessions);
            return 1;
        }
        memcpy(copy, line, len);
        copy[len] = '\0';
        print_session_line(copy);
        free(copy);

        if (!end) {
            break;
        }
        line = end + 1;
    }

    free(sessions);
    return 0;
}

static int compare_strings(const void *a, const void *b) {
    const char *const *left = a;
    const char *const *right = b;
    return strcmp(*left, *right);
}

static char *join_path(const char *directory, const char *name) {
    size_t dlen = strlen(directory);
    size_t nlen = strlen(name);
    bool slash = dlen > 0 && directory[dlen - 1] != '/';

    char *path = malloc(dlen + (slash ? 1 : 0) + nlen + 1);
    if (!path) {
        return NULL;
    }

    memcpy(path, directory, dlen);
    size_t offset = dlen;
    if (slash) {
        path[offset++] = '/';
    }
    memcpy(path + offset, name, nlen + 1);
    return path;
}

int main(int argc, char **argv) {
    const char *socket_name = "";
    const char *socket_path = "";
    const char *query = "";
    bool scan_all = false;

    const char *configured_dir = getenv("OPENCLAW_TMUX_SOCKET_DIR");
    const char *tmpdir = getenv("TMPDIR");
    if (!configured_dir || !*configured_dir) {
        if (!tmpdir || !*tmpdir) {
            tmpdir = "/tmp";
        }
        size_t length = strlen(tmpdir) + strlen("/openclaw-tmux-sockets") + 1;
        char *default_dir = malloc(length);
        if (!default_dir) {
            return 1;
        }
        snprintf(default_dir, length, "%s/openclaw-tmux-sockets", tmpdir);
        configured_dir = default_dir;
    } else {
        configured_dir = strdup(configured_dir);
        if (!configured_dir) {
            return 1;
        }
    }

    for (int i = 1; i < argc;) {
        const char *arg = argv[i];
        if (strcmp(arg, "-L") == 0 || strcmp(arg, "--socket") == 0) {
            if (i + 1 >= argc) {
                free((char *)configured_dir);
                return 1;
            }
            socket_name = argv[i + 1];
            i += 2;
        } else if (strcmp(arg, "-S") == 0 || strcmp(arg, "--socket-path") == 0) {
            if (i + 1 >= argc) {
                free((char *)configured_dir);
                return 1;
            }
            socket_path = argv[i + 1];
            i += 2;
        } else if (strcmp(arg, "-A") == 0 || strcmp(arg, "--all") == 0) {
            scan_all = true;
            i++;
        } else if (strcmp(arg, "-q") == 0 || strcmp(arg, "--query") == 0) {
            if (i + 1 >= argc) {
                free((char *)configured_dir);
                return 1;
            }
            query = argv[i + 1];
            i += 2;
        } else if (strcmp(arg, "-h") == 0 || strcmp(arg, "--help") == 0) {
            usage();
            free((char *)configured_dir);
            return 0;
        } else {
            fprintf(stderr, "Unknown option: %s\n", arg);
            usage();
            free((char *)configured_dir);
            return 1;
        }
    }

    if (scan_all && (*socket_name || *socket_path)) {
        fprintf(stderr, "Cannot combine --all with -L or -S\n");
        free((char *)configured_dir);
        return 1;
    }

    if (*socket_name && *socket_path) {
        fprintf(stderr, "Use either -L or -S, not both\n");
        free((char *)configured_dir);
        return 1;
    }

    if (!executable_in_path("tmux")) {
        fprintf(stderr, "tmux not found in PATH\n");
        free((char *)configured_dir);
        return 1;
    }

    if (scan_all) {
        struct stat dir_stat;
        if (stat(configured_dir, &dir_stat) < 0 || !S_ISDIR(dir_stat.st_mode)) {
            fprintf(stderr, "Socket directory not found: %s\n", configured_dir);
            free((char *)configured_dir);
            return 1;
        }

        DIR *dir = opendir(configured_dir);
        if (!dir) {
            fprintf(stderr, "Socket directory not found: %s\n", configured_dir);
            free((char *)configured_dir);
            return 1;
        }

        char **paths = NULL;
        size_t count = 0;
        size_t capacity = 0;
        struct dirent *entry;
        while ((entry = readdir(dir)) != NULL) {
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
                continue;
            }
            if (count == capacity) {
                size_t new_capacity = capacity ? capacity * 2 : 16;
                char **grown = realloc(paths, new_capacity * sizeof(*paths));
                if (!grown) {
                    closedir(dir);
                    for (size_t j = 0; j < count; j++) {
                        free(paths[j]);
                    }
                    free(paths);
                    free((char *)configured_dir);
                    return 1;
                }
                paths = grown;
                capacity = new_capacity;
            }
            paths[count] = join_path(configured_dir, entry->d_name);
            if (!paths[count]) {
                closedir(dir);
                for (size_t j = 0; j < count; j++) {
                    free(paths[j]);
                }
                free(paths);
                free((char *)configured_dir);
                return 1;
            }
            count++;
        }
        closedir(dir);

        if (count == 0) {
            fprintf(stderr, "No sockets found under %s\n", configured_dir);
            free(paths);
            free((char *)configured_dir);
            return 1;
        }

        qsort(paths, count, sizeof(*paths), compare_strings);
        int exit_code = 0;
        for (size_t i = 0; i < count; i++) {
            struct stat socket_stat;
            if (stat(paths[i], &socket_stat) == 0 && S_ISSOCK(socket_stat.st_mode)) {
                size_t label_length = strlen(paths[i]) + 32;
                char *label = malloc(label_length);
                if (!label) {
                    exit_code = 1;
                } else {
                    snprintf(label, label_length, "socket path '%s'", paths[i]);
                    int result = list_sessions(label, query, "-S", paths[i]);
                    if (result != 0) {
                        exit_code = result;
                    }
                    free(label);
                }
            }
            free(paths[i]);
        }

        free(paths);
        free((char *)configured_dir);
        return exit_code;
    }

    char label[PATH_MAX + 128];
    const char *option = NULL;
    const char *value = NULL;

    if (*socket_name) {
        snprintf(label, sizeof(label), "socket name '%s'", socket_name);
        option = "-L";
        value = socket_name;
    } else if (*socket_path) {
        snprintf(label, sizeof(label), "socket path '%s'", socket_path);
        option = "-S";
        value = socket_path;
    } else {
        snprintf(label, sizeof(label), "default socket");
    }

    int result = list_sessions(label, query, option, value);
    free((char *)configured_dir);
    return result;
}
