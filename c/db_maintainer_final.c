// abstraction-provenance: {"artifact_sha256": "957f7dfe18341f1bdf5ce5b2c144984514902bd498ff15550a79459c29bc57d1", "source_sha256": "6db6d29544c9f6ba2c699e0f701d325fb862911d31b819ea78a680f461efe86a", "target_language": "c"}
// db_maintainer_final.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_final.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>

#define MAX_PATH_LEN 4096
#define MAX_LINE_LEN 8192

// Define workspace paths
static const char *WORKSPACE = "/workspace";
static const char *DB_DIR = "/workspace/db";
static const char *BACKUP_DIR = "/workspace/db/backups";
static const char *LOG_DIR = "/workspace/logs/db-maintainer";
static const char *IMPORTANT_DIR = "/workspace/important";

// Simple logger to stdout
static void log_msg(const char *level, const char *msg) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char ts[20];
    strftime(ts, sizeof(ts), "%Y-%m-%d %H:%M:%S", tm_info);
    printf("[%s] [%s] %s\n", ts, level, msg);
}

// Create directory recursively if it doesn't exist
static int mkdir_p(const char *path) {
    char tmp[MAX_PATH_LEN];
    char *p = NULL;
    size_t len;

    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if (len > 0 && tmp[len - 1] == '/') tmp[len - 1] = 0;

    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
                return -1;
            }
            *p = '/';
        }
    }
    if (mkdir(tmp, 0755) != 0 && errno != EEXIST) {
        return -1;
    }
    return 0;
}

// Run a command and capture stdout
static char *run_command(const char *cmd, int timeout_seconds) {
    FILE *fp = NULL;
    char *output = NULL;
    size_t size = 0, capacity = 0;
    char buffer[1024];
    pid_t pid;
    int status;
    time_t start_time = time(NULL);

    // Fork and exec
    pid = fork();
    if (pid < 0) {
        perror("fork");
        return NULL;
    }

    if (pid == 0) {
        // Child process
        execl("/bin/sh", "sh", "-c", cmd, (char *)NULL);
        perror("execl");
        _exit(127);
    }

    // Parent process: wait for child with timeout
    while (1) {
        if (waitpid(pid, &status, WNOHANG) > 0) {
            break;
        }
        if (time(NULL) - start_time > timeout_seconds) {
            kill(pid, SIGKILL);
            waitpid(pid, &status, 0);
            return NULL;
        }
        usleep(100000); // 100ms
    }

    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        return NULL;
    }

    // Re-run command to capture output (since we can't easily capture in fork)
    fp = popen(cmd, "r");
    if (!fp) {
        return NULL;
    }

    while (fgets(buffer, sizeof(buffer), fp) != NULL) {
        size_t len = strlen(buffer);
        if (size + len + 1 > capacity) {
            capacity = capacity == 0 ? 1024 : capacity * 2;
            char *new_output = realloc(output, capacity);
            if (!new_output) {
                free(output);
                pclose(fp);
                return NULL;
            }
            output = new_output;
        }
        memcpy(output + size, buffer, len);
        size += len;
    }

    pclose(fp);

    if (output) {
        output[size] = '\0';
    }

    return output;
}

// Write content to file
static int write_file(const char *path, const char *content) {
    FILE *fp = fopen(path, "w");
    if (!fp) {
        return -1;
    }
    if (fputs(content, fp) == EOF) {
        fclose(fp);
        return -1;
    }
    fclose(fp);
    return 0;
}

// Copy file using system cp command
static int copy_file(const char *src, const char *dest) {
    char cmd[MAX_PATH_LEN * 2 + 10];
    snprintf(cmd, sizeof(cmd), "cp -p '%s' '%s'", src, dest);
    return system(cmd) == 0 ? 0 : -1;
}

// Check if file exists
static int file_exists(const char *path) {
    struct stat st;
    return stat(path, &st) == 0 && S_ISREG(st.st_mode);
}

// Get current timestamp string
static void get_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d_%H-%M", tm_info);
}

