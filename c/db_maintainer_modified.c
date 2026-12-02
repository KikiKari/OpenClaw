// abstraction-provenance: {"artifact_sha256": "c831c1aa444c1513a293bb088b6b109f6f6c9e8b5fc60940d3838e7125cc8e47", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "c"}
// db_maintainer_modified.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
// auch in: OpenClaw@gateway2:db_maintainer_fixed.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <dirent.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <errno.h>
#include <libgen.h>
#include <limits.h>
#include <fcntl.h>
#include <md5.h>

#define MAX_PATH_LEN 4096
#define MAX_LINE_LEN 1024
#define MAX_FILES 10000
#define MAX_HASH_LEN 33

typedef struct {
    char path[MAX_PATH_LEN];
    char hash[MAX_HASH_LEN];
    time_t mtime;
} DocInfo;

typedef struct {
    char last_check[64];
    char last_backup[64];
    char last_tree_update[64];
    DocInfo file_hashes[MAX_FILES];
    int file_count;
} MaintainerState;

// Globale Pfade
static const char *WORKSPACE = "/home/openclaw/.openclaw/workspace";
static const char *DB_DIR = "/home/openclaw/.openclaw/workspace/db";
static const char *BACKUP_DIR = "/home/openclaw/.openclaw/workspace/db/backups";
static const char *LOG_DIR = "/home/openclaw/.openclaw/workspace/logs/db-maintainer";
static const char *IMPORTANT_DIR = "/home/openclaw/.openclaw/workspace/important";

// Hilfsfunktionen für Logger
static FILE *log_file_handle = NULL;
static char current_log_file[MAX_PATH_LEN];

static void init_logger(void) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char date_str[16];
    strftime(date_str, sizeof(date_str), "%Y-%m-%d", tm_info);
    snprintf(current_log_file, sizeof(current_log_file), "%s/%s.log", LOG_DIR, date_str);
    
    log_file_handle = fopen(current_log_file, "a");
    if (!log_file_handle) {
        fprintf(stderr, "Fehler beim Öffnen der Log-Datei: %s\n", current_log_file);
        exit(1);
    }
}

static void log_message(const char *level, const char *message) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char timestamp[32];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", tm_info);
    
    char line[MAX_LINE_LEN];
    snprintf(line, sizeof(line), "[%s] [%s] %s\n", timestamp, level, message);
    
    printf("%s", line);
    if (log_file_handle) {
        fputs(line, log_file_handle);
        fflush(log_file_handle);
    }
}

static void log_info(const char *msg) { log_message("INFO", msg); }
static void log_warn(const char *msg) { log_message("WARN", msg); }
static void log_error(const char *msg) { log_message("ERROR", msg); }

// Verzeichnisse erstellen
static void ensure_directory(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) {
        if (mkdir(path, 0755) != 0) {
            log_error("Konnte Verzeichnis nicht erstellen");
            exit(1);
        }
    } else if (!S_ISDIR(st.st_mode)) {
        log_error("Pfad existiert, ist aber kein Verzeichnis");
        exit(1);
    }
}

// MD5-Hash berechnen
static int compute_file_hash(const char *filepath, char *hash_out) {
    FILE *file = fopen(filepath, "rb");
    if (!file) {
        return -1;
    }
    
    MD5_CTX ctx;
    MD5_Init(&ctx);
    
    unsigned char buffer[8192];
    size_t bytes;
    while ((bytes = fread(buffer, 1, sizeof(buffer), file)) > 0) {
        MD5_Update(&ctx, buffer, bytes);
    }
    
    unsigned char digest[16];
    MD5_Final(digest, &ctx);
    
    fclose(file);
    
    for (int i = 0; i < 16; i++) {
        sprintf(hash_out + i*2, "%02x", digest[i]);
    }
    hash_out[32] = '\0';
    
    return 0;
}

