// abstraction-provenance: {"artifact_sha256": "c750260880d2219e8c9ffbbad0428cd28493bf49ba7c17797a29a2d5d7796bc1", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "c"}
// db_maintainer_fixed.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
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

// Globale Variablen
static char workspace[MAX_PATH_LEN] = "/workspace";
static char db_dir[MAX_PATH_LEN];
static char backup_dir[MAX_PATH_LEN];
static char log_dir[MAX_PATH_LEN];
static char important_dir[MAX_PATH_LEN];

// Hilfsfunktionen für Zeit
static void get_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d %H:%M:%S", tm_info);
}

static void get_iso_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%dT%H:%M:%S", tm_info);
}

static void get_date_str(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d", tm_info);
}

static void get_backup_date_str(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d_%H-%M", tm_info);
}

// Logger
typedef struct {
    char log_file[MAX_PATH_LEN];
} Logger;

static void logger_init(Logger *logger) {
    char today[32];
    get_date_str(today, sizeof(today));
    snprintf(logger->log_file, sizeof(logger->log_file), "%s/%s.log", log_dir, today);
}

static void logger_log(Logger *logger, const char *level, const char *message) {
    char timestamp[32];
    char line[MAX_LINE_LEN];
    get_timestamp(timestamp, sizeof(timestamp));
    snprintf(line, sizeof(line), "[%s] [%s] %s", timestamp, level, message);
    printf("%s\n", line);
    
    FILE *f = fopen(logger->log_file, "a");
    if (f) {
        fprintf(f, "%s\n", line);
        fclose(f);
    }
}

static void logger_info(Logger *logger, const char *msg) { logger_log(logger, "INFO", msg); }
static void logger_warn(Logger *logger, const char *msg) { logger_log(logger, "WARN", msg); }
static void logger_error(Logger *logger, const char *msg) { logger_log(logger, "ERROR", msg); }

// MD5 Hash Berechnung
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
    fclose(file);
    
    unsigned char digest[16];
    MD5_Final(digest, &ctx);
    
    for (int i = 0; i < 16; i++) {
        sprintf(hash_out + i*2, "%02x", digest[i]);
    }
    hash_out[32] = '\0';
}

// Verzeichnisse erstellen
static void ensure_directory(const char *path) {
    if (mkdir(path, 0755) != 0 && errno != EEXIST) {
        fprintf(stderr, "Fehler beim Erstellen von Verzeichnis %s: %s\n", path, strerror(errno));
    }
}

// JSON-Parser (sehr einfach für unseren Fall)
static int load_state(MaintainerState *state) {
    char state_file[MAX_PATH_LEN];
    snprintf(state_file, sizeof(state_file), "%s/maintainer_state.json", db_dir);
    
    FILE *f = fopen(state_file, "r");
    if (!f) {
        memset(state, 0, sizeof(MaintainerState));
        return 0;
    }
    
    char line[MAX_LINE_LEN];
    while (fgets(line, sizeof(line), f)) {
        char *key_start = strchr(line, '"');
        if (!key_start) continue;
        key_start++;
        char *key_end = strchr(key_start, '"');
        if (!key_end) continue;
        *key_end = '\0';
        char *key = key_start;
        
        char *value_start = strchr(key_end + 1, ':');
        if (!value_start) continue;
        value_start++;
        while (*value_start == ' ' || *value_start == '\t') value_start++;
        
        if (strcmp(key, "last_check") == 0) {
            char *val_end = strchr(value_start, '"');
            if (val_end) {
                *val_end = '\0';
                strncpy(state->last_check, value_start, sizeof(state->last_check)-1);
            }
        } else if (strcmp(key, "last_backup") == 0) {
            char *val_end = strchr(value_start, '"');
            if (val_end) {
                *val_end = '\0';
                strncpy(state->last_backup, value_start, sizeof(state->last_backup)-1);
            }
        } else if (strcmp(key, "last_tree_update") == 0) {
            char *val_end = strchr(value_start, '"');
            if (val_end) {
                *val_end = '\0';
                strncpy(state->last_tree_update, value_start, sizeof(state->last_tree_update)-1);
            }
        } else if (strcmp(key, "file_hashes") == 0) {
            // Wir parsen file_hashes manuell, da JSON-Array
            // Einfache Implementierung: Wir ignorieren das hier und füllen es bei Bedarf neu auf
        }
    }
    fclose(f);
    return 1;
}