// Cleanup backups older than retention_days
static void cleanup_backups(int retention_days) {
    time_t now = time(NULL);
    time_t cutoff = now - (time_t)retention_days * 86400;
    DIR *dir = opendir(BACKUP_DIR);
    if (!dir) {
        log_msg("ERROR", "Failed to open backup directory");
        return;
    }

    struct dirent *entry;
    char backup_path[MAX_PATH_LEN];
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.') continue;

        snprintf(backup_path, sizeof(backup_path), "%s/%s", BACKUP_DIR, entry->d_name);
        struct stat st;
        if (stat(backup_path, &st) != 0 || !S_ISREG(st.st_mode)) continue;

        // Parse timestamp from filename: YYYY-MM-DD_HH-MM_dbname.bak
        char date_part[11], time_part[6];
        if (sscanf(entry->d_name, "%10[^_]_%5[^_]", date_part, time_part) != 2) {
            continue;
        }

        char datetime_str[20];
        snprintf(datetime_str, sizeof(datetime_str), "%s_%s", date_part, time_part);
        struct tm tm;
        memset(&tm, 0, sizeof(tm));
        if (strptime(datetime_str, "%Y-%m-%d_%H-%M", &tm) == NULL) {
            continue;
        }
        time_t backup_time = mktime(&tm);
        if (backup_time < cutoff) {
            if (unlink(backup_path) == 0) {
                log_msg("INFO", entry->d_name);
            } else {
                log_msg("ERROR", entry->d_name);
            }
        }
    }
    closedir(dir);
}

int main(void) {
    // Ensure directories exist
    if (mkdir_p(DB_DIR) != 0 || mkdir_p(BACKUP_DIR) != 0 ||
        mkdir_p(LOG_DIR) != 0 || mkdir_p(IMPORTANT_DIR) != 0) {
        log_msg("ERROR", "Failed to create required directories");
        return 1;
    }

    // Run tree command and update file
    char tree_cmd[MAX_PATH_LEN];
    snprintf(tree_cmd, sizeof(tree_cmd), "tree -a -L 8 '%s'", WORKSPACE);
    char *tree_output = run_command(tree_cmd, 60);
    if (!tree_output) {
        log_msg("ERROR", "tree command failed or timed out");
    }

    // Write tree file
    if (tree_output) {
        char header[MAX_LINE_LEN];
        char timestamp[20];
        time_t now = time(NULL);
        struct tm *tm_info = localtime(&now);
        strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
        snprintf(header, sizeof(header),
                 "# OpenClaw Workspace Tree\n"
                 "# Generated: %s\n"
                 "# Command: tree -a -L 8 %s\n"
                 "# Auto-generated by db-maintainer\n\n",
                 timestamp, WORKSPACE);

        char tree_file[MAX_PATH_LEN];
        snprintf(tree_file, sizeof(tree_file), "%s/openclaw-tree.txt", IMPORTANT_DIR);
        char *full_output = malloc(strlen(header) + strlen(tree_output) + 1);
        if (full_output) {
            strcpy(full_output, header);
            strcat(full_output, tree_output);
            if (write_file(tree_file, full_output) == 0) {
                log_msg("INFO", "Updated tree file");
            } else {
                log_msg("ERROR", "Failed to write tree file");
            }
            free(full_output);
        }
        free(tree_output);
    }

    // Run database update scripts
    char script_path[MAX_PATH_LEN];
    snprintf(script_path, sizeof(script_path), "%s/scripts/update_docs_db.py", WORKSPACE);
    char env_cmd[MAX_PATH_LEN];
    snprintf(env_cmd, sizeof(env_cmd), "OPENCLAW_WORKSPACE='%s' python3 '%s'", WORKSPACE, script_path);
    if (system(env_cmd) == 0) {
        log_msg("INFO", "Successfully ran update_docs_db.py");
    } else {
        log_msg("ERROR", "Script update_docs_db.py failed");
    }

    snprintf(script_path, sizeof(script_path), "%s/scripts/tree_indexer_v2.py", WORKSPACE);
    snprintf(env_cmd, sizeof(env_cmd), "OPENCLAW_WORKSPACE='%s' python3 '%s'", WORKSPACE, script_path);
    if (system(env_cmd) == 0) {
        log_msg("INFO", "Successfully ran tree_indexer_v2.py");
    } else {
        log_msg("ERROR", "Script tree_indexer_v2.py failed");
    }

    // Create backups
    char timestamp[20];
    get_timestamp(timestamp, sizeof(timestamp));
    const char *db_names[] = {"docs.db", "tree.db"};
    for (size_t i = 0; i < sizeof(db_names) / sizeof(db_names[0]); i++) {
        char src[MAX_PATH_LEN], dest[MAX_PATH_LEN];
        snprintf(src, sizeof(src), "%s/%s", DB_DIR, db_names[i]);
        if (!file_exists(src)) continue;

        snprintf(dest, sizeof(dest), "%s/%s_%s.bak", BACKUP_DIR, timestamp, db_names[i]);
        if (copy_file(src, dest) == 0) {
            log_msg("INFO", dest);
        } else {
            log_msg("ERROR", dest);
        }
    }

    // Cleanup old backups (retention 3 days)
    cleanup_backups(3);

    log_msg("INFO", "DB Maintainer cycle completed");
    return 0;
}
