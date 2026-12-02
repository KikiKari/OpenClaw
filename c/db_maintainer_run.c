// abstraction-provenance: {"artifact_sha256": "9433921105084529045826a742264649fec43d63bd6e3b8be66b492fdd835f8a", "source_sha256": "ab1e01c1ba8a3bc17989c7fa2bce58de35ce163fc74567481397e2689adf3ba6", "target_language": "c"}
// db_maintainer_run.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_run.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <dirent.h>
#include <sys/stat.h>
#include <errno.h>
#include <unistd.h>
#include <limits.h>

#define MAX_LINE_LEN 4096
#define MAX_PATH_LEN 4096
#define MAX_DEPTH 8
#define BACKUP_RETENTION_DAYS 3

// Helper function to get current timestamp in format YYYY-MM-DD_HH-MM
void get_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d_%H-%M", tm_info);
}

// Helper function to get current timestamp in format YYYY-MM-DD HH:MM:SS
void get_log_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d %H:%M:%S", tm_info);
}

// Helper function to get today's date in format YYYY-MM-DD
void get_date(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d", tm_info);
}

// Simple logger
typedef struct {
    char log_path[MAX_PATH_LEN];
} Logger;

void logger_init(Logger *logger) {
    char date_str[16];
    get_date(date_str, sizeof(date_str));
    snprintf(logger->log_path, sizeof(logger->log_path), "logs/db-maintainer/%s.log", date_str);
}

void logger_log(Logger *logger, const char *level, const char *msg) {
    char ts[32];
    get_log_timestamp(ts, sizeof(ts));
    char line[MAX_LINE_LEN];
    snprintf(line, sizeof(line), "[%s] [%s] %s", ts, level, msg);
    printf("%s\n", line);
    
    FILE *f = fopen(logger->log_path, "a");
    if (f) {
        fprintf(f, "%s\n", line);
        fclose(f);
    }
}

void logger_info(Logger *logger, const char *msg) { logger_log(logger, "INFO", msg); }
void logger_warn(Logger *logger, const char *msg) { logger_log(logger, "WARN", msg); }
void logger_error(Logger *logger, const char *msg) { logger_log(logger, "ERROR", msg); }

// Create directory recursively
int mkdir_recursive(const char *path) {
    char tmp[MAX_PATH_LEN];
    char *p = NULL;
    size_t len;

    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if (len > 0 && tmp[len - 1] == '/')
        tmp[len - 1] = 0;
    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            if (mkdir(tmp, 0755) != 0 && errno != EEXIST)
                return -1;
            *p = '/';
        }
    }
    if (mkdir(tmp, 0755) != 0 && errno != EEXIST)
        return -1;
    return 0;
}

// Get workspace path (parent of parent of executable)
void get_workspace_path(char *path, size_t size) {
    char exe_path[MAX_PATH_LEN];
    ssize_t len = readlink("/proc/self/exe", exe_path, sizeof(exe_path) - 1);
    if (len == -1) {
        // Fallback: use current directory
        getcwd(exe_path, sizeof(exe_path));
    } else {
        exe_path[len] = '\0';
    }
    
    // Go up two directories
    char *last_slash = strrchr(exe_path, '/');
    if (last_slash) *last_slash = '\0';
    last_slash = strrchr(exe_path, '/');
    if (last_slash) *last_slash = '\0';
    
    strncpy(path, exe_path, size - 1);
    path[size - 1] = '\0';
}