static void save_state(MaintainerState *state) {
    char state_file[MAX_PATH_LEN];
    snprintf(state_file, sizeof(state_file), "%s/maintainer_state.json", db_dir);
    
    FILE *f = fopen(state_file, "w");
    if (!f) {
        fprintf(stderr, "Fehler beim Schreiben der State-Datei: %s\n", strerror(errno));
        return;
    }
    
    fprintf(f, "{\n");
    fprintf(f, "  \"last_check\": \"%s\",\n", state->last_check);
    fprintf(f, "  \"last_backup\": \"%s\",\n", state->last_backup);
    fprintf(f, "  \"last_tree_update\": \"%s\",\n", state->last_tree_update);
    fprintf(f, "  \"file_hashes\": {\n");
    
    for (int i = 0; i < state->file_count; i++) {
        fprintf(f, "    \"%s\": \"%s\"", state->file_hashes[i].path, state->file_hashes[i].hash);
        if (i < state->file_count - 1) fprintf(f, ",");
        fprintf(f, "\n");
    }
    
    fprintf(f, "  }\n");
    fprintf(f, "}\n");
    fclose(f);
}

// Globale Variablen für globbing
static DocInfo docs[MAX_FILES];
static int doc_count = 0;

static void add_doc(const char *rel_path, const char *full_path) {
    if (doc_count >= MAX_FILES) return;
    
    strncpy(docs[doc_count].path, rel_path, MAX_PATH_LEN-1);
    docs[doc_count].path[MAX_PATH_LEN-1] = '\0';
    
    compute_md5(full_path, docs[doc_count].hash);
    
    struct stat st;
    if (stat(full_path, &st) == 0) {
        docs[doc_count].mtime = st.st_mtime;
    } else {
        docs[doc_count].mtime = 0;
    }
    
    doc_count++;
}

static void scan_documentations() {
    doc_count = 0;
    
    // Hilfsfunktion zum rekursiven Scannen
    void scan_dir(const char *dir_path, const char *rel_prefix) {
        DIR *dir = opendir(dir_path);
        if (!dir) return;
        
        struct dirent *entry;
        while ((entry = readdir(dir)) != NULL) {
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
            
            char full_path[MAX_PATH_LEN];
            char rel_path[MAX_PATH_LEN];
            
            if (rel_prefix[0] == '\0') {
                snprintf(full_path, sizeof(full_path), "%s/%s", dir_path, entry->d_name);
                snprintf(rel_path, sizeof(rel_path), "%s", entry->d_name);
            } else {
                snprintf(full_path, sizeof(full_path), "%s/%s", dir_path, entry->d_name);
                snprintf(rel_path, sizeof(rel_path), "%s/%s", rel_prefix, entry->d_name);
            }
            
            struct stat st;
            if (stat(full_path, &st) != 0) continue;
            
            if (S_ISDIR(st.st_mode)) {
                // Verzeichnis rekursiv scannen
                scan_dir(full_path, rel_path);
            } else if (S_ISREG(st.st_mode)) {
                // Prüfen auf .md Datei
                size_t len = strlen(entry->d_name);
                if (len > 3 && strcmp(entry->d_name + len - 3, ".md") == 0) {
                    // Ausschließen von db/backups und node_modules
                    if (strstr(rel_path, "db/backups") == NULL && strstr(rel_path, "node_modules") == NULL) {
                        add_doc(rel_path, full_path);
                    }
                }
            }
        }
        closedir(dir);
    }
    
    scan_dir(workspace, "");
}