// JSON-Datei laden (vereinfacht)
static int load_state(const char *state_file, MaintainerState *state) {
    memset(state, 0, sizeof(MaintainerState));
    
    FILE *file = fopen(state_file, "r");
    if (!file) {
        return -1;
    }
    
    char line[MAX_LINE_LEN];
    while (fgets(line, sizeof(line), file)) {
        char key[64], value[MAX_LINE_LEN];
        if (sscanf(line, "\"%63[^\"]\" : \"%1023[^\"]\"", key, value) == 2) {
            if (strcmp(key, "last_check") == 0) {
                strncpy(state->last_check, value, sizeof(state->last_check) - 1);
            } else if (strcmp(key, "last_backup") == 0) {
                strncpy(state->last_backup, value, sizeof(state->last_backup) - 1);
            } else if (strcmp(key, "last_tree_update") == 0) {
                strncpy(state->last_tree_update, value, sizeof(state->last_tree_update) - 1);
            }
        }
    }
    
    fclose(file);
    return 0;
}

// JSON-Datei speichern (vereinfacht)
static int save_state(const char *state_file, const MaintainerState *state) {
    FILE *file = fopen(state_file, "w");
    if (!file) {
        return -1;
    }
    
    fprintf(file, "{\n");
    fprintf(file, "  \"last_check\": \"%s\",\n", state->last_check);
    fprintf(file, "  \"last_backup\": \"%s\",\n", state->last_backup);
    fprintf(file, "  \"last_tree_update\": \"%s\",\n", state->last_tree_update);
    fprintf(file, "  \"file_hashes\": {\n");
    
    for (int i = 0; i < state->file_count; i++) {
        fprintf(file, "    \"%s\": \"%s\"", state->file_hashes[i].path, state->file_hashes[i].hash);
        if (i < state->file_count - 1) {
            fprintf(file, ",");
        }
        fprintf(file, "\n");
    }
    
    fprintf(file, "  }\n");
    fprintf(file, "}\n");
    
    fclose(file);
    return 0;
}

// tree -a -L 6 ausführen
static char *run_tree_command(const char *workspace) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "tree -a -L 6 \"%s\"", workspace);
    
    FILE *pipe = popen(cmd, "r");
    if (!pipe) {
        log_error("Konnte tree-Befehl nicht ausführen");
        return NULL;
    }
    
    char *output = malloc(1024 * 1024);
    if (!output) {
        pclose(pipe);
        return NULL;
    }
    
    size_t total = 0;
    size_t capacity = 1024 * 1024;
    char buffer[1024];
    
    while (fgets(buffer, sizeof(buffer), pipe) != NULL) {
        size_t len = strlen(buffer);
        if (total + len + 1 > capacity) {
            capacity *= 2;
            output = realloc(output, capacity);
            if (!output) {
                pclose(pipe);
                return NULL;
            }
        }
        memcpy(output + total, buffer, len);
        total += len;
    }
    
    output[total] = '\0';
    pclose(pipe);
    
    return output;
}

// openclaw-tree.txt schreiben
static int update_tree_file(const char *tree_output) {
    if (!tree_output || strlen(tree_output) == 0) {
        return -1;
    }
    
    char tree_file[MAX_PATH_LEN];
    snprintf(tree_file, sizeof(tree_file), "%s/openclaw-tree.txt", IMPORTANT_DIR);
    
    FILE *file = fopen(tree_file, "w");
    if (!file) {
        log_error("Konnte openclaw-tree.txt nicht schreiben");
        return -1;
    }
    
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char timestamp[64];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    fprintf(file, "# OpenClaw Workspace Tree\n");
    fprintf(file, "# Generiert: %s\n", timestamp);
    fprintf(file, "# Befehl: tree -a -L 6 %s\n", WORKSPACE);
    fprintf(file, "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n");
    
    fputs(tree_output, file);
    fclose(file);
    
    log_info("openclaw-tree.txt aktualisiert");
    return 0;
}

