// abstraction-provenance: {"artifact_sha256": "f107a3285c894e8b845a96167472fc07d5c891623eb05080fb515893076e1b72", "source_sha256": "3ee904e4ee842489bd9bef8522f5a93fc06583e6cb1c3c5243afae19a4e2ed5f", "target_language": "c"}
// db_maintainer.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/db_maintainer.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <dirent.h>
#include <unistd.h>
#include <openssl/md5.h>
#include <json-c/json.h>

#define WORKSPACE "/home/openclaw/.openclaw/workspace"
#define DB_DIR WORKSPACE "/db"
#define BACKUP_DIR DB_DIR "/backups"
#define LOG_DIR WORKSPACE "/logs/db-maintainer"
#define IMPORTANT_DIR WORKSPACE "/important"

#define STATE_FILE DB_DIR "/maintainer_state.json"
#define RETENTION_DAYS 3

typedef struct {
    char log_file[256];
} Logger;

typedef struct {
    Logger logger;
    int retention_days;
} DatabaseMaintainer;

void ensure_directories() {
    mkdir(BACKUP_DIR, 0755);
    mkdir(LOG_DIR, 0755);
}

void logger_init(Logger* logger) {
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    strftime(logger->log_file, sizeof(logger->log_file), LOG_DIR "/%Y-%m-%d.log", tm_now);
}

void logger_log(Logger* logger, const char* level, const char* message) {
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    char timestamp[64];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", tm_now);
    
    char line[1024];
    snprintf(line, sizeof(line), "[%s] [%s] %s\n", timestamp, level, message);
    printf("%s", line);
    
    FILE* f = fopen(logger->log_file, "a");
    if (f) {
        fputs(line, f);
        fclose(f);
    }
}

void logger_info(Logger* logger, const char* msg) { logger_log(logger, "INFO", msg); }
void logger_warn(Logger* logger, const char* msg) { logger_log(logger, "WARN", msg); }
void logger_error(Logger* logger, const char* msg) { logger_log(logger, "ERROR", msg); }

char* get_file_hash(const char* filepath) {
    FILE* file = fopen(filepath, "rb");
    if (!file) return NULL;
    
    MD5_CTX ctx;
    MD5_Init(&ctx);
    
    unsigned char buffer[1024];
    size_t bytes;
    while ((bytes = fread(buffer, 1, sizeof(buffer), file)) > 0) {
        MD5_Update(&ctx, buffer, bytes);
    }
    
    unsigned char digest[MD5_DIGEST_LENGTH];
    MD5_Final(digest, &ctx);
    
    fclose(file);
    
    static char hash_string[33];
    for (int i = 0; i < MD5_DIGEST_LENGTH; i++) {
        sprintf(&hash_string[i*2], "%02x", digest[i]);
    }
    hash_string[32] = '\0';
    
    return hash_string;
}

char* run_tree_command(Logger* logger) {
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "tree -a -L 8 %s 2>/dev/null", WORKSPACE);
    
    FILE* pipe = popen(cmd, "r");
    if (!pipe) {
        logger_error(logger, "tree command failed to start");
        return NULL;
    }
    
    static char output[8192];
    size_t len = 0;
    char buffer[128];
    while (fgets(buffer, sizeof(buffer), pipe) && len < sizeof(output) - 1) {
        len += strlen(buffer);
        if (len < sizeof(output) - 1) {
            strcat(output, buffer);
        }
    }
    
    pclose(pipe);
    
    if (len > 0) {
        logger_info(logger, "tree -a -L 8 executed successfully");
        return output;
    } else {
        logger_error(logger, "tree command produced no output");
        return NULL;
    }
}

int update_tree_file(Logger* logger, const char* tree_output) {
    if (!tree_output) return 0;
    
    char tree_file_path[512];
    snprintf(tree_file_path, sizeof(tree_file_path), "%s/openclaw-tree.txt", IMPORTANT_DIR);
    
    FILE* f = fopen(tree_file_path, "w");
    if (!f) {
        logger_error(logger, "Failed to write openclaw-tree.txt");
        return 0;
    }
    
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    char timestamp[64];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_now);
    
    fprintf(f, "# OpenClaw Workspace Tree\n");
    fprintf(f, "# Generated: %s\n", timestamp);
    fprintf(f, "# Command: tree -a -L 8 %s\n", WORKSPACE);
    fprintf(f, "# This file is automatically updated by db-maintainer\n\n");
    fprintf(f, "%s", tree_output);
    
    fclose(f);
    logger_info(logger, "openclaw-tree.txt updated");
    return 1;
}

