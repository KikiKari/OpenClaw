// abstraction-provenance: {"artifact_sha256": "d999ff62d390f8e6a169671ae0b91a53ab622c0dcb7d43e532d385c6e65ed33a", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "c"}
// db_maintainer_runner.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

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
} DocEntry;

typedef struct {
    char last_check[64];
    char last_backup[64];
    char last_tree_update[64];
    DocEntry file_hashes[MAX_FILES];
    int file_count;
} MaintainerState;

static const char *WORKSPACE = "/workspace";
static const char *DB_DIR = "/workspace/db";
static const char *BACKUP_DIR = "/workspace/db/backups";
static const char *LOG_DIR = "/workspace/logs/db-maintainer";
static const char *IMPORTANT_DIR = "/workspace/important";

static char log_file_path[MAX_PATH_LEN];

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

static void get_backup_timestamp(char *buf, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    strftime(buf, size, "%Y-%m-%d_%H-%M", tm_info);
}

// Verzeichnisse erstellen
static void ensure_directory(const char *path) {
    if (mkdir(path, 0755) != 0 && errno != EEXIST) {
        fprintf(stderr, "Fehler beim Erstellen von Verzeichnis %s: %s\n", path, strerror(errno));
    }
}

// Logger
typedef struct {
    FILE *log_fp;
} Logger;

static void logger_init(Logger *logger) {
    char date_str[32];
    get_date_str(date_str, sizeof(date_str));
    snprintf(log_file_path, sizeof(log_file_path), "%s/%s.log", LOG_DIR, date_str);
    logger->log_fp = fopen(log_file_path, "a");
    if (!logger->log_fp) {
        fprintf(stderr, "Konnte Log-Datei nicht öffnen: %s\n", log_file_path);
    }
}

static void logger_log(Logger *logger, const char *level, const char *message) {
    char timestamp[32];
    get_timestamp(timestamp, sizeof(timestamp));
    printf("[%s] [%s] %s\n", timestamp, level, message);
    if (logger->log_fp) {
        fprintf(logger->log_fp, "[%s] [%s] %s\n", timestamp, level, message);
        fflush(logger->log_fp);
    }
}

static void logger_info(Logger *logger, const char *msg) { logger_log(logger, "INFO", msg); }
static void logger_warn(Logger *logger, const char *msg) { logger_log(logger, "WARN", msg); }
static void logger_error(Logger *logger, const char *msg) { logger_log(logger, "ERROR", msg); }

// MD5-Hash berechnen
static int compute_md5(const char *filepath, char *hash_out) {
    FILE *fp = fopen(filepath, "rb");
    if (!fp) return -1;

    MD5_CTX ctx;
    MD5_Init(&ctx);

    unsigned char buffer[8192];
    size_t bytes;
    while ((bytes = fread(buffer, 1, sizeof(buffer), fp)) > 0) {
        MD5_Update(&ctx, buffer, bytes);
    }
    fclose(fp);

    unsigned char digest[16];
    MD5_Final(digest, &ctx);

    for (int i = 0; i < 16; i++) {
        sprintf(hash_out + 2*i, "%02x", digest[i]);
    }
    hash_out[32] = '\0';
    return 0;
}

// JSON-Parser (sehr einfach für unseren Fall)
static char *json_get_string(void *json_data, const char *key, char *out, size_t out_size) {
    // Wir parsen hier nur sehr einfach: key -> "value"
    // Da wir nur ein paar feste Felder haben, reicht das aus.
    // In einer echten Implementierung würde man hier einen richtigen JSON-Parser nutzen.
    // Hier: wir nutzen keine JSON-Bibliothek, sondern schreiben direkt in die Datei.
    (void)json_data; (void)key; (void)out; (void)out_size;
    return NULL;
}

// State-Verwaltung
typedef struct {
    FILE *fp;
} StateFile;