// Dokumente scannen
static int scan_documentations(DocInfo *docs, int *count) {
    *count = 0;
    
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "find \"%s\" -name \"*.md\" -type f 2>/dev/null | grep -v \"db/backups\" | grep -v \"node_modules\"", WORKSPACE);
    
    FILE *pipe = popen(cmd, "r");
    if (!pipe) {
        return -1;
    }
    
    char path[MAX_PATH_LEN];
    while (fgets(path, sizeof(path), pipe) != NULL) {
        // Entferne Zeilenumbruch
        size_t len = strlen(path);
        if (len > 0 && path[len-1] == '\n') {
            path[len-1] = '\0';
        }
        
        // Prüfen, ob Datei existiert und kein Symlink ist
        struct stat st;
        if (lstat(path, &st) != 0 || S_ISLNK(st.st_mode)) {
            continue;
        }
        
        // relativen Pfad berechnen
        char rel_path[MAX_PATH_LEN];
        if (strncmp(path, WORKSPACE, strlen(WORKSPACE)) == 0) {
            if (path[strlen(WORKSPACE)] == '/') {
                strcpy(rel_path, path + strlen(WORKSPACE) + 1);
            } else {
                strcpy(rel_path, path + strlen(WORKSPACE));
            }
        } else {
            strcpy(rel_path, path);
        }
        
        // Hash berechnen
        char hash[MAX_HASH_LEN];
        if (compute_file_hash(path, hash) != 0) {
            continue;
        }
        
        // mtime holen
        if (stat(path, &st) != 0) {
            continue;
        }
        
        if (*count < MAX_FILES) {
            strncpy(docs[*count].path, rel_path, MAX_PATH_LEN - 1);
            strncpy(docs[*count].hash, hash, MAX_HASH_LEN - 1);
            docs[*count].mtime = st.st_mtime;
            (*count)++;
        }
    }
    
    pclose(pipe);
    return 0;
}

// Änderungen prüfen
static int check_for_changes(const MaintainerState *state, DocInfo *current_docs, int current_count, char **changes, int *change_count) {
    *change_count = 0;
    
    // Neue und geänderte Dateien
    for (int i = 0; i < current_count; i++) {
        int found = 0;
        for (int j = 0; j < state->file_count; j++) {
            if (strcmp(current_docs[i].path, state->file_hashes[j].path) == 0) {
                found = 1;
                if (strcmp(current_docs[i].hash, state->file_hashes[j].hash) != 0) {
                    if (*change_count < 100) {
                        changes[*change_count] = malloc(MAX_LINE_LEN);
                        snprintf(changes[*change_count], MAX_LINE_LEN, "CHANGED: %s", current_docs[i].path);
                        (*change_count)++;
                    }
                }
                break;
            }
        }
        if (!found) {
            if (*change_count < 100) {
                changes[*change_count] = malloc(MAX_LINE_LEN);
                snprintf(changes[*change_count], MAX_LINE_LEN, "NEW: %s", current_docs[i].path);
                (*change_count)++;
            }
        }
    }
    
    // Gelöschte Dateien
    for (int i = 0; i < state->file_count; i++) {
        int found = 0;
        for (int j = 0; j < current_count; j++) {
            if (strcmp(state->file_hashes[i].path, current_docs[j].path) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            if (*change_count < 100) {
                changes[*change_count] = malloc(MAX_LINE_LEN);
                snprintf(changes[*change_count], MAX_LINE_LEN, "DELETED: %s", state->file_hashes[i].path);
                (*change_count)++;
            }
        }
    }
    
    return 0;
}

// docs.db aktualisieren
static int update_docs_db(void) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "python3 \"%s/scripts/update_docs_db.py\"", WORKSPACE);
    
    int ret = system(cmd);
    if (ret == 0) {
        log_info("docs.db aktualisiert");
        return 0;
    } else {
        log_error("DB-Update fehlgeschlagen");
        return -1;
    }
}

