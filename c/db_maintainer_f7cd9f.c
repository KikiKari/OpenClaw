// abstraction-provenance: {"artifact_sha256": "f7344c0bebfd25295187ad0ea5df7ee4e2646a62c3c08b9b3dbec86f5c9e6534", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "c"}
// db_maintainer.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:db_maintainer.py
// auch in: OpenClaw@gateway2:db_maintainer_custom.py
// auch in: OpenClaw@gateway2:db-maintainer.py
// auch in: OpenClaw@gateway2:tmp/db_maintainer.py
// auch in: 2 weiteren Fundstellen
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
#include <md5.h>
#include <libgen.h>
#include <limits.h>

#define MAX_PATH_LEN 4096
#define MAX_LINE_LEN 1024
#define MAX_FILES 10000
#define MAX_BACKUPS 1000
#define RETENTION_DAYS 3
#define WORKSPACE "/workspace"
#define DB_DIR WORKSPACE "/db"
#define BACKUP_DIR DB_DIR "/backups"
#define LOG_DIR WORKSPACE "/logs/db-maintainer"
#define IMPORTANT_DIR WORKSPACE "/important"
#define STATE_FILE DB_DIR "/maintainer_state.json"
#define TREE_FILE IMPORTANT_DIR "/openclaw-tree.txt"
#define DOCS_DB DB_DIR "/docs.db"
#define TREE_DB DB_DIR "/tree.db"

typedef struct {
    char path[MAX_PATH_LEN];
    char hash[33];
    time_t mtime;
} DocInfo;

typedef struct {
    char name[MAX_PATH_LEN];
    time_t time;
} BackupInfo;

typedef struct {
    char last_check[32];
    char last_backup[32];
    char last_tree_update[32];
    DocInfo file_hashes[MAX_FILES];
    int file_count;
} MaintainerState;

static MaintainerState state = {0};

// Hilfsfunktionen für Zeitformatierung
static void get_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d %H:%M:%S", tm_info);
}

static void get_date_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d", tm_info);
}

static void get_backup_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d_%H-%M", tm_info);
}

// Logger-Funktionen
static void log_message(const char *level, const char *message) {
    char timestamp[32];
    char log_line[MAX_LINE_LEN];
    char log_file[MAX_PATH_LEN];
    
    get_timestamp(timestamp, sizeof(timestamp));
    snprintf(log_line, sizeof(log_line), "[%s] [%s] %s", timestamp, level, message);
    printf("%s\n", log_line);
    
    // Log-Datei pro Tag
    char today[16];
    get_date_timestamp(today, sizeof(today));
    snprintf(log_file, sizeof(log_file), "%s/%s.log", LOG_DIR, today);
    
    FILE *f = fopen(log_file, "a");
    if (f) {
        fprintf(f, "%s\n", log_line);
        fclose(f);
    }
}

static void log_info(const char *msg) { log_message("INFO", msg); }
static void log_warn(const char *msg) { log_message("WARN", msg); }
static void log_error(const char *msg) { log_message("ERROR", msg); }

// MD5-Hash berechnen
static void compute_md5(const char *filepath, char *hash_out) {
    FILE *file = fopen(filepath, "rb");
    if (!file) {
        hash_out[0] = '\0';
        return;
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
}

// Verzeichnisse erstellen
static void ensure_directory(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) {
        if (mkdir(path, 0755) != 0) {
            log_error("Konnte Verzeichnis nicht erstellen");
        }
    }
}