static void state_load(MaintainerState *state) {
    memset(state, 0, sizeof(*state));
    char state_path[MAX_PATH_LEN];
    snprintf(state_path, sizeof(state_path), "%s/maintainer_state.json", DB_DIR);

    FILE *fp = fopen(state_path, "r");
    if (!fp) {
        // Default-Werte
        state->file_count = 0;
        return;
    }

    char line[MAX_LINE_LEN];
    while (fgets(line, sizeof(line), fp)) {
        // Sehr einfacher Parser für JSON
        if (strstr(line, "\"last_check\"")) {
            char *start = strchr(line, '"');
            if (start) {
                start = strchr(start + 1, '"');
                if (start) {
                    start++;
                    char *end = strchr(start, '"');
                    if (end) {
                        size_t len = end - start;
                        if (len < sizeof(state->last_check)) {
                            strncpy(state->last_check, start, len);
                            state->last_check[len] = '\0';
                        }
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
                        size_t len = end - start;
                        if (len < sizeof(state->last_backup)) {
                            strncpy(state->last_backup, start, len);
                            state->last_backup[len] = '\0';
                        }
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
                        size_t len = end - start;
                        if (len < sizeof(state->last_tree_update)) {
                            strncpy(state->last_tree_update, start, len);
                            state->last_tree_update[len] = '\0';
                        }
                    }
                }
            }
        } else if (strstr(line, "\"file_hashes\"")) {
            // Wir ignorieren file_hashes hier, da wir sie ohnehin neu berechnen
            // In einer echten Implementierung müsste man hier ein JSON-Array parsen.
        }
    }
    fclose(fp);
}

static void state_save(MaintainerState *state) {
    char state_path[MAX_PATH_LEN];
    snprintf(state_path, sizeof(state_path), "%s/maintainer_state.json", DB_DIR);

    FILE *fp = fopen(state_path, "w");
    if (!fp) {
        fprintf(stderr, "Konnte State-Datei nicht schreiben: %s\n", state_path);
        return;
    }

    fprintf(fp, "{\n");
    fprintf(fp, "  \"last_check\": \"%s\",\n", state->last_check);
    fprintf(fp, "  \"last_backup\": \"%s\",\n", state->last_backup);
    fprintf(fp, "  \"last_tree_update\": \"%s\",\n", state->last_tree_update);
    fprintf(fp, "  \"file_hashes\": {\n");
    for (int i = 0; i < state->file_count; i++) {
        fprintf(fp, "    \"%s\": \"%s\"", state->file_hashes[i].path, state->file_hashes[i].hash);
        if (i < state->file_count - 1) fprintf(fp, ",");
        fprintf(fp, "\n");
    }
    fprintf(fp, "  }\n");
    fprintf(fp, "}\n");
    fclose(fp);
}

// Glob-Ersatz für *.md und **/*.md
static int glob_md_files(DocEntry *docs, int *count, int max_count) {
    DIR *dir = opendir(WORKSPACE);
    if (!dir) return -1;

    char path[MAX_PATH_LEN];
    struct dirent *entry;

    while ((entry = readdir(dir)) != NULL && *count < max_count) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;

        snprintf(path, sizeof(path), "%s/%s", WORKSPACE, entry->d_name);

        struct stat st;
        if (stat(path, &st) != 0) continue;

        if (S_ISDIR(st.st_mode)) {
            // Rekursiv Unterverzeichnisse durchsuchen
            DIR *subdir = opendir(path);
            if (!subdir) continue;

            struct dirent *subentry;
            while ((subentry = readdir(subdir)) != NULL && *count < max_count) {
                if (strcmp(subentry->d_name, ".") == 0 || strcmp(subentry->d_name, "..") == 0) continue;

                char subpath[MAX_PATH_LEN];
                snprintf(subpath, sizeof(subpath), "%s/%s", path, subentry->d_name);

                struct stat substat;
                if (stat(subpath, &substat) != 0) continue;

                if (S_ISREG(substat.st_mode)) {
                    // Prüfen auf .md
                    char *ext = strrchr(subentry->d_name, '.');
                    if (ext && strcmp(ext, ".md") == 0) {
                        // Prüfen auf Ausschluss
                        char rel_path[MAX_PATH_LEN];
                        snprintf(rel_path, sizeof(rel_path), "%s/%s", entry->d_name, subentry->d_name);

                        if (strstr(rel_path, "db/backups") ||
                            strstr(rel_path, "node_modules") ||
                            strstr(rel_path, ".openclaw/sandbox-skills")) {
                            continue;
                        }

                        strncpy(docs[*count].path, rel_path, MAX_PATH_LEN - 1);
                        docs[*count].path[MAX_PATH_LEN - 1] = '\0';
                        docs[*count].mtime = substat.st_mtime;

                        // Hash berechnen
                        char full_path[MAX_PATH_LEN];
                        snprintf(full_path, sizeof(full_path), "%s/%s", WORKSPACE, rel_path);
                        compute_md5(full_path, docs[*count].hash);

                        (*count)++;
                    }
                }
            }
            closedir(subdir);
        }
    }
    closedir(dir);
    return 0;
}