// Generate tree representation
void generate_tree_recursive(const char *path, const char *prefix, int depth, int max_depth, char *output, size_t *out_len) {
    if (depth > max_depth) return;
    
    DIR *dir = opendir(path);
    if (!dir) {
        return;
    }
    
    // Collect entries
    char **entries = NULL;
    int count = 0;
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_name[0] == '.') continue;
        entries = realloc(entries, (count + 1) * sizeof(char*));
        entries[count] = strdup(entry->d_name);
        count++;
    }
    closedir(dir);
    
    if (count == 0) {
        free(entries);
        return;
    }
    
    // Sort entries (simple bubble sort)
    for (int i = 0; i < count - 1; i++) {
        for (int j = 0; j < count - i - 1; j++) {
            if (strcmp(entries[j], entries[j+1]) > 0) {
                char *tmp = entries[j];
                entries[j] = entries[j+1];
                entries[j+1] = tmp;
            }
        }
    }
    
    // Process entries
    for (int i = 0; i < count; i++) {
        char full_path[MAX_PATH_LEN];
        snprintf(full_path, sizeof(full_path), "%s/%s", path, entries[i]);
        
        struct stat st;
        if (stat(full_path, &st) != 0) {
            free(entries[i]);
            continue;
        }
        
        const char *connector = (i < count - 1) ? "├─ " : "└─ ";
        size_t written = snprintf(output + *out_len, MAX_LINE_LEN - *out_len, "%s%s%s\n", prefix, connector, entries[i]);
        *out_len += written;
        
        if (S_ISDIR(st.st_mode)) {
            char new_prefix[MAX_LINE_LEN];
            snprintf(new_prefix, sizeof(new_prefix), "%s%s", prefix, (i < count - 1) ? "│   " : "    ");
            generate_tree_recursive(full_path, new_prefix, depth + 1, max_depth, output, out_len);
        }
        
        free(entries[i]);
    }
    free(entries);
}

void generate_tree(char *output, size_t *out_len) {
    *out_len = 0;
    char workspace[MAX_PATH_LEN];
    get_workspace_path(workspace, sizeof(workspace));
    generate_tree_recursive(workspace, "", 0, MAX_DEPTH, output, out_len);
}

// Write tree file
int write_tree_file(Logger *logger) {
    char tree_content[MAX_LINE_LEN];
    size_t len = 0;
    generate_tree(tree_content, &len);
    
    if (len == 0) {
        logger_warn(logger, "Tree content is empty, not writing file.");
        return 0;
    }
    
    char header[MAX_LINE_LEN];
    char timestamp[32];
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    snprintf(header, sizeof(header), "# OpenClaw Workspace Tree\n# Generated: %s\n# Command: generated by db_maintainer_run\n\n", timestamp);
    
    char out_path[MAX_PATH_LEN];
    char workspace[MAX_PATH_LEN];
    get_workspace_path(workspace, sizeof(workspace));
    snprintf(out_path, sizeof(out_path), "%s/important/openclaw-tree.txt", workspace);
    
    // Ensure important directory exists
    char important_dir[MAX_PATH_LEN];
    snprintf(important_dir, sizeof(important_dir), "%s/important", workspace);
    mkdir_recursive(important_dir);
    
    FILE *f = fopen(out_path, "w");
    if (!f) {
        logger_error(logger, "Failed to write tree file");
        return 0;
    }
    
    fprintf(f, "%s", header);
    fprintf(f, "%s", tree_content);
    fclose(f);
    
    logger_info(logger, "Wrote tree snapshot to openclaw-tree.txt");
    return 1;
}

// Backup a database file
int backup_db(Logger *logger, const char *db_name) {
    char workspace[MAX_PATH_LEN];
    get_workspace_path(workspace, sizeof(workspace));
    
    char src_path[MAX_PATH_LEN];
    snprintf(src_path, sizeof(src_path), "%s/db/%s", workspace, db_name);
    
    struct stat st;
    if (stat(src_path, &st) != 0) {
        logger_warn(logger, "docs.db or tree.db not found, skipping backup.");
        return 0;
    }
    
    char timestamp[32];
    get_timestamp(timestamp, sizeof(timestamp));
    
    char dest_path[MAX_PATH_LEN];
    snprintf(dest_path, sizeof(dest_path), "%s/db/backups/%s_%s.bak", workspace, timestamp, db_name);
    
    // Ensure backup directory exists
    char backup_dir[MAX_PATH_LEN];
    snprintf(backup_dir, sizeof(backup_dir), "%s/db/backups", workspace);
    mkdir_recursive(backup_dir);
    
    // Copy file
    FILE *src = fopen(src_path, "rb");
    if (!src) {
        logger_error(logger, "Failed to open source file for backup");
        return 0;
    }
    
    FILE *dest = fopen(dest_path, "wb");
    if (!dest) {
        logger_error(logger, "Failed to create backup file");
        fclose(src);
        return 0;
    }
    
    char buffer[8192];
    size_t bytes;
    while ((bytes = fread(buffer, 1, sizeof(buffer), src)) > 0) {
        fwrite(buffer, 1, bytes, dest);
    }
    
    fclose(src);
    fclose(dest);
    
    logger_info(logger, "Backup created");
    return 1;
}