// JSON-Datei laden
static void load_state(void) {
    FILE *f = fopen(STATE_FILE, "r");
    if (!f) {
        state.file_count = 0;
        state.last_check[0] = '\0';
        state.last_backup[0] = '\0';
        state.last_tree_update[0] = '\0';
        return;
    }
    
    char line[MAX_LINE_LEN];
    char key[64], value[MAX_LINE_LEN];
    int in_file_hashes = 0;
    int file_idx = 0;
    
    while (fgets(line, sizeof(line), f)) {
        // Einfache JSON-Parsing-Logik
        if (strstr(line, "\"last_check\"")) {
            sscanf(line, "\"last_check\" : \"%31[^\"]", state.last_check);
        } else if (strstr(line, "\"last_backup\"")) {
            sscanf(line, "\"last_backup\" : \"%31[^\"]", state.last_backup);
        } else if (strstr(line, "\"last_tree_update\"")) {
            sscanf(line, "\"last_tree_update\" : \"%31[^\"]", state.last_tree_update);
        } else if (strstr(line, "\"file_hashes\"")) {
            in_file_hashes = 1;
        } else if (in_file_hashes && strstr(line, "\"")) {
            // Dateipfad extrahieren
            char *p = strchr(line, '"');
            if (p) {
                p++;
                char *q = strchr(p, '"');
                if (q) {
                    *q = '\0';
                    strncpy(state.file_hashes[file_idx].path, p, MAX_PATH_LEN-1);
                    // Hash extrahieren
                    char *hash_start = strchr(q+1, '"');
                    if (hash_start) {
                        hash_start++;
                        char *hash_end = strchr(hash_start, '"');
                        if (hash_end) {
                            *hash_end = '\0';
                            strncpy(state.file_hashes[file_idx].hash, hash_start, 32);
                            state.file_hashes[file_idx].hash[32] = '\0';
                            file_idx++;
                        }
                    }
                }
            }
        }
    }
    
    state.file_count = file_idx;
    fclose(f);
}

// JSON-Datei speichern
static void save_state(void) {
    FILE *f = fopen(STATE_FILE, "w");
    if (!f) {
        log_error("Konnte State-Datei nicht speichern");
        return;
    }
    
    fprintf(f, "{\n");
    fprintf(f, "  \"last_check\": \"%s\",\n", state.last_check);
    fprintf(f, "  \"last_backup\": \"%s\",\n", state.last_backup);
    fprintf(f, "  \"last_tree_update\": \"%s\",\n", state.last_tree_update);
    fprintf(f, "  \"file_hashes\": {\n");
    
    for (int i = 0; i < state.file_count; i++) {
        fprintf(f, "    \"%s\": \"%s\"", state.file_hashes[i].path, state.file_hashes[i].hash);
        if (i < state.file_count - 1) fprintf(f, ",");
        fprintf(f, "\n");
    }
    
    fprintf(f, "  }\n");
    fprintf(f, "}\n");
    fclose(f);
}

// tree-Befehl ausführen
static char *run_tree_command(void) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "tree -a -L 6 %s", WORKSPACE);
    
    FILE *pipe = popen(cmd, "r");
    if (!pipe) {
        log_error("Konnte tree-Befehl nicht ausführen");
        return NULL;
    }
    
    char *output = malloc(1024 * 1024); // 1MB Puffer
    if (!output) {
        pclose(pipe);
        return NULL;
    }
    
    size_t total = 0;
    size_t capacity = 1024 * 1024;
    char buffer[4096];
    
    while (fgets(buffer, sizeof(buffer), pipe) != NULL) {
        size_t len = strlen(buffer);
        if (total + len >= capacity) {
            capacity *= 2;
            char *new_output = realloc(output, capacity);
            if (!new_output) {
                free(output);
                pclose(pipe);
                return NULL;
            }
            output = new_output;
        }
        memcpy(output + total, buffer, len);
        total += len;
    }
    
    pclose(pipe);
    output[total] = '\0';
    
    if (total > 0) {
        log_info("tree -a -L 6 erfolgreich ausgeführt");
        return output;
    } else {
        free(output);
        return NULL;
    }
}