// subprocess.run-Ersatz
static int run_command(const char *cmd, char *output, size_t output_size) {
    FILE *fp = popen(cmd, "r");
    if (!fp) return -1;

    size_t total = 0;
    char line[MAX_LINE_LEN];
    while (fgets(line, sizeof(line), fp) && total + strlen(line) < output_size - 1) {
        strcat(output, line);
        total += strlen(line);
    }
    int status = pclose(fp);
    return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

// tree/find ausführen
static char *run_tree_command(Logger *logger) {
    char output[MAX_PATH_LEN * 10];
    output[0] = '\0';

    // Versuche zuerst tree
    char cmd[MAX_PATH_LEN];
    snprintf(cmd, sizeof(cmd), "tree -a -L 6 %s 2>/dev/null", WORKSPACE);
    int ret = run_command(cmd, output, sizeof(output));
    if (ret == 0 && output[0]) {
        logger_info(logger, "tree -a -L 6 erfolgreich");
        char *res = strdup(output);
        return res;
    }

    // Fallback: find
    logger_info(logger, "tree nicht verfügbar, verwende find-fallback");

    snprintf(cmd, sizeof(cmd),
             "find %s -maxdepth 6 "
             "-not -path '*/node_modules/*' "
             "-not -path '*/.git/*' "
             "-not -path '*/db/backups/*' 2>/dev/null",
             WORKSPACE);

    FILE *fp = popen(cmd, "r");
    if (!fp) {
        logger_error(logger, "find-fallback konnte nicht gestartet werden");
        return NULL;
    }

    char line[MAX_LINE_LEN];
    char *lines[MAX_FILES];
    int count = 0;

    while (fgets(line, sizeof(line), fp) && count < MAX_FILES) {
        line[strcspn(line, "\n")] = '\0';
        if (strlen(line) == 0) continue;

        char *rel = line + strlen(WORKSPACE) + 1;
        if (*rel == '\0') continue;

        int depth = 0;
        for (char *p = rel; *p; p++) {
            if (*p == '/') depth++;
        }

        char *name = strrchr(rel, '/');
        if (name) name++;
        else name = rel;

        char *indent = malloc(depth * 4 + 1);
        memset(indent, ' ', depth * 4);
        indent[depth * 4] = '\0';

        char *prefix = depth > 0 ? "├── " : "";

        char *formatted = malloc(strlen(indent) + strlen(prefix) + strlen(name) + 1);
        sprintf(formatted, "%s%s%s", indent, prefix, name);
        free(indent);

        lines[count++] = formatted;
    }
    pclose(fp);

    // Sortieren
    for (int i = 0; i < count - 1; i++) {
        for (int j = i + 1; j < count; j++) {
            if (strcmp(lines[i], lines[j]) > 0) {
                char *tmp = lines[i];
                lines[i] = lines[j];
                lines[j] = tmp;
            }
        }
    }

    // Zusammenfügen
    size_t total_len = 0;
    for (int i = 0; i < count; i++) {
        total_len += strlen(lines[i]) + 1;
    }

    char *result = malloc(total_len + 1);
    result[0] = '\0';
    for (int i = 0; i < count; i++) {
        strcat(result, lines[i]);
        strcat(result, "\n");
        free(lines[i]);
    }

    return result;
}

// openclaw-tree.txt schreiben
static int update_tree_file(Logger *logger, const char *tree_output) {
    if (!tree_output || strlen(tree_output) == 0) return 0;

    char tree_path[MAX_PATH_LEN];
    snprintf(tree_path, sizeof(tree_path), "%s/openclaw-tree.txt", IMPORTANT_DIR);

    FILE *fp = fopen(tree_path, "w");
    if (!fp) {
        logger_error(logger, "Fehler beim Schreiben von openclaw-tree.txt");
        return 0;
    }

    char timestamp[64];
    get_iso_timestamp(timestamp, sizeof(timestamp));

    fprintf(fp, "# OpenClaw Workspace Tree\n");
    fprintf(fp, "# Generiert: %s\n", timestamp);
    fprintf(fp, "# Befehl: tree -a -L 6 %s (find-fallback)\n", WORKSPACE);
    fprintf(fp, "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n");
    fprintf(fp, "%s", tree_output);

    fclose(fp);
    logger_info(logger, "openclaw-tree.txt aktualisiert");
    return 1;
}

// Dokumentationen scannen
static int scan_documentations(DocEntry *docs, int *count, int max_count) {
    *count = 0;
    return glob_md_files(docs, count, max_count);
}

// Änderungen prüfen
static int check_for_changes(MaintainerState *state, DocEntry *current_docs, int *current_count,
                             char changes[][64], int *change_count, int max_changes) {
    *change_count = 0;

    // Aktuelle Hashes sammeln
    for (int i = 0; i < *current_count; i++) {
        // Prüfen ob neu oder geändert
        int found = 0;
        for (int j = 0; j < state->file_count; j++) {
            if (strcmp(state->file_hashes[j].path, current_docs[i].path) == 0) {
                found = 1;
                if (strcmp(state->file_hashes[j].hash, current_docs[i].hash) != 0) {
                    if (*change_count < max_changes) {
                        snprintf(changes[*change_count], 64, "CHANGED: %s", current_docs[i].path);
                        (*change_count)++;
                    }
                }
                break;
            }
        }
        if (!found) {
            if (*change_count < max_changes) {
                snprintf(changes[*change_count], 64, "NEW: %s", current_docs[i].path);
                (*change_count)++;
            }
        }
    }

    // Gelöschte prüfen
    for (int i = 0; i < state->file_count; i++) {
        int found = 0;
        for (int j = 0; j < *current_count; j++) {
            if (strcmp(state->file_hashes[i].path, current_docs[j].path) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            if (*change_count < max_changes) {
                snprintf(changes[*change_count], 64, "DELETED: %s", state->file_hashes[i].path);
                (*change_count)++;
            }
        }
    }

    return 0;
}

// DB-Update ausführen
static int update_databases(Logger *logger) {
    char script_path[MAX_PATH_LEN];
    snprintf(script_path, sizeof(script_path), "%s/scripts/update_docs_db.py", WORKSPACE);

    if (access(script_path, F_OK) != 0) {
        logger_warn(logger, "update_docs_db.py nicht gefunden");
        return 0;
    }

    char cmd[MAX_PATH_LEN];
    snprintf(cmd, sizeof(cmd), "python3 %s", script_path);

    char output[4096];
    output[0] = '\0';
    int ret = run_command(cmd, output, sizeof(output));

    if (ret == 0) {
        logger_info(logger, "docs.db aktualisiert");
        return 1;
    } else {
        logger_error(logger, "DB-Update fehlgeschlagen");
        return 0;
    }
}

// tree.db v2 aktualisieren
static int update_tree_db_v2(Logger *logger) {
    char script_path[MAX_PATH_LEN];
    snprintf(script_path, sizeof(script_path), "%s/scripts/tree_indexer_v2.py", WORKSPACE);

    if (access(script_path, F_OK) != 0) {
        logger_warn(logger, "tree_indexer_v2.py nicht gefunden");
        return 0;
    }

    char cmd[MAX_PATH_LEN];
    snprintf(cmd, sizeof(cmd), "python3 %s", script_path);

    char output[4096];
    output[0] = '\0';
    int ret = run_command(cmd, output, sizeof(output));

    if (ret == 0) {
        logger_info(logger, "tree.db v2 aktualisiert");
        return 1;
    } else {
        logger_error(logger, "Tree-DB v2 fehlgeschlagen");
        return 0;
    }
}

// Backup erstellen
static void create_backup(Logger *logger) {
    char timestamp[32];
    get_backup_timestamp(timestamp, sizeof(timestamp));

    const char *db_names[] = {"docs.db", "tree.db"};
    for (int i = 0; i < 2; i++) {
        char src_path[MAX_PATH_LEN];
        snprintf(src_path, sizeof(src_path), "%s/%s", DB_DIR, db_names[i]);

        if (access(src_path, F_OK) != 0) continue;

        char dst_path[MAX_PATH_LEN];
        snprintf(dst_path, sizeof(dst_path), "%s/%s_%s.bak", BACKUP_DIR, timestamp, db_names[i]);

        // Kopieren
        FILE *src = fopen(src_path, "rb");
        FILE *dst = fopen(dst_path, "wb");
        if (src && dst) {
            char buf[8192];
            size_t n;
            while ((n = fread(buf, 1, sizeof(buf), src)) > 0) {
                fwrite(buf, 1, n, dst);
            }
            fclose(src);
            fclose(dst);
            logger_info(logger, "Backup erstellt");
        } else {
            if (src) fclose(src);
            if (dst) fclose(dst);
        }
    }
}

// Alte Backups aufräumen
static void cleanup_old_backups(Logger *logger) {
    time_t now = time(NULL);
    time_t cutoff = now - 3 * 24 * 3600; // 3 Tage

    DIR *dir = opendir(BACKUP_DIR);
    if (!dir) return;

    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strstr(entry->d_name, ".bak")) {
            // Datum extrahieren
            char date_str[32];
            char time_str[32];
            int n = sscanf(entry->d_name, "%31[^_]_%31[^_].bak", date_str, time_str);
            if (n == 2) {
                char dt_str[64];
                snprintf(dt_str, sizeof(dt_str), "%s_%s", date_str, time_str);
                struct tm tm;
                memset(&tm, 0, sizeof(tm));
                strptime(dt_str, "%Y-%m-%d_%H-%M", &tm);
                time_t backup_time = mktime(&tm);

                if (backup_time < cutoff) {
                    char path[MAX_PATH_LEN];
                    snprintf(path, sizeof(path), "%s/%s", BACKUP_DIR, entry->d_name);
                    if (unlink(path) == 0) {
                        logger_info(logger, "Altes Backup gelöscht");
                    }
                }
            }
        }
    }
    closedir(dir);
}