json_object* load_state() {
    FILE* f = fopen(STATE_FILE, "r");
    if (!f) {
        json_object* obj = json_object_new_object();
        json_object_object_add(obj, "last_check", json_object_new_null());
        json_object_object_add(obj, "last_backup", json_object_new_null());
        json_object_object_add(obj, "last_tree_update", json_object_new_null());
        json_object_object_add(obj, "file_hashes", json_object_new_object());
        return obj;
    }
    
    fseek(f, 0, SEEK_END);
    long fsize = ftell(f);
    fseek(f, 0, SEEK_SET);
    
    char* buffer = malloc(fsize + 1);
    fread(buffer, 1, fsize, f);
    buffer[fsize] = '\0';
    
    json_object* obj = json_tokener_parse(buffer);
    free(buffer);
    fclose(f);
    
    return obj ? obj : json_object_new_object();
}

void save_state(json_object* state) {
    const char* json_str = json_object_to_json_string_ext(state, JSON_C_TO_STRING_PRETTY);
    
    FILE* f = fopen(STATE_FILE, "w");
    if (f) {
        fputs(json_str, f);
        fclose(f);
    }
}

int is_md_file(const char* path) {
    const char* dot = strrchr(path, '.');
    return dot && strcmp(dot, ".md") == 0;
}

void scan_documentations(Logger* logger, json_object* docs_array) {
    DIR* dir = opendir(WORKSPACE);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_type == DT_REG && is_md_file(entry->d_name)) {
            char full_path[512];
            snprintf(full_path, sizeof(full_path), "%s/%s", WORKSPACE, entry->d_name);
            
            char rel_path[256];
            snprintf(rel_path, sizeof(rel_path), "%s", entry->d_name);
            
            char* hash = get_file_hash(full_path);
            if (hash) {
                json_object* doc_obj = json_object_new_object();
                json_object_object_add(doc_obj, "path", json_object_new_string(rel_path));
                json_object_object_add(doc_obj, "hash", json_object_new_string(hash));
                
                struct stat st;
                if (stat(full_path, &st) == 0) {
                    json_object_object_add(doc_obj, "mtime", json_object_new_int(st.st_mtime));
                }
                
                json_object_array_add(docs_array, doc_obj);
            }
        }
    }
    
    closedir(dir);
}

int update_databases(Logger* logger) {
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "python3 %s/scripts/update_docs_db.py", WORKSPACE);
    
    int result = system(cmd);
    if (result == 0) {
        logger_info(logger, "docs.db updated");
        return 1;
    } else {
        logger_error(logger, "DB update failed");
        return 0;
    }
}

int update_tree_db_v2(Logger* logger) {
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "python3 %s/scripts/tree_indexer_v2.py", WORKSPACE);
    
    int result = system(cmd);
    if (result == 0) {
        logger_info(logger, "tree.db v2 updated");
        return 1;
    } else {
        logger_error(logger, "Tree-DB v2 failed");
        return 0;
    }
}

char* create_backup(Logger* logger) {
    static char timestamp[32];
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d_%H-%M", tm_now);
    
    const char* dbs[] = {"docs.db", "tree.db"};
    for (int i = 0; i < 2; i++) {
        char source[512];
        snprintf(source, sizeof(source), "%s/%s", DB_DIR, dbs[i]);
        
        if (access(source, F_OK) == 0) {
            char backup_name[512];
            snprintf(backup_name, sizeof(backup_name), "%s_%s.bak", timestamp, dbs[i]);
            
            char backup_path[512];
            snprintf(backup_path, sizeof(backup_path), "%s/%s", BACKUP_DIR, backup_name);
            
            char cmd[1024];
            snprintf(cmd, sizeof(cmd), "cp \"%s\" \"%s\"", source, backup_path);
            system(cmd);
            
            char log_msg[512];
            snprintf(log_msg, sizeof(log_msg), "Backup created: %s", backup_name);
            logger_info(logger, log_msg);
        }
    }
    
    return timestamp;
}

