// abstraction-provenance: {"artifact_sha256": "a9758216e4f6267a15e4b6bd675f568333f0ecce6cfc0acff4818f20da49caae", "source_sha256": "a137d03b3b37332439a1592831d60479ff86315c7e6d6ed7da0fb799db0f13f7", "target_language": "c"}
// find-sessions.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:skills/tmux/scripts/find-sessions.sh
// auch in: OpenClaw@gateway2:skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <dirent.h>
#include <errno.h>
#include <fnmatch.h>

#define DEFAULT_TMPDIR "/tmp"
#define DEFAULT_SOCKET_DIR_SUFFIX "/clawdbot-tmux-sockets"
#define MAX_PATH_LEN 1024

void usage() {
    fprintf(stderr,
"Usage: find-sessions [-L socket-name|-S socket-path|-A] [-q pattern]\n"
"\n"
"List tmux sessions on a socket (default tmux socket if none provided).\n"
"\n"
"Options:\n"
"  -L, --socket       tmux socket name (passed to tmux -L)\n"
"  -S, --socket-path  tmux socket path (passed to tmux -S)\n"
"  -A, --all          scan all sockets under CLAWDBOT_TMUX_SOCKET_DIR\n"
"  -q, --query        case-insensitive substring to filter session names\n"
"  -h, --help         show this help\n");
}

int file_exists(const char *path) {
    struct stat buf;
    return stat(path, &buf) == 0;
}

int is_socket(const char *path) {
    struct stat buf;
    if (stat(path, &buf) != 0) {
        return 0;
    }
    return S_ISSOCK(buf.st_mode);
}

char* get_tmpdir() {
    char *tmpdir = getenv("TMPDIR");
    if (tmpdir == NULL || strlen(tmpdir) == 0) {
        tmpdir = DEFAULT_TMPDIR;
    }
    return tmpdir;
}

char* get_socket_dir() {
    char *socket_dir_env = getenv("CLAWDBOT_TMUX_SOCKET_DIR");
    if (socket_dir_env != NULL && strlen(socket_dir_env) > 0) {
        char *result = malloc(strlen(socket_dir_env) + 1);
        strcpy(result, socket_dir_env);
        return result;
    }

    char *tmpdir = get_tmpdir();
    char *result = malloc(strlen(tmpdir) + strlen(DEFAULT_SOCKET_DIR_SUFFIX) + 1);
    strcpy(result, tmpdir);
    strcat(result, DEFAULT_SOCKET_DIR_SUFFIX);
    return result;
}

int tmux_list_sessions(char **args, int arg_count, const char *query, const char *label) {
    char cmd[2048];
    cmd[0] = '\0';

    strcat(cmd, "tmux");
    for (int i = 0; i < arg_count; i++) {
        strcat(cmd, " ");
        strcat(cmd, args[i]);
    }
    strcat(cmd, " list-sessions -F '#{session_name}\\t#{session_attached}\\t#{session_created_string}' 2>/dev/null");

    FILE *fp = popen(cmd, "r");
    if (fp == NULL) {
        fprintf(stderr, "Failed to run command: %s\n", cmd);
        return 1;
    }

    char *sessions = NULL;
    size_t sessions_size = 0;
    char line[1024];
    while (fgets(line, sizeof(line), fp) != NULL) {
        size_t len = strlen(line);
        char *new_sessions = realloc(sessions, sessions_size + len + 1);
        if (new_sessions == NULL) {
            free(sessions);
            pclose(fp);
            return 1;
        }
        sessions = new_sessions;
        strcpy(sessions + sessions_size, line);
        sessions_size += len;
    }
    pclose(fp);

    if (sessions == NULL) {
        printf("No sessions found on %s\n", label);
        return 0;
    }

    // Apply query filter if specified
    char *filtered_sessions = sessions;
    if (query != NULL && strlen(query) > 0) {
        char *grep_cmd = malloc(strlen(sessions) + strlen(query) + 64);
        sprintf(grep_cmd, "echo -n '%s' | grep -i -- '%s'", sessions, query);
        
        FILE *grep_fp = popen(grep_cmd, "r");
        if (grep_fp != NULL) {
            char *grep_result = NULL;
            size_t grep_result_size = 0;
            char buffer[1024];
            while (fgets(buffer, sizeof(buffer), grep_fp) != NULL) {
                size_t len = strlen(buffer);
                char *new_result = realloc(grep_result, grep_result_size + len + 1);
                if (new_result == NULL) {
                    free(grep_result);
                    free(grep_cmd);
                    free(sessions);
                    pclose(grep_fp);
                    return 1;
                }
                grep_result = new_result;
                strcpy(grep_result + grep_result_size, buffer);
                grep_result_size += len;
            }
            pclose(grep_fp);
            
            if (grep_result != NULL) {
                free(sessions);
                sessions = grep_result;
                filtered_sessions = sessions;
            } else {
                free(sessions);
                free(grep_cmd);
                printf("No sessions found on %s\n", label);
                return 0;
            }
        }
        free(grep_cmd);
    }

    if (strlen(filtered_sessions) == 0) {
        printf("No sessions found on %s\n", label);
        free(sessions);
        return 0;
    }

    printf("Sessions on %s:\n", label);

    char *line_start = filtered_sessions;
    while (line_start != NULL) {
        char *line_end = strchr(line_start, '\n');
        if (line_end != NULL) {
            *line_end = '\0';
        }

        char name[256], attached_str[16], created[256];
        if (sscanf(line_start, "%255[^\t]\t%15[^\t]\t%255[^\t]", name, attached_str, created) == 3) {
            char *attached_label = (strcmp(attached_str, "1") == 0) ? "attached" : "detached";
            printf("  - %s (%s, started %s)\n", name, attached_label, created);
        }

        if (line_end != NULL) {
            *line_end = '\n';
            line_start = line_end + 1;
        } else {
            break;
        }
    }

    free(sessions);
    return 0;
}