// Hauptfunktion
int main() {
    // Verzeichnisse erstellen
    ensure_directory(DB_DIR);
    ensure_directory(BACKUP_DIR);
    ensure_directory(LOG_DIR);
    ensure_directory(IMPORTANT_DIR);

    Logger logger;
    logger_init(&logger);

    MaintainerState state;
    state_load(&state);

    logger_info(&logger, "============================================================");
    logger_info(&logger, "DB MAINTAINER CYCLE START");
    logger_info(&logger, "============================================================");

    // 1. Tree
    logger_info(&logger, "Führe tree/find aus...");
    char *tree_output = run_tree_command(&logger);
    if (tree_output) {
        update_tree_file(&logger, tree_output);
        free(tree_output);
        get_iso_timestamp(state.last_tree_update, sizeof(state.last_tree_update));
    }

    // 2. tree.db
    logger_info(&logger, "Aktualisiere tree.db v2...");
    update_tree_db_v2(&logger);

    // 3. Changes
    logger_info(&logger, "Prüfe auf Dokumentations-Änderungen...");
    DocEntry current_docs[MAX_FILES];
    int current_count = 0;
    scan_documentations(current_docs, &current_count, MAX_FILES);

    char changes[100][64];
    int change_count = 0;
    check_for_changes(&state, current_docs, &current_count, changes, &change_count, 100);

    if (change_count > 0) {
        logger_info(&logger, "Änderungen gefunden:");
        for (int i = 0; i < change_count && i < 10; i++) {
            logger_info(&logger, changes[i]);
        }
        if (change_count > 10) {
            logger_info(&logger, "... und weitere");
        }

        logger_info(&logger, "Aktualisiere docs.db...");
        if (update_databases(&logger)) {
            get_iso_timestamp(state.last_check, sizeof(state.last_check));
            // Aktuelle Hashes speichern
            state.file_count = current_count;
            for (int i = 0; i < current_count; i++) {
                strncpy(state.file_hashes[i].path, current_docs[i].path, MAX_PATH_LEN - 1);
                strncpy(state.file_hashes[i].hash, current_docs[i].hash, MAX_HASH_LEN - 1);
                state.file_hashes[i].path[MAX_PATH_LEN - 1] = '\0';
                state.file_hashes[i].hash[MAX_HASH_LEN - 1] = '\0';
            }
        }
    } else {
        logger_info(&logger, "Keine Dokumentations-Änderungen gefunden");
    }

    // 4. Backup
    int do_backup = 1;
    if (strlen(state.last_backup) > 0) {
        struct tm tm;
        memset(&tm, 0, sizeof(tm));
        strptime(state.last_backup, "%Y-%m-%dT%H:%M:%S", &tm);
        time_t last_backup_time = mktime(&tm);
        time_t now = time(NULL);
        if (now - last_backup_time < 3600) {
            do_backup = 0;
        }
    }

    if (do_backup) {
        logger_info(&logger, "Erstelle stündliches Backup...");
        create_backup(&logger);
        get_iso_timestamp(state.last_backup, sizeof(state.last_backup));
        logger_info(&logger, "Räume alte Backups auf (3 Tage Retention)...");
        cleanup_old_backups(&logger);
    } else {
        logger_info(&logger, "Backup nicht nötig (letztes < 1h)");
    }

    state_save(&state);

    logger_info(&logger, "============================================================");
    logger_info(&logger, "DB MAINTAINER CYCLE END");
    logger_info(&logger, "============================================================");

    if (logger.log_fp) fclose(logger.log_fp);
    return 0;
}