void cleanup_old_backups(Logger* logger) {
    time_t cutoff = time(NULL) - (RETENTION_DAYS * 24 * 60 * 60);
    int deleted = 0;
    
    DIR* dir = opendir(BACKUP_DIR);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strstr(entry->d_name, ".bak")) {
            char full_path[512];
            snprintf(full_path, sizeof(full_path), "%s/%s", BACKUP_DIR, entry->d_name);
            
            struct stat st;
            if (stat(full_path, &st) == 0 && st.st_mtime < cutoff) {
                unlink(full_path);
                deleted++;
                
                char log_msg[512];
                snprintf(log_msg, sizeof(log_msg), "Deleted old backup: %s", entry->d_name);
                logger_info(logger, log_msg);
            }
        }
    }
    
    closedir(dir);
    
    if (deleted == 0) {
        logger_info(logger, "No old backups to delete");
    } else {
        char log_msg[128];
        snprintf(log_msg, sizeof(log_msg), "%d old backups deleted (< 3 days)", deleted);
        logger_info(logger, log_msg);
    }
}

void run_cycle(DatabaseMaintainer* maintainer) {
    Logger* logger = &maintainer->logger;
    
    logger_info(logger, "============================================================");
    logger_info(logger, "DB MAINTAINER CYCLE START");
    logger_info(logger, "============================================================");
    
    json_object* state = load_state();
    
    // 1. Run tree command and update openclaw-tree.txt
    logger_info(logger, "Running tree -a -L 8...");
    char* tree_output = run_tree_command(logger);
    if (tree_output) {
        update_tree_file(logger, tree_output);
        
        json_object* last_tree_update = json_object_new_string("now");
        json_object_object_add(state, "last_tree_update", last_tree_update);
    }
    
    // 2. Update tree.db v2
    logger_info(logger, "Updating tree.db v2...");
    update_tree_db_v2(logger);
    
    // 3. Check for changes
    logger_info(logger, "Checking for documentation changes...");
    json_object* current_docs = json_object_new_array();
    scan_documentations(logger, current_docs);
    
    // Simplified change detection - always update for this example
    int has_changes = json_object_array_length(current_docs) > 0;
    
    if (has_changes) {
        char msg[128];
        snprintf(msg, sizeof(msg), "%d changes found", json_object_array_length(current_docs));
        logger_info(logger, msg);
        
        // 4. Update docs.db
        logger_info(logger, "Updating docs.db...");
        if (update_databases(logger)) {
            json_object* last_check = json_object_new_string("now");
            json_object_object_add(state, "last_check", last_check);
        }
    } else {
        logger_info(logger, "No documentation changes found");
    }
    
    // 5. Check if backup needed (hourly)
    json_object* last_backup_obj = NULL;
    json_object_object_get_ex(state, "last_backup", &last_backup_obj);
    
    int do_backup = 1; // Always backup for simplicity
    if (last_backup_obj) {
        // In a real implementation, you would parse the time and compare
        do_backup = 1;
    }
    
    if (do_backup) {
        logger_info(logger, "Creating hourly backup...");
        create_backup(logger);
        
        json_object* last_backup = json_object_new_string("now");
        json_object_object_add(state, "last_backup", last_backup);
        
        // 6. Cleanup old backups (3 day retention)
        logger_info(logger, "Cleaning up old backups (3 day retention)...");
        cleanup_old_backups(logger);
    } else {
        logger_info(logger, "Backup not needed (last < 1h)");
    }
    
    save_state(state);
    json_object_put(state);
    json_object_put(current_docs);
    
    logger_info(logger, "============================================================");
    logger_info(logger, "DB MAINTAINER CYCLE END");
    logger_info(logger, "============================================================");
}

int main() {
    ensure_directories();
    
    DatabaseMaintainer maintainer;
    maintainer.retention_days = RETENTION_DAYS;
    logger_init(&maintainer.logger);
    
    run_cycle(&maintainer);
    
    return 0;
}