int scan_all_sockets(const char *socket_dir, const char *query) {
    if (!file_exists(socket_dir)) {
        fprintf(stderr, "Socket directory not found: %s\n", socket_dir);
        return 1;
    }

    DIR *dir = opendir(socket_dir);
    if (dir == NULL) {
        fprintf(stderr, "Failed to open directory: %s\n", socket_dir);
        return 1;
    }

    struct dirent *entry;
    int found_socket = 0;
    int exit_code = 0;

    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.') continue;

        char full_path[MAX_PATH_LEN];
        snprintf(full_path, sizeof(full_path), "%s/%s", socket_dir, entry->d_name);

        if (is_socket(full_path)) {
            found_socket = 1;
            char *args[] = {"-S", full_path};
            int result = tmux_list_sessions(args, 2, query, full_path);
            if (result != 0) {
                exit_code = result;
            }
        }
    }

    closedir(dir);

    if (!found_socket) {
        fprintf(stderr, "No sockets found under %s\n", socket_dir);
        return 1;
    }

    return exit_code;
}

int main(int argc, char *argv[]) {
    char *socket_name = NULL;
    char *socket_path = NULL;
    char *query = NULL;
    int scan_all = 0;

    int i = 1;
    while (i < argc) {
        if (strcmp(argv[i], "-L") == 0 || strcmp(argv[i], "--socket") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Option %s requires an argument\n", argv[i]);
                return 1;
            }
            socket_name = argv[i+1];
            i += 2;
        } else if (strcmp(argv[i], "-S") == 0 || strcmp(argv[i], "--socket-path") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Option %s requires an argument\n", argv[i]);
                return 1;
            }
            socket_path = argv[i+1];
            i += 2;
        } else if (strcmp(argv[i], "-A") == 0 || strcmp(argv[i], "--all") == 0) {
            scan_all = 1;
            i++;
        } else if (strcmp(argv[i], "-q") == 0 || strcmp(argv[i], "--query") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "Option %s requires an argument\n", argv[i]);
                return 1;
            }
            query = argv[i+1];
            i += 2;
        } else if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0) {
            usage();
            return 0;
        } else {
            fprintf(stderr, "Unknown option: %s\n", argv[i]);
            usage();
            return 1;
        }
    }

    if (scan_all && (socket_name != NULL || socket_path != NULL)) {
        fprintf(stderr, "Cannot combine --all with -L or -S\n");
        return 1;
    }

    if (socket_name != NULL && socket_path != NULL) {
        fprintf(stderr, "Use either -L or -S, not both\n");
        return 1;
    }

    // Check if tmux exists
    if (system("command -v tmux >/dev/null 2>&1") != 0) {
        fprintf(stderr, "tmux not found in PATH\n");
        return 1;
    }

    if (scan_all) {
        char *socket_dir = get_socket_dir();
        int result = scan_all_sockets(socket_dir, query);
        free(socket_dir);
        return result;
    }

    char *tmux_args[8];
    int tmux_argc = 0;
    char label[512];

    if (socket_name != NULL) {
        tmux_args[tmux_argc++] = "-L";
        tmux_args[tmux_argc++] = socket_name;
        snprintf(label, sizeof(label), "socket name '%s'", socket_name);
    } else if (socket_path != NULL) {
        tmux_args[tmux_argc++] = "-S";
        tmux_args[tmux_argc++] = socket_path;
        snprintf(label, sizeof(label), "socket path '%s'", socket_path);
    } else {
        snprintf(label, sizeof(label), "default socket");
    }

    return tmux_list_sessions(tmux_args, tmux_argc, query, label);
}
