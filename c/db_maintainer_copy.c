// abstraction-provenance: {"artifact_sha256": "7e522fcbf1ecab2c73a5f2657f02c0fd2dd5cba3158a97a2bc423ad64f7f8387", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "c"}
// db_maintainer_copy.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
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
#include <glob.h>
#include <libgen.h>
#include <limits.h>

#define MAX_PATH_LEN 4096
#define MAX_LINE_LEN 1024
#define MAX_FILES 10000
#define MAX_BACKUPS 1000
#define RETENTION_DAYS 3
#define WORKSPACE "."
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

static MaintainerState state;
static char today_log[MAX_PATH_LEN];
static FILE *log_fp = NULL;

// Hilfsfunktionen
static void ensure_directory(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) {
        mkdir(path, 0755);
    }
}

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

static void log_message(const char *level, const char *fmt, ...) {
    char timestamp[32];
    char line[MAX_LINE_LEN];
    va_list args;
    
    get_timestamp(timestamp, sizeof(timestamp));
    snprintf(line, sizeof(line), "[%s] [%s] ", timestamp, level);
    
    va_start(args, fmt);
    vsnprintf(line + strlen(line), sizeof(line) - strlen(line), fmt, args);
    va_end(args);
    
    printf("%s\n", line);
    
    if (!log_fp) {
        log_fp = fopen(today_log, "a");
    }
    if (log_fp) {
        fprintf(log_fp, "%s\n", line);
        fflush(log_fp);
    }
}

static void log_info(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    char msg[MAX_LINE_LEN];
    vsnprintf(msg, sizeof(msg), fmt, args);
    va_end(args);
    log_message("INFO", "%s", msg);
}

static void log_warn(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    char msg[MAX_LINE_LEN];
    vsnprintf(msg, sizeof(msg), fmt, args);
    va_end(args);
    log_message("WARN", "%s", msg);
}

static void log_error(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    char msg[MAX_LINE_LEN];
    vsnprintf(msg, sizeof(msg), fmt, args);
    va_end(args);
    log_message("ERROR", "%s", msg);
}

static char *get_file_md5(const char *filepath) {
    static char hash_str[33];
    FILE *file = fopen(filepath, "rb");
    if (!file) {
        return NULL;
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
        sprintf(hash_str + i * 2, "%02x", digest[i]);
    }
    hash_str[32] = '\0';
    
    return hash_str;
}