// Cleanup old backups
void cleanup_backups(Logger *logger) {
    char workspace[MAX_PATH_LEN];
    get_workspace_path(workspace, sizeof(workspace));
    
    char backup_dir[MAX_PATH_LEN];
    snprintf(backup_dir, sizeof(backup_dir), "%s/db/backups", workspace);
    
    DIR *dir = opendir(backup_dir);
    if (!dir) {
        logger_warn(logger, "Could not open backup directory");
        return;
    }
    
    time_t now = time(NULL);
    time_t cutoff = now - (BACKUP_RETENTION_DAYS * 24 * 60 * 60);
    
    struct dirent *entry;
    int removed = 0;
    
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_type != DT_REG && entry->d_type != DT_UNKNOWN) continue;
        
        char full_path[MAX_PATH_LEN];
        snprintf(full_path, sizeof(full_path), "%s/%s", backup_dir, entry->d_name);
        
        // Check if filename matches pattern YYYY-MM-DD_HH-MM_*.bak
        if (strlen(entry->d_name) < 17) continue;
        if (entry->d_name[4] != '-' || entry->d_name[7] != '-' || 
            entry->d_name[10] != '_' || entry->d_name[13] != '-') continue;
        
        // Parse date and time
        char date_str[16];
        strncpy(date_str, entry->d_name, 16);
        date_str[16] = '\0';
        
        struct tm tm_info;
        memset(&tm_info, 0, sizeof(tm_info));
        if (sscanf(date_str, "%04d-%02d-%02d_%02d-%02d", 
                   &tm_info.tm_year, &tm_info.tm_mon, &tm_info.tm_mday,
                   &tm_info.tm_hour, &tm_info.tm_min) != 5) {
            continue;
        }
        tm_info.tm_year -= 1900;
        tm_info.tm_mon -= 1;
        tm_info.tm_isdst = -1;
        
        time_t file_time = mktime(&tm_info);
        if (file_time < cutoff) {
            if (unlink(full_path) == 0) {
                removed++;
                logger_info(logger, "Old backup removed");
            }
        }
    }
    closedir(dir);
    
    if (removed == 0) {
        logger_info(logger, "No old backups to remove.");
    }
}

// Load state from JSON file (simplified parsing)
void load_state(const char *workspace, char *last_check, char *last_backup, char *last_tree_update) {
    char state_path[MAX_PATH_LEN];
    snprintf(state_path, sizeof(state_path), "%s/db/maintainer_state.json", workspace);
    
    FILE *f = fopen(state_path, "r");
    if (!f) {
        last_check[0] = '\0';
        last_backup[0] = '\0';
        last_tree_update[0] = '\0';
        return;
    }
    
    char line[MAX_LINE_LEN];
    last_check[0] = '\0';
    last_backup[0] = '\0';
    last_tree_update[0] = '\0';
    
    while (fgets(line, sizeof(line), f)) {
        if (strstr(line, "\"last_check\"")) {
            char *start = strchr(line, '"');
            if (start) {
                start = strchr(start + 1, '"');
                if (start) {
                    start++;
                    char *end = strchr(start, '"');
                    if (end) {
                        *end = '\0';
                        strncpy(last_check, start, 63);
                        last_check[63] = '\0';
                    }
                }
            }
        } else if (strstr(line, "\"last_backup\"")) {
            char *start = strchr(line, '"');
            if (start) {
                start = strchr(start + 1, '"');
                if (start) {
                    start++;
                    char *end = strchr(start, '"');
                    if (end) {
                        *end = '\0';
                        strncpy(last_backup, start, 63);
                        last_backup[63] = '\0';
                    }
                }
            }
        } else if (strstr(line, "\"last_tree_update\"")) {
            char *start = strchr(line, '"');
            if (start) {
                start = strchr(start + 1, '"');
                if (start) {
                    start++;
                    char *end = strchr(start, '"');
                    if (end) {
                        *end = '\0';
                        strncpy(last_tree_update, start, 63);
                        last_tree_update[63] = '\0';
                    }
                }
            }
        }
    }
    fclose(f);
}