static int check_for_changes(MaintainerState *state, DocInfo *current_hashes, int *hash_count) {
    scan_documentations();
    
    *hash_count = doc_count;
    memcpy(current_hashes, docs, doc_count * sizeof(DocInfo));
    
    int change_count = 0;
    char changes[100][MAX_LINE_LEN];
    
    // Neue und geänderte Dateien
    for (int i = 0; i < doc_count; i++) {
        int found = 0;
        for (int j = 0; j < state->file_count; j++) {
            if (strcmp(docs[i].path, state->file_hashes[j].path) == 0) {
                found = 1;
                if (strcmp(docs[i].hash, state->file_hashes[j].hash) != 0) {
                    snprintf(changes[change_count++], MAX_LINE_LEN, "CHANGED: %s", docs[i].path);
                }
                break;
            }
        }
        if (!found) {
            snprintf(changes[change_count++], MAX_LINE_LEN, "NEW: %s", docs[i].path);
        }
    }
    
    // Gelöschte Dateien
    for (int i = 0; i < state->file_count; i++) {
        int found = 0;
        for (int j = 0; j < doc_count; j++) {
            if (strcmp(state->file_hashes[i].path, docs[j].path) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            snprintf(changes[change_count++], MAX_LINE_LEN, "DELETED: %s", state->file_hashes[i].path);
        }
    }
    
    // Ausgabe der Änderungen
    if (change_count > 0) {
        for (int i = 0; i < change_count && i < 10; i++) {
            printf("  - %s\n", changes[i]);
        }
        if (change_count > 10) {
            printf("  ... und %d weitere\n", change_count - 10);
        }
    }
    
    return change_count;
}

// Subprozesse
static int run_subprocess(const char *cmd, int timeout_seconds) {
    pid_t pid = fork();
    if (pid == 0) {
        // Kindprozess
        execl("/bin/sh", "sh", "-c", cmd, NULL);
        exit(1);
    } else if (pid > 0) {
        int status;
        time_t start = time(NULL);
        while (1) {
            if (waitpid(pid, &status, WNOHANG) != 0) break;
            if (time(NULL) - start > timeout_seconds) {
                kill(pid, SIGKILL);
                return -1;
            }
            usleep(100000);
        }
        return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
    }
    return -1;
}

// Hauptfunktionen
static void run_tree_command(Logger *logger, char *output, size_t output_size) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "tree -a -L 6 %s", workspace);
    
    FILE *fp = popen(cmd, "r");
    if (!fp) {
        logger_error(logger, "tree command failed to start");
        output[0] = '\0';
        return;
    }
    
    size_t total = 0;
    char line[MAX_LINE_LEN];
    while (fgets(line, sizeof(line), fp) != NULL && total + strlen(line) < output_size - 1) {
        strcat(output, line);
        total += strlen(line);
    }
    pclose(fp);
    
    if (total > 0) {
        logger_info(logger, "tree -a -L 6 successfully executed");
    } else {
        logger_error(logger, "tree command failed or returned empty output");
        output[0] = '\0';
    }
}

static int update_tree_file(Logger *logger, const char *tree_output) {
    if (!tree_output || strlen(tree_output) == 0) return 0;
    
    char tree_file[MAX_PATH_LEN];
    snprintf(tree_file, sizeof(tree_file), "%s/openclaw-tree.txt", important_dir);
    
    char header[MAX_LINE_LEN];
    char iso_ts[64];
    get_iso_timestamp(iso_ts, sizeof(iso_ts));
    snprintf(header, sizeof(header), 
        "# OpenClaw Workspace Tree\n"
        "# Generiert: %s\n"
        "# Befehl: tree -a -L 6 %s\n"
        "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n",
        iso_ts, workspace);
    
    FILE *f = fopen(tree_file, "w");
    if (!f) {
        logger_error(logger, "Failed to write openclaw-tree.txt");
        return 0;
    }
    
    fprintf(f, "%s", header);
    fprintf(f, "%s", tree_output);
    fclose(f);
    
    logger_info(logger, "openclaw-tree.txt updated");
    return 1;
}

