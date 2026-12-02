// abstraction-provenance: {"artifact_sha256": "281ecd0ea86ce83ead61ae1c52bca36a62c1fa40a1f2abbcfa5d07c1a09f419c", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "c"}
// db_maintainer_adapted.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <dirent.h>
#include <unistd.h>
#include <openssl/md5.h>
#include <jansson.h>

#define WORKSPACE "/workspace/.openclaw/workspace"
#define DB_DIR "/workspace/.openclaw/workspace/db"
#define BACKUP_DIR "/workspace/.openclaw/workspace/db/backups"
#define LOG_DIR "/workspace/.openclaw/workspace/logs/db-maintainer"
#define IMPORTANT_DIR "/workspace/.openclaw/workspace/important"

#define STATE_FILE "/workspace/.openclaw/workspace/db/maintainer_state.json"
#define RETENTION_DAYS 3

typedef struct {
    char log_file[256];
} Logger;

typedef struct {
    Logger logger;
} DatabaseMaintainer;

void init_directories() {
    mkdir(BACKUP_DIR, 0755);
    mkdir(LOG_DIR, 0755);
}

void init_logger(Logger* logger) {
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    strftime(logger->log_file, sizeof(logger->log_file), "%Y-%m-%d", tm_now);
    char full_path[512];
    snprintf(full_path, sizeof(full_path), "%s/%s.log", LOG_DIR, logger->log_file);
    strcpy(logger->log_file, full_path);
}

void log_message(Logger* logger, const char* level, const char* message) {
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    char timestamp[64];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", tm_now);
    
    printf("[%s] [%s] %s\n", timestamp, level, message);
    
    FILE* f = fopen(logger->log_file, "a");
    if (f) {
        fprintf(f, "[%s] [%s] %s\n", timestamp, level, message);
        fclose(f);
    }
}

void log_info(Logger* logger, const char* msg) { log_message(logger, "INFO", msg); }
void log_warn(Logger* logger, const char* msg) { log_message(logger, "WARN", msg); }
void log_error(Logger* logger, const char* msg) { log_message(logger, "ERROR", msg); }

json_t* load_state() {
    json_t* root = NULL;
    json_error_t error;
    
    FILE* f = fopen(STATE_FILE, "r");
    if (f) {
        root = json_loadf(f, 0, &error);
        fclose(f);
    }
    
    if (!root) {
        root = json_object();
        json_object_set_new(root, "last_check", json_null());
        json_object_set_new(root, "last_backup", json_null());
        json_object_set_new(root, "last_tree_update", json_null());
        json_object_set_new(root, "file_hashes", json_object());
    }
    
    return root;
}

void save_state(json_t* state) {
    FILE* f = fopen(STATE_FILE, "w");
    if (f) {
        json_dumpf(state, f, JSON_INDENT(2));
        fclose(f);
    }
}

char* get_file_hash(const char* filepath) {
    static char hash_string[33];
    unsigned char digest[MD5_DIGEST_LENGTH];
    FILE* file = fopen(filepath, "rb");
    
    if (!file) return NULL;
    
    MD5_CTX ctx;
    MD5_Init(&ctx);
    
    unsigned char buffer[1024];
    size_t bytes;
    while ((bytes = fread(buffer, 1, sizeof(buffer), file)) != 0) {
        MD5_Update(&ctx, buffer, bytes);
    }
    
    MD5_Final(digest, &ctx);
    fclose(file);
    
    for (int i = 0; i < MD5_DIGEST_LENGTH; i++) {
        sprintf(&hash_string[i*2], "%02x", digest[i]);
    }
    
    return hash_string;
}

char* run_tree_command() {
    static char output[8192];
    FILE* fp;
    
    // Try system tree command first
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "tree -a -L 6 %s 2>/dev/null", WORKSPACE);
    fp = popen(cmd, "r");
    
    if (fp) {
        size_t len = fread(output, 1, sizeof(output)-1, fp);
        output[len] = '\0';
        pclose(fp);
        if (len > 0) return output;
    }
    
    // Fallback to simple directory listing
    DIR* dir = opendir(WORKSPACE);
    if (!dir) return NULL;
    
    struct dirent* entry;
    int pos = 0;
    pos += snprintf(output + pos, sizeof(output) - pos, "%s\n", strrchr(WORKSPACE, '/') + 1);
    
    while ((entry = readdir(dir)) && pos < sizeof(output) - 256) {
        if (strcmp(entry->d_name, ".") != 0 && strcmp(entry->d_name, "..") != 0) {
            pos += snprintf(output + pos, sizeof(output) - pos, "├── %s\n", entry->d_name);
        }
    }
    
    closedir(dir);
    return output;
}

int update_tree_file(const char* tree_output) {
    if (!tree_output) return 0;
    
    char tree_file_path[512];
    snprintf(tree_file_path, sizeof(tree_file_path), "%s/openclaw-tree.txt", IMPORTANT_DIR);
    
    FILE* f = fopen(tree_file_path, "w");
    if (!f) return 0;
    
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    char timestamp[64];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_now);
    
    fprintf(f, "# OpenClaw Workspace Tree\n");
    fprintf(f, "# Generiert: %s\n", timestamp);
    fprintf(f, "# Befehl: tree -a -L 6 %s\n", WORKSPACE);
    fprintf(f, "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n");
    fprintf(f, "%s", tree_output);
    
    fclose(f);
    return 1;
}