// tree.db v2 aktualisieren
static int update_tree_db_v2(void) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "python3 \"%s/scripts/tree_indexer_v2.py\"", WORKSPACE);
    
    int ret = system(cmd);
    if (ret == 0) {
        log_info("tree.db v2 aktualisiert");
        return 0;
    } else {
        log_error("Tree-DB v2 fehlgeschlagen");
        return -1;
    }
}

// Backup erstellen
static int create_backup(void) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char timestamp[32];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d_%H-%M", tm_info);
    
    for (int i = 0; i < 2; i++) {
        const char *db_name = (i == 0) ? "docs.db" : "tree.db";
        char source[MAX_PATH_LEN], backup_path[MAX_PATH_LEN];
        snprintf(source, sizeof(source), "%s/%s", DB_DIR, db_name);
        snprintf(backup_path, sizeof(backup_path), "%s/%s_%s.bak", BACKUP_DIR, timestamp, db_name);
        
        struct stat st;
        if (stat(source, &st) == 0) {
            char copy_cmd[MAX_LINE_LEN];
            snprintf(copy_cmd, sizeof(copy_cmd), "cp \"%s\" \"%s\"", source, backup_path);
            system(copy_cmd);
            log_info("Backup erstellt: %s_%s.bak", timestamp, db_name);
        }
    }
    
    return 0;
}

// Alte Backups aufräumen
static int cleanup_old_backups(void) {
    time_t now = time(NULL);
    time_t cutoff = now - (3 * 24 * 60 * 60); // 3 Tage
    
    int deleted = 0;
    
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "find \"%s\" -name \"*_docs.db.bak\" -o -name \"*_tree.db.bak\" 2>/dev/null", BACKUP_DIR);
    
    FILE *pipe = popen(cmd, "r");
    if (!pipe) {
        return -1;
    }
    
    char path[MAX_PATH_LEN];
    while (fgets(path, sizeof(path), pipe) != NULL) {
        // Entferne Zeilenumbruch
        size_t len = strlen(path);
        if (len > 0 && path[len-1] == '\n') {
            path[len-1] = '\0';
        }
        
        // Versuche Datum aus Dateinamen zu extrahieren
        char *basename = strrchr(path, '/');
        if (!basename) basename = path;
        else basename++;
        
        // Format: YYYY-MM-DD_HH-MM_docs.db.bak oder tree.db.bak
        int year, month, day, hour, min;
        if (sscanf(basename, "%d-%d-%d_%d-%d", &year, &month, &day, &hour, &min) == 5) {
            struct tm tm = {0};
            tm.tm_year = year - 1900;
            tm.tm_mon = month - 1;
            tm.tm_mday = day;
            tm.tm_hour = hour;
            tm.tm_min = min;
            tm.tm_isdst = -1;
            
            time_t backup_time = mktime(&tm);
            
            if (backup_time < cutoff) {
                if (unlink(path) == 0) {
                    deleted++;
                    log_info("Altes Backup gelöscht: %s", basename);
                }
            }
        }
    }
    
    pclose(pipe);
    
    if (deleted == 0) {
        log_info("Keine alten Backups zum Löschen");
    } else {
        log_info("%d alte Backups gelöscht (< 3 Tage)", deleted);
    }
    
    return 0;
}