// openclaw-tree.txt aktualisieren
static int update_tree_file(const char *tree_output) {
    if (!tree_output || strlen(tree_output) == 0) {
        return 0;
    }
    
    FILE *f = fopen(TREE_FILE, "w");
    if (!f) {
        log_error("Konnte openclaw-tree.txt nicht schreiben");
        return 0;
    }
    
    char timestamp[32];
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    fprintf(f, "# OpenClaw Workspace Tree\n");
    fprintf(f, "# Generiert: %s\n", timestamp);
    fprintf(f, "# Befehl: tree -a -L 6 %s\n", WORKSPACE);
    fprintf(f, "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n");
    fprintf(f, "%s", tree_output);
    
    fclose(f);
    log_info("openclaw-tree.txt aktualisiert");
    return 1;
}

// Dokumentationen scannen
static int scan_documentations(DocInfo *docs, int max_docs) {
    int count = 0;
    DIR *dir;
    struct dirent *entry;
    char path[MAX_PATH_LEN];
    
    // Rekursives Scannen vereinfacht (nur Ebene 1 + 2)
    // In einer echten Implementierung würde man hier eine Stack-basierte Rekursion nutzen
    
    // Erstelle Liste von zu durchsuchenden Verzeichnissen
    char *dirs[] = {WORKSPACE, NULL};
    
    for (int d = 0; dirs[d] != NULL && count < max_docs; d++) {
        dir = opendir(dirs[d]);
        if (!dir) continue;
        
        while ((entry = readdir(dir)) != NULL && count < max_docs) {
            if (entry->d_name[0] == '.') continue;
            
            snprintf(path, sizeof(path), "%s/%s", dirs[d], entry->d_name);
            
            struct stat st;
            if (stat(path, &st) != 0) continue;
            
            if (S_ISDIR(st.st_mode)) {
                // Rekursiv Unterverzeichnisse scannen (nur 2 Ebenen)
                DIR *subdir = opendir(path);
                if (subdir) {
                    struct dirent *subentry;
                    while ((subentry = readdir(subdir)) != NULL && count < max_docs) {
                        if (subentry->d_name[0] == '.') continue;
                        
                        char subpath[MAX_PATH_LEN];
                        snprintf(subpath, sizeof(subpath), "%s/%s", path, subentry->d_name);
                        
                        struct stat substat;
                        if (stat(subpath, &substat) != 0) continue;
                        
                        if (S_ISREG(substat.st_mode)) {
                            char *ext = strrchr(subentry->d_name, '.');
                            if (ext && strcmp(ext, ".md") == 0) {
                                // Prüfe, ob in ausgeschlossenen Verzeichnissen
                                if (strstr(subpath, "/db/backups") || strstr(subpath, "/node_modules")) {
                                    continue;
                                }
                                
                                strncpy(docs[count].path, subpath + strlen(WORKSPACE) + 1, MAX_PATH_LEN-1);
                                compute_md5(subpath, docs[count].hash);
                                docs[count].mtime = substat.st_mtime;
                                count++;
                            }
                        }
                    }
                    closedir(subdir);
                }
            } else if (S_ISREG(st.st_mode)) {
                char *ext = strrchr(entry->d_name, '.');
                if (ext && strcmp(ext, ".md") == 0) {
                    // Prüfe, ob in ausgeschlossenen Verzeichnissen
                    if (strstr(path, "/db/backups") || strstr(path, "/node_modules")) {
                        continue;
                    }
                    
                    strncpy(docs[count].path, path + strlen(WORKSPACE) + 1, MAX_PATH_LEN-1);
                    compute_md5(path, docs[count].hash);
                    docs[count].mtime = st.st_mtime;
                    count++;
                }
            }
        }
        closedir(dir);
    }
    
    return count;
}