static int run_command(const char *cmd, char *output, size_t output_size) {
    FILE *fp = popen(cmd, "r");
    if (!fp) {
        return -1;
    }
    
    output[0] = '\0';
    size_t total = 0;
    char buffer[1024];
    
    while (fgets(buffer, sizeof(buffer), fp) != NULL) {
        size_t len = strlen(buffer);
        if (total + len < output_size - 1) {
            strcat(output, buffer);
            total += len;
        }
    }
    
    int status = pclose(fp);
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static int run_subprocess(const char *const argv[], char *output, size_t output_size) {
    int pipefd[2];
    if (pipe(pipefd) == -1) {
        return -1;
    }
    
    pid_t pid = fork();
    if (pid == 0) {
        close(pipefd[0]);
        dup2(pipefd[1], STDOUT_FILENO);
        close(pipefd[1]);
        
        execvp(argv[0], (char *const *)argv);
        exit(127);
    } else if (pid > 0) {
        close(pipefd[1]);
        
        output[0] = '\0';
        size_t total = 0;
        char buffer[1024];
        
        while (1) {
            ssize_t n = read(pipefd[0], buffer, sizeof(buffer) - 1);
            if (n <= 0) break;
            buffer[n] = '\0';
            if (total + n < output_size - 1) {
                strcat(output, buffer);
                total += n;
            }
        }
        close(pipefd[0]);
        
        int status;
        waitpid(pid, &status, 0);
        return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
    }
    
    return -1;
}

static void load_state(void) {
    memset(&state, 0, sizeof(state));
    
    FILE *fp = fopen(STATE_FILE, "r");
    if (!fp) {
        return;
    }
    
    char line[MAX_LINE_LEN];
    char key[64], value[MAX_LINE_LEN];
    
    while (fgets(line, sizeof(line), fp)) {
        if (sscanf(line, "\"%63[^\"]\" : \"%[^\"]\"", key, value) == 2) {
            if (strcmp(key, "last_check") == 0) {
                strncpy(state.last_check, value, sizeof(state.last_check) - 1);
            } else if (strcmp(key, "last_backup") == 0) {
                strncpy(state.last_backup, value, sizeof(state.last_backup) - 1);
            } else if (strcmp(key, "last_tree_update") == 0) {
                strncpy(state.last_tree_update, value, sizeof(state.last_tree_update) - 1);
            }
        } else if (strstr(line, "\"file_hashes\"")) {
            // Einfache Hash-Liste parsen (nur für die wichtigsten Einträge)
            while (fgets(line, sizeof(line), fp) && strstr(line, "}")) {
                char path[MAX_PATH_LEN], hash[33];
                if (sscanf(line, "\"%[^\"]\" : \"%32[^\"]\"", path, hash) == 2) {
                    if (state.file_count < MAX_FILES) {
                        strncpy(state.file_hashes[state.file_count].path, path, MAX_PATH_LEN - 1);
                        strncpy(state.file_hashes[state.file_count].hash, hash, 32);
                        state.file_hashes[state.file_count].hash[32] = '\0';
                        state.file_count++;
                    }
                }
            }
        }
    }
    
    fclose(fp);
}

static void save_state(void) {
    FILE *fp = fopen(STATE_FILE, "w");
    if (!fp) {
        log_error("Konnte State-Datei nicht schreiben");
        return;
    }
    
    fprintf(fp, "{\n");
    if (state.last_check[0]) {
        fprintf(fp, "  \"last_check\": \"%s\",\n", state.last_check);
    }
    if (state.last_backup[0]) {
        fprintf(fp, "  \"last_backup\": \"%s\",\n", state.last_backup);
    }
    if (state.last_tree_update[0]) {
        fprintf(fp, "  \"last_tree_update\": \"%s\",\n", state.last_tree_update);
    }
    
    fprintf(fp, "  \"file_hashes\": {\n");
    for (int i = 0; i < state.file_count; i++) {
        fprintf(fp, "    \"%s\": \"%s\"%s\n", 
                state.file_hashes[i].path, 
                state.file_hashes[i].hash,
                (i < state.file_count - 1) ? "," : "");
    }
    fprintf(fp, "  }\n");
    fprintf(fp, "}\n");
    
    fclose(fp);
}

static int run_tree_command(char *output, size_t output_size) {
    const char *argv[] = {"tree", "-a", "-L", "6", WORKSPACE, NULL};
    return run_subprocess(argv, output, output_size);
}

static int update_tree_file(const char *tree_output) {
    if (!tree_output || strlen(tree_output) == 0) {
        return 0;
    }
    
    char header[MAX_LINE_LEN * 2];
    char timestamp[32];
    get_timestamp(timestamp, sizeof(timestamp));
    
    snprintf(header, sizeof(header),
        "# OpenClaw Workspace Tree\n"
        "# Generiert: %s\n"
        "# Befehl: tree -a -L 6 %s\n"
        "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n",
        timestamp, WORKSPACE);
    
    FILE *fp = fopen(TREE_FILE, "w");
    if (!fp) {
        log_error("Konnte openclaw-tree.txt nicht schreiben");
        return 0;
    }
    
    fprintf(fp, "%s", header);
    fprintf(fp, "%s", tree_output);
    fclose(fp);
    
    log_info("openclaw-tree.txt aktualisiert: %s", TREE_FILE);
    return 1;
}

static int scan_documentations(DocInfo *docs, int *count) {
    *count = 0;
    
    glob_t globbuf;
    glob("*.md", GLOB_NOSORT, NULL, &globbuf);
    glob("**/*.md", GLOB_NOSORT | GLOB_APPEND, NULL, &globbuf);
    
    for (size_t i = 0; i < globbuf.gl_pathc && *count < MAX_FILES; i++) {
        const char *path = globbuf.gl_pathv[i];
        
        // Prüfen, ob es eine Datei ist und keine Symlink
        struct stat st;
        if (lstat(path, &st) != 0 || !S_ISREG(st.st_mode)) {
            continue;
        }
        
        // Ausschließen von db/backups und node_modules
        if (strstr(path, "db/backups") || strstr(path, "node_modules")) {
            continue;
        }
        
        strncpy(docs[*count].path, path, MAX_PATH_LEN - 1);
        docs[*count].path[MAX_PATH_LEN - 1] = '\0';
        
        // relativen Pfad berechnen
        char rel_path[MAX_PATH_LEN];
        if (strncmp(path, WORKSPACE "/", strlen(WORKSPACE) + 1) == 0) {
            strcpy(rel_path, path + strlen(WORKSPACE) + 1);
        } else {
            strcpy(rel_path, path);
        }
        strncpy(docs[*count].path, rel_path, MAX_PATH_LEN - 1);
        docs[*count].path[MAX_PATH_LEN - 1] = '\0';
        
        // MD5 Hash berechnen
        char *hash = get_file_md5(path);
        if (hash) {
            strncpy(docs[*count].hash, hash, 32);
            docs[*count].hash[32] = '\0';
        } else {
            strcpy(docs[*count].hash, "");
        }
        
        docs[*count].mtime = st.st_mtime;
        (*count)++;
    }
    
    globfree(&globbuf);
    return *count;
}

static int check_for_changes(DocInfo *current_docs, int current_count, char **changes, int *change_count) {
    *change_count = 0;
    
    for (int i = 0; i < current_count && *change_count < 100; i++) {
        int found = 0;
        for (int j = 0; j < state.file_count; j++) {
            if (strcmp(current_docs[i].path, state.file_hashes[j].path) == 0) {
                found = 1;
                if (strcmp(current_docs[i].hash, state.file_hashes[j].hash) != 0) {
                    snprintf(changes[*change_count], MAX_LINE_LEN, "CHANGED: %s", current_docs[i].path);
                    (*change_count)++;
                }
                break;
            }
        }
        if (!found) {
            snprintf(changes[*change_count], MAX_LINE_LEN, "NEW: %s", current_docs[i].path);
            (*change_count)++;
        }
    }
    
    // Prüfen auf gelöschte Dateien
    for (int j = 0; j < state.file_count; j++) {
        int found = 0;
        for (int i = 0; i < current_count; i++) {
            if (strcmp(state.file_hashes[j].path, current_docs[i].path) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            snprintf(changes[*change_count], MAX_LINE_LEN, "DELETED: %s", state.file_hashes[j].path);
            (*change_count)++;
        }
    }
    
    return *change_count;
}

static int update_databases(void) {
    const char *argv[] = {"python3", "scripts/update_docs_db.py", NULL};
    char output[4096];
    int ret = run_subprocess(argv, output, sizeof(output));
    
    if (ret == 0) {
        log_info("docs.db aktualisiert");
        return 1;
    } else {
        log_error("DB-Update fehlgeschlagen: %s", output);
        return 0;
    }
}

static int update_tree_db_v2(void) {
    const char *argv[] = {"python3", "scripts/tree_indexer_v2.py", NULL};
    char output[4096];
    int ret = run_subprocess(argv, output, sizeof(output));
    
    if (ret == 0) {
        log_info("tree.db v2 aktualisiert");
        return 1;
    } else {
        log_error("Tree-DB v2 fehlgeschlagen: %s", output);
        return 0;
    }
}

static void create_backup(void) {
    char timestamp[32];
    get_backup_timestamp(timestamp, sizeof(timestamp));
    
    const char *db_names[] = {"docs.db", "tree.db"};
    for (int i = 0; i < 2; i++) {
        char source[MAX_PATH_LEN];
        char backup_name[MAX_PATH_LEN];
        char backup_path[MAX_PATH_LEN];
        
        snprintf(source, sizeof(source), "%s/%s", DB_DIR, db_names[i]);
        
        if (access(source, F_OK) != 0) {
            continue;
        }
        
        snprintf(backup_name, sizeof(backup_name), "%s_%s.bak", timestamp, db_names[i]);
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
            log_error("Konnte Backup nicht erstellen: %s", backup_name);
        }
    }
}

static void cleanup_old_backups(void) {
    time_t now = time(NULL);
    time_t cutoff = now - (RETENTION_DAYS * 24 * 60 * 60);
    
    DIR *dir = opendir(BACKUP_DIR);
    if (!dir) {
        log_warn("Konnte Backup-Verzeichnis nicht öffnen");
        return;
    }
    
    int deleted = 0;
    struct dirent *entry;
    char backup_path[MAX_PATH_LEN];
    
    while ((entry = readdir(dir)) != NULL) {
        if (strstr(entry->d_name, ".bak")) {
            // Datum aus Filename extrahieren
            char date_str[16], time_str[16];
            if (sscanf(entry->d_name, "%15[^_]%*[_]%15[^_].bak", date_str, time_str) == 2) {
                char datetime_str[32];
                snprintf(datetime_str, sizeof(datetime_str), "%s_%s", date_str, time_str);
                
                struct tm tm_info;
                memset(&tm_info, 0, sizeof(tm_info));
                strptime(datetime_str, "%Y-%m-%d_%H-%M", &tm_info);
                
                time_t backup_time = mktime(&tm_info);
                
                if (backup_time < cutoff) {
                    snprintf(backup_path, sizeof(backup_path), "%s/%s", BACKUP_DIR, entry->d_name);
                    if (unlink(backup_path) == 0) {
                        deleted++;
                        log_info("Altes Backup gelöscht: %s", entry->d_name);
                    }
                }
            } else {
                log_warn("Konnte Backup-Datum nicht parsen: %s", entry->d_name);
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

static void run_cycle(void) {
    log_info("============================================================");
    log_info("DB MAINTAINER CYCLE START");
    log_info("============================================================");
    
    // 1. Tree-Befehl ausführen
    log_info("Führe tree -a -L 6 aus...");
    char tree_output[1024 * 1024];
    int ret = run_tree_command(tree_output, sizeof(tree_output));
    if (ret == 0 && strlen(tree_output) > 0) {
        update_tree_file(tree_output);
        char timestamp[32];
        get_timestamp(timestamp, sizeof(timestamp));
        strncpy(state.last_tree_update, timestamp, sizeof(state.last_tree_update) - 1);
    }
    
    // 2. tree.db aktualisieren
    log_info("Aktualisiere tree.db v2...");
    update_tree_db_v2();
    
    // 3. Änderungen prüfen
    log_info("Prüfe auf Dokumentations-Änderungen...");
    DocInfo current_docs[MAX_FILES];
    int current_count = 0;
    scan_documentations(current_docs, &current_count);
    
    char changes[100][MAX_LINE_LEN];
    int change_count = 0;
    check_for_changes(current_docs, current_count, changes, &change_count);
    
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
        if (update_databases()) {
            char timestamp[32];
            get_timestamp(timestamp, sizeof(timestamp));
            strncpy(state.last_check, timestamp, sizeof(state.last_check) - 1);
            
            // State aktualisieren
            state.file_count = current_count;
            for (int i = 0; i < current_count; i++) {
                strncpy(state.file_hashes[i].path, current_docs[i].path, MAX_PATH_LEN - 1);
                strncpy(state.file_hashes[i].hash, current_docs[i].hash, 32);
                state.file_hashes[i].hash[32] = '\0';
            }
        }
    } else {
        log_info("Keine Dokumentations-Änderungen gefunden");
    }
    
    // 5. Backup prüfen
    log_info("Prüfe Backup-Zeitpunkt...");
    time_t now = time(NULL);
    time_t last_backup_time = 0;
    
    if (state.last_backup[0]) {
        struct tm tm_info;
        memset(&tm_info, 0, sizeof(tm_info));
        strptime(state.last_backup, "%Y-%m-%d %H:%M:%S", &tm_info);
        last_backup_time = mktime(&tm_info);
    }
    
    int do_backup = (now - last_backup_time >= 3600) || (last_backup_time == 0);
    
    if (do_backup) {
        log_info("Erstelle stündliches Backup...");
        create_backup();
        
        char timestamp[32];
        get_timestamp(timestamp, sizeof(timestamp));
        strncpy(state.last_backup, timestamp, sizeof(state.last_backup) - 1);
        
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
    
    // Log-Datei initialisieren
    get_date_timestamp(today_log, sizeof(today_log));
    strcat(today_log, ".log");
    
    // State laden
    load_state();
    
    // Hauptzyklus ausführen
    run_cycle();
    
    // Log-Datei schließen
    if (log_fp) {
        fclose(log_fp);
    }
    
    return 0;
}