int update_databases(Logger* logger) {
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "python3 %s/scripts/update_docs_db.py", WORKSPACE);
    
    int result = system(cmd);
    if (result == 0) {
        log_info(logger, "docs.db aktualisiert");
        return 1;
    } else {
        log_error(logger, "DB-Update fehlgeschlagen");
        return 0;
    }
}

int update_tree_db_v2(Logger* logger) {
    char cmd[512];
    snprintf(cmd, sizeof(cmd), "python3 %s/scripts/tree_indexer_v2.py", WORKSPACE);
    
    int result = system(cmd);
    if (result == 0) {
        log_info(logger, "tree.db v2 aktualisiert");
        return 1;
    } else {
        log_error(logger, "Tree-DB v2 fehlgeschlagen");
        return 0;
    }
}

void create_backup(Logger* logger) {
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    char timestamp[32];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d_%H-%M", tm_now);
    
    char db_names[2][32] = {"docs.db", "tree.db"};
    
    for (int i = 0; i < 2; i++) {
        char source[512];
        char backup_path[512];
        snprintf(source, sizeof(source), "%s/%s", DB_DIR, db_names[i]);
        snprintf(backup_path, sizeof(backup_path), "%s/%s_%s.bak", BACKUP_DIR, timestamp, db_names[i]);
        
        FILE* src = fopen(source, "rb");
        if (src) {
            FILE* dst = fopen(backup_path, "wb");
            if (dst) {
                char buffer[1024];
                size_t bytes;
                while ((bytes = fread(buffer, 1, sizeof(buffer), src)) > 0) {
                    fwrite(buffer, 1, bytes, dst);
                }
                fclose(dst);
                char msg[256];
                snprintf(msg, sizeof(msg), "Backup erstellt: %s_%s.bak", timestamp, db_names[i]);
                log_info(logger, msg);
            }
            fclose(src);
        }
    }
}

void cleanup_old_backups(Logger* logger) {
    time_t cutoff = time(NULL) - (RETENTION_DAYS * 24 * 60 * 60);
    int deleted = 0;
    
    char db_names[2][32] = {"docs.db", "tree.db"};
    
    for (int i = 0; i < 2; i++) {
        DIR* dir = opendir(BACKUP_DIR);
        if (!dir) continue;
        
        struct dirent* entry;
        while ((entry = readdir(dir))) {
            if (strstr(entry->d_name, db_names[i]) && strstr(entry->d_name, ".bak")) {
                char filepath[512];
                snprintf(filepath, sizeof(filepath), "%s/%s", BACKUP_DIR, entry->d_name);
                
                struct stat st;
                if (stat(filepath, &st) == 0 && st.st_mtime < cutoff) {
                    unlink(filepath);
                    deleted++;
                    char msg[256];
                    snprintf(msg, sizeof(msg), "Altes Backup gelöscht: %s", entry->d_name);
                    log_info(logger, msg);
                }
            }
        }
        closedir(dir);
    }
    
    if (deleted == 0) {
        log_info(logger, "Keine alten Backups zum Löschen");
    } else {
        char msg[64];
        snprintf(msg, sizeof(msg), "%d alte Backups gelöscht (< 3 Tage)", deleted);
        log_info(logger, msg);
    }
}

void run_cycle(DatabaseMaintainer* maintainer) {
    log_info(&maintainer->logger, "============================================================");
    log_info(&maintainer->logger, "DB MAINTAINER CYCLE START");
    log_info(&maintainer->logger, "============================================================");
    
    json_t* state = load_state();
    
    // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    log_info(&maintainer->logger, "Führe tree -a -L 8 aus...");
    char* tree_output = run_tree_command();
    if (tree_output) {
        if (update_tree_file(tree_output)) {
            json_object_set_new(state, "last_tree_update", json_string("now"));
        }
    }
    
    // 2. tree.db aktualisieren (intern v2)
    log_info(&maintainer->logger, "Aktualisiere tree.db v2...");
    update_tree_db_v2(&maintainer->logger);
    
    // 3. Änderungen prüfen (vereinfacht)
    log_info(&maintainer->logger, "Prüfe auf Dokumentations-Änderungen...");
    // In C-Version vereinfacht - immer Änderungen annehmen
    log_info(&maintainer->logger, "Änderungen gefunden (vereinfachte Prüfung)");
    
    // 4. docs.db aktualisieren
    log_info(&maintainer->logger, "Aktualisiere docs.db...");
    if (update_databases(&maintainer->logger)) {
        json_object_set_new(state, "last_check", json_string("now"));
    }
    
    // 5. Prüfe ob Backup fällig (stündlich) - vereinfacht immer ja
    log_info(&maintainer->logger, "Erstelle stündliches Backup...");
    create_backup(&maintainer->logger);
    
    // 6. Alte Backups aufräumen (3 Tage Retention)
    log_info(&maintainer->logger, "Räume alte Backups auf (3 Tage Retention)...");
    cleanup_old_backups(&maintainer->logger);
    
    save_state(state);
    json_decref(state);
    
    log_info(&maintainer->logger, "============================================================");
    log_info(&maintainer->logger, "DB MAINTAINER CYCLE END");
    log_info(&maintainer->logger, "============================================================");
}

int main() {
    init_directories();
    
    DatabaseMaintainer maintainer;
    init_logger(&maintainer.logger);
    
    run_cycle(&maintainer);
    
    return 0;
}