// Änderungen prüfen
static int check_for_changes(DocInfo *current_docs, int current_count, char changes[][MAX_LINE_LEN], int max_changes) {
    int change_count = 0;
    
    // Prüfe auf neue/geänderte Dateien
    for (int i = 0; i < current_count && change_count < max_changes; i++) {
        int found = 0;
        for (int j = 0; j < state.file_count; j++) {
            if (strcmp(current_docs[i].path, state.file_hashes[j].path) == 0) {
                found = 1;
                if (strcmp(current_docs[i].hash, state.file_hashes[j].hash) != 0) {
                    snprintf(changes[change_count], MAX_LINE_LEN, "CHANGED: %s", current_docs[i].path);
                    change_count++;
                }
                break;
            }
        }
        if (!found) {
            snprintf(changes[change_count], MAX_LINE_LEN, "NEW: %s", current_docs[i].path);
            change_count++;
        }
    }
    
    // Prüfe auf gelöschte Dateien
    for (int i = 0; i < state.file_count && change_count < max_changes; i++) {
        int found = 0;
        for (int j = 0; j < current_count; j++) {
            if (strcmp(state.file_hashes[i].path, current_docs[j].path) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            snprintf(changes[change_count], MAX_LINE_LEN, "DELETED: %s", state.file_hashes[i].path);
            change_count++;
        }
    }
    
    return change_count;
}

// DB-Update ausführen
static int run_db_update(const char *script_path) {
    pid_t pid = fork();
    if (pid == 0) {
        // Kindprozess
        char *args[] = {"/usr/bin/python3", (char*)script_path, NULL};
        execvp(args[0], args);
        exit(1);
    } else if (pid > 0) {
        int status;
        waitpid(pid, &status, 0);
        if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
            return 1;
        }
    }
    return 0;
}

// Backup erstellen
static void create_backup(void) {
    char timestamp[32];
    get_backup_timestamp(timestamp, sizeof(timestamp));
    
    for (int i = 0; i < 2; i++) {
        const char *db_name = (i == 0) ? "docs.db" : "tree.db";
        char source[MAX_PATH_LEN];
        char backup_name[MAX_PATH_LEN];
        char backup_path[MAX_PATH_LEN];
        
        snprintf(source, sizeof(source), "%s/%s", DB_DIR, db_name);
        
        if (access(source, F_OK) != 0) continue;
        
        snprintf(backup_name, sizeof(backup_name), "%s_%s.bak", timestamp, db_name);
        snprintf(backup_path, sizeof(backup_path), "%s/%s", BACKUP_DIR, backup_name);
        
        // Kopieren
        FILE *src = fopen(source, "rb");
        FILE *dst = fopen(backup_path, "wb");
        if (src && dst) {
            char buffer[8192];
            size_t bytes;
            while ((bytes = fread(buffer, 1, sizeof(buffer), src)) > 0) {
                fwrite(buffer, 1, bytes, dst);
            }
            fclose(src);
            fclose(dst);
            log_info("Backup erstellt: %s", backup_name);
        } else {
            if (src) fclose(src);
            if (dst) fclose(dst);
        }
    }
}

// Alte Backups aufräumen
static void cleanup_old_backups(void) {
    time_t cutoff = time(NULL) - (RETENTION_DAYS * 24 * 60 * 60);
    int deleted = 0;
    
    DIR *dir = opendir(BACKUP_DIR);
    if (!dir) return;
    
    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strstr(entry->d_name, ".bak") == NULL) continue;
        
        char path[MAX_PATH_LEN];
        snprintf(path, sizeof(path), "%s/%s", BACKUP_DIR, entry->d_name);
        
        struct stat st;
        if (stat(path, &st) != 0) continue;
        
        // Datum aus Filename extrahieren
        char date_str[16], time_str[16];
        if (sscanf(entry->d_name, "%15[^_]%*[_]%15[^_].bak", date_str, time_str) == 2) {
            char datetime_str[32];
            snprintf(datetime_str, sizeof(datetime_str), "%s_%s", date_str, time_str);
            
            struct tm tm;
            memset(&tm, 0, sizeof(tm));
            strptime(datetime_str, "%Y-%m-%d_%H-%M", &tm);
            time_t backup_time = mktime(&tm);
            
            if (backup_time < cutoff) {
                if (unlink(path) == 0) {
                    deleted++;
                    log_info("Altes Backup gelöscht: %s", entry->d_name);
                }
            }
        }
    }
    closedir(dir);
    
    if (deleted == 0) {
        log_info("Keine alten Backups zum Löschen");
    } else {
        log_info("%d alte Backups gelöscht (< 3 Tage)", deleted);
    }
}