static int update_databases(Logger *logger) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "python3 %s/scripts/update_docs_db.py", workspace);
    
    int ret = run_subprocess(cmd, 60);
    if (ret == 0) {
        logger_info(logger, "docs.db updated");
        return 1;
    } else {
        logger_error(logger, "DB update failed");
        return 0;
    }
}

static int update_tree_db_v2(Logger *logger) {
    char cmd[MAX_LINE_LEN];
    snprintf(cmd, sizeof(cmd), "python3 %s/scripts/tree_indexer_v2.py", workspace);
    
    int ret = run_subprocess(cmd, 120);
    if (ret == 0) {
        logger_info(logger, "tree.db v2 updated");
        return 1;
    } else {
        logger_error(logger, "Tree-DB v2 update failed");
        return 0;
    }
}

static void create_backup(Logger *logger) {
    char date_str[32];
    get_backup_date_str(date_str, sizeof(date_str));
    
    for (int i = 0; i < 2; i++) {
        const char *db_name = (i == 0) ? "docs.db" : "tree.db";
        char src[MAX_PATH_LEN];
        char dst[MAX_PATH_LEN];
        
        snprintf(src, sizeof(src), "%s/%s", db_dir, db_name);
        snprintf(dst, sizeof(dst), "%s/%s_%s.bak", backup_dir, date_str, db_name);
        
        struct stat st;
        if (stat(src, &st) == 0) {
            // Kopieren
            FILE *fin = fopen(src, "rb");
            FILE *fout = fopen(dst, "wb");
            if (fin && fout) {
                char buf[8192];
                size_t bytes;
                while ((bytes = fread(buf, 1, sizeof(buf), fin)) > 0) {
                    fwrite(buf, 1, bytes, fout);
                }
                fclose(fin);
                fclose(fout);
                logger_info(logger, "Backup created: %s_%s.bak", date_str, db_name);
            } else {
                if (fin) fclose(fin);
                if (fout) fclose(fout);
                logger_error(logger, "Failed to create backup for %s", db_name);
            }
        }
    }
}

static void cleanup_old_backups(Logger *logger) {
    time_t cutoff = time(NULL) - (3 * 24 * 3600);
    int deleted = 0;
    
    for (int i = 0; i < 2; i++) {
        const char *db_name = (i == 0) ? "docs.db" : "tree.db";
        char pattern[MAX_PATH_LEN];
        snprintf(pattern, sizeof(pattern), "%s/*_%s.bak", backup_dir, db_name);
        
        // Wir parsen das Verzeichnis manuell
        DIR *dir = opendir(backup_dir);
        if (!dir) continue;
        
        struct dirent *entry;
        while ((entry = readdir(dir)) != NULL) {
            if (strstr(entry->d_name, db_name) && strstr(entry->d_name, ".bak")) {
                char full_path[MAX_PATH_LEN];
                snprintf(full_path, sizeof(full_path), "%s/%s", backup_dir, entry->d_name);
                
                struct stat st;
                if (stat(full_path, &st) == 0) {
                    // Datum aus Filename extrahieren
                    char date_part[32];
                    strncpy(date_part, entry->d_name, 10);
                    date_part[10] = '\0';
                    
                    char time_part[32];
                    strncpy(time_part, entry->d_name + 11, 5);
                    time_part[5] = '\0';
                    
                    char full_date[32];
                    snprintf(full_date, sizeof(full_date), "%s_%s", date_part, time_part);
                    
                    struct tm tm;
                    memset(&tm, 0, sizeof(tm));
                    strptime(full_date, "%Y-%m-%d_%H-%M", &tm);
                    time_t backup_time = mktime(&tm);
                    
                    if (backup_time < cutoff) {
                        if (unlink(full_path) == 0) {
                            deleted++;
                            logger_info(logger, "Old backup deleted: %s", entry->d_name);
                        }
                    }
                }
            }
        }
        closedir(dir);
    }
    
    if (deleted == 0) {
        logger_info(logger, "No old backups to delete");
    } else {
        logger_info(logger, "%d old backups deleted (< 3 days)", deleted);
    }
}