// Hauptzyklus
static int run_cycle(void) {
    log_info("============================================================");
    log_info("DB MAINTAINER CYCLE START");
    log_info("============================================================");
    
    MaintainerState state;
    char state_file[MAX_PATH_LEN];
    snprintf(state_file, sizeof(state_file), "%s/maintainer_state.json", DB_DIR);
    
    load_state(state_file, &state);
    
    // 1. Tree-Befehl ausführen
    log_info("Führe tree -a -L 6 aus...");
    char *tree_output = run_tree_command(WORKSPACE);
    if (tree_output) {
        if (update_tree_file(tree_output) == 0) {
            time_t now = time(NULL);
            struct tm *tm_info = localtime(&now);
            char iso_time[64];
            strftime(iso_time, sizeof(iso_time), "%Y-%m-%dT%H:%M:%S", tm_info);
            strncpy(state.last_tree_update, iso_time, sizeof(state.last_tree_update) - 1);
        }
        free(tree_output);
    }
    
    // 2. tree.db v2 aktualisieren
    log_info("Aktualisiere tree.db v2...");
    update_tree_db_v2();
    
    // 3. Änderungen prüfen
    log_info("Prüfe auf Dokumentations-Änderungen...");
    DocInfo current_docs[MAX_FILES];
    int current_count = 0;
    scan_documentations(current_docs, &current_count);
    
    char *changes[100];
    int change_count = 0;
    check_for_changes(&state, current_docs, current_count, changes, &change_count);
    
    if (change_count > 0) {
        log_info("%d Änderungen gefunden:", change_count);
        for (int i = 0; i < change_count && i < 10; i++) {
            log_info("  - %s", changes[i]);
        }
        if (change_count > 10) {
            log_info("  ... und %d weitere", change_count - 10);
        }
        
        // 4. docs.db aktualisieren
        log_info("Aktualisiere docs.db...");
        if (update_docs_db() == 0) {
            time_t now = time(NULL);
            struct tm *tm_info = localtime(&now);
            char iso_time[64];
            strftime(iso_time, sizeof(iso_time), "%Y-%m-%dT%H:%M:%S", tm_info);
            strncpy(state.last_check, iso_time, sizeof(state.last_check) - 1);
            
            // Aktuelle Hashes speichern
            state.file_count = current_count;
            for (int i = 0; i < current_count; i++) {
                strncpy(state.file_hashes[i].path, current_docs[i].path, MAX_PATH_LEN - 1);
                strncpy(state.file_hashes[i].hash, current_docs[i].hash, MAX_HASH_LEN - 1);
                state.file_hashes[i].mtime = current_docs[i].mtime;
            }
        }
    } else {
        log_info("Keine Dokumentations-Änderungen gefunden");
    }
    
    // 5. Backup prüfen (stündlich)
    int do_backup = 1;
    if (strlen(state.last_backup) > 0) {
        struct tm tm;
        memset(&tm, 0, sizeof(tm));
        strptime(state.last_backup, "%Y-%m-%dT%H:%M:%S", &tm);
        time_t last_backup = mktime(&tm);
        time_t now = time(NULL);
        if (now - last_backup < 3600) {
            do_backup = 0;
        }
    }
    
    if (do_backup) {
        log_info("Erstelle stündliches Backup...");
        create_backup();
        
        time_t now = time(NULL);
        struct tm *tm_info = localtime(&now);
        char iso_time[64];
        strftime(iso_time, sizeof(iso_time), "%Y-%m-%dT%H:%M:%S", tm_info);
        strncpy(state.last_backup, iso_time, sizeof(state.last_backup) - 1);
        
        // 6. Alte Backups aufräumen
        log_info("Räume alte Backups auf (3 Tage Retention)...");
        cleanup_old_backups();
    } else {
        log_info("Backup nicht nötig (letztes < 1h)");
    }
    
    // Status speichern
    save_state(state_file, &state);
    
    log_info("============================================================");
    log_info("DB MAINTAINER CYCLE END");
    log_info("============================================================");
    
    // Speicher freigeben
    for (int i = 0; i < change_count; i++) {
        free(changes[i]);
    }
    
    return 0;
}

int main(void) {
    // Verzeichnisse sicherstellen
    ensure_directory(DB_DIR);
    ensure_directory(BACKUP_DIR);
    ensure_directory(LOG_DIR);
    ensure_directory(IMPORTANT_DIR);
    
    // Logger initialisieren
    init_logger();
    
    // Hauptzyklus ausführen
    if (run_cycle() != 0) {
        log_error("CRITICAL ERROR: Hauptzyklus fehlgeschlagen");
        return 1;
    }
    
    // Logger schließen
    if (log_file_handle) {
        fclose(log_file_handle);
    }
    
    return 0;
}