// Hauptzyklus
static void run_cycle(void) {
    log_info("============================================================");
    log_info("DB MAINTAINER CYCLE START");
    log_info("============================================================");
    
    // 1. Tree-Befehl ausführen
    log_info("Führe tree -a -L 6 aus...");
    char *tree_output = run_tree_command();
    if (tree_output) {
        update_tree_file(tree_output);
        time_t now = time(NULL);
        struct tm *tm_info = localtime(&now);
        strftime(state.last_tree_update, sizeof(state.last_tree_update), "%Y-%m-%dT%H:%M:%S", tm_info);
        free(tree_output);
    }
    
    // 2. tree.db aktualisieren
    log_info("Aktualisiere tree.db v2...");
    char tree_script[MAX_PATH_LEN];
    snprintf(tree_script, sizeof(tree_script), "%s/scripts/tree_indexer_v2.py", WORKSPACE);
    if (run_db_update(tree_script)) {
        log_info("tree.db v2 aktualisiert");
    } else {
        log_error("Tree-DB v2 fehlgeschlagen");
    }
    
    // 3. Änderungen prüfen
    log_info("Prüfe auf Dokumentations-Änderungen...");
    DocInfo current_docs[MAX_FILES];
    int current_count = scan_documentations(current_docs, MAX_FILES);
    
    char changes[MAX_FILES][MAX_LINE_LEN];
    int change_count = check_for_changes(current_docs, current_count, changes, MAX_FILES);
    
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
        char docs_script[MAX_PATH_LEN];
        snprintf(docs_script, sizeof(docs_script), "%s/scripts/update_docs_db.py", WORKSPACE);
        if (run_db_update(docs_script)) {
            time_t now = time(NULL);
            struct tm *tm_info = localtime(&now);
            strftime(state.last_check, sizeof(state.last_check), "%Y-%m-%dT%H:%M:%S", tm_info);
            
            // State aktualisieren
            state.file_count = current_count;
            for (int i = 0; i < current_count; i++) {
                strncpy(state.file_hashes[i].path, current_docs[i].path, MAX_PATH_LEN-1);
                strncpy(state.file_hashes[i].hash, current_docs[i].hash, 32);
                state.file_hashes[i].hash[32] = '\0';
            }
        } else {
            log_error("DB-Update fehlgeschlagen");
        }
    } else {
        log_info("Keine Dokumentations-Änderungen gefunden");
    }
    
    // 5. Backup prüfen
    log_info("Prüfe Backup-Zeitpunkt...");
    time_t now = time(NULL);
    int do_backup = 1;
    
    if (strlen(state.last_backup) > 0) {
        struct tm tm;
        memset(&tm, 0, sizeof(tm));
        strptime(state.last_backup, "%Y-%m-%dT%H:%M:%S", &tm);
        time_t last_backup = mktime(&tm);
        if (now - last_backup < 3600) {
            do_backup = 0;
        }
    }
    
    if (do_backup) {
        log_info("Erstelle stündliches Backup...");
        create_backup();
        strftime(state.last_backup, sizeof(state.last_backup), "%Y-%m-%dT%H:%M:%S", localtime(&now));
        
        // 6. Alte Backups aufräumen
        log_info("Räume alte Backups auf (3 Tage Retention)...");
        cleanup_old_backups();
    } else {
        log_info("Backup nicht nötig (letztes < 1h)");
    }
    
    save_state();
    
    log_info("============================================================");
    log_info("DB MAINTAINER CYCLE END");
    log_info("============================================================");
}

int main(void) {
    // Verzeichnisse erstellen
    ensure_directory(DB_DIR);
    ensure_directory(BACKUP_DIR);
    ensure_directory(LOG_DIR);
    ensure_directory(IMPORTANT_DIR);
    
    // State laden
    load_state();
    
    // Hauptzyklus ausführen
    run_cycle();
    
    return 0;
}