// Hauptzyklus
static void run_cycle(Logger *logger, MaintainerState *state) {
    logger_info(logger, "============================================================");
    logger_info(logger, "DB MAINTAINER CYCLE START");
    logger_info(logger, "============================================================");
    
    // 1. Tree-Befehl ausführen
    char tree_output[1024 * 1024] = {0};
    logger_info(logger, "Executing tree -a -L 6...");
    run_tree_command(logger, tree_output, sizeof(tree_output));
    if (strlen(tree_output) > 0) {
        update_tree_file(logger, tree_output);
        char iso_ts[64];
        get_iso_timestamp(iso_ts, sizeof(iso_ts));
        strncpy(state->last_tree_update, iso_ts, sizeof(state->last_tree_update)-1);
    }
    
    // 2. tree.db aktualisieren
    logger_info(logger, "Updating tree.db v2...");
    update_tree_db_v2(logger);
    
    // 3. Änderungen prüfen
    logger_info(logger, "Checking for documentation changes...");
    DocInfo current_hashes[MAX_FILES];
    int hash_count = 0;
    int changes = check_for_changes(state, current_hashes, &hash_count);
    
    if (changes > 0) {
        logger_info(logger, "%d changes found", changes);
        
        // 4. docs.db aktualisieren
        logger_info(logger, "Updating docs.db...");
        if (update_databases(logger)) {
            char iso_ts[64];
            get_iso_timestamp(iso_ts, sizeof(iso_ts));
            strncpy(state->last_check, iso_ts, sizeof(state->last_check)-1);
            
            // State aktualisieren
            state->file_count = hash_count;
            memcpy(state->file_hashes, current_hashes, hash_count * sizeof(DocInfo));
        }
    } else {
        logger_info(logger, "No documentation changes found");
    }
    
    // 5. Backup prüfen
    int do_backup = 1;
    if (strlen(state->last_backup) > 0) {
        struct tm tm;
        memset(&tm, 0, sizeof(tm));
        strptime(state->last_backup, "%Y-%m-%dT%H:%M:%S", &tm);
        time_t last_backup_time = mktime(&tm);
        time_t now = time(NULL);
        if (now - last_backup_time < 3600) {
            do_backup = 0;
        }
    }
    
    if (do_backup) {
        logger_info(logger, "Creating hourly backup...");
        create_backup(logger);
        char iso_ts[64];
        get_iso_timestamp(iso_ts, sizeof(iso_ts));
        strncpy(state->last_backup, iso_ts, sizeof(state->last_backup)-1);
        
        // 6. Alte Backups aufräumen
        logger_info(logger, "Cleaning up old backups (3 days retention)...");
        cleanup_old_backups(logger);
    } else {
        logger_info(logger, "Backup not needed (last backup < 1h)");
    }
    
    save_state(state);
    
    logger_info(logger, "============================================================");
    logger_info(logger, "DB MAINTAINER CYCLE END");
    logger_info(logger, "============================================================");
}

int main() {
    // Verzeichnisse initialisieren
    snprintf(db_dir, sizeof(db_dir), "%s/db", workspace);
    snprintf(backup_dir, sizeof(backup_dir), "%s/backups", db_dir);
    snprintf(log_dir, sizeof(log_dir), "%s/logs/db-maintainer", workspace);
    snprintf(important_dir, sizeof(important_dir), "%s/important", workspace);
    
    // Verzeichnisse erstellen
    ensure_directory(db_dir);
    ensure_directory(backup_dir);
    ensure_directory(log_dir);
    ensure_directory(important_dir);
    
    // Logger initialisieren
    Logger logger;
    logger_init(&logger);
    
    // State laden
    MaintainerState state;
    load_state(&state);
    
    // Hauptzyklus ausführen
    run_cycle(&logger, &state);
    
    return 0;
}