// Save state to JSON file (simplified)
void save_state(const char *workspace, const char *last_check, const char *last_backup, const char *last_tree_update) {
    char state_path[MAX_PATH_LEN];
    snprintf(state_path, sizeof(state_path), "%s/db/maintainer_state.json", workspace);
    
    FILE *f = fopen(state_path, "w");
    if (!f) {
        return;
    }
    
    fprintf(f, "{\n");
    fprintf(f, "  \"last_check\": \"%s\",\n", last_check ? last_check : "null");
    fprintf(f, "  \"last_backup\": \"%s\",\n", last_backup ? last_backup : "null");
    fprintf(f, "  \"last_tree_update\": \"%s\",\n", last_tree_update ? last_tree_update : "null");
    fprintf(f, "  \"file_hashes\": {}\n");
    fprintf(f, "}\n");
    
    fclose(f);
}

int main() {
    char workspace[MAX_PATH_LEN];
    get_workspace_path(workspace, sizeof(workspace));
    
    // Ensure directories exist
    char backup_dir[MAX_PATH_LEN], log_dir[MAX_PATH_LEN], important_dir[MAX_PATH_LEN];
    snprintf(backup_dir, sizeof(backup_dir), "%s/db/backups", workspace);
    snprintf(log_dir, sizeof(log_dir), "%s/logs/db-maintainer", workspace);
    snprintf(important_dir, sizeof(important_dir), "%s/important", workspace);
    
    mkdir_recursive(backup_dir);
    mkdir_recursive(log_dir);
    mkdir_recursive(important_dir);
    
    Logger logger;
    logger_init(&logger);
    
    logger_info(&logger, "=== DB Maintainer run start ===");
    
    char last_check[64], last_backup[64], last_tree_update[64];
    load_state(workspace, last_check, last_backup, last_tree_update);
    
    // Tree snapshot
    if (write_tree_file(&logger)) {
        char timestamp[32];
        time_t now = time(NULL);
        struct tm *tm_info = localtime(&now);
        strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
        strncpy(last_tree_update, timestamp, sizeof(last_tree_update) - 1);
        last_tree_update[sizeof(last_tree_update) - 1] = '\0';
    }
    
    // Backups
    int backed_up = 0;
    if (backup_db(&logger, "docs.db")) backed_up = 1;
    if (backup_db(&logger, "tree.db")) backed_up = 1;
    
    if (backed_up) {
        char timestamp[32];
        time_t now = time(NULL);
        struct tm *tm_info = localtime(&now);
        strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
        strncpy(last_backup, timestamp, sizeof(last_backup) - 1);
        last_backup[sizeof(last_backup) - 1] = '\0';
    }
    
    // Cleanup old backups
    cleanup_backups(&logger);
    
    // Update last_check timestamp
    char timestamp[32];
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    strncpy(last_check, timestamp, sizeof(last_check) - 1);
    last_check[sizeof(last_check) - 1] = '\0';
    
    save_state(workspace, last_check, last_backup, last_tree_update);
    
    logger_info(&logger, "=== DB Maintainer run end ===");
    
    return 0;
}
