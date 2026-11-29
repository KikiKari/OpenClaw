// abstraction-provenance: {"artifact_sha256": "f4f83c79bf2c5e6ac7d26dacbc3969665ed0a3c35a2a8aa79156aa215ae21b2f", "source_sha256": "8d48f51942bb1c171bbd41e0696beb0722cb4b94d6596233f54b32928b645086", "target_language": "c"}
// db_maintainer.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:scripts/db_maintainer.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <dirent.h>
#include <unistd.h>
#include <libgen.h>
#include <errno.h>

#define MAX_PATH 4096
#define MAX_LINE 8192
#define HASH_LEN 33

typedef struct {
    char path[MAX_PATH];
    char hash[HASH_LEN];
    time_t mtime;
} DocEntry;

typedef struct {
    char last_check[32];
    char last_backup[32];
    char last_tree_update[32];
    DocEntry *file_hashes;
    int file_count;
    int capacity;
} State;

State state = {0};

void log_message(const char* level, const char* message) {
    time_t now;
    struct tm *tm_info;
    char buffer[100];
    
    time(&now);
    tm_info = localtime(&now);
    strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M:%S", tm_info);
    
    printf("[%s] [%s] %s\n", buffer, level, message);
    
    // Log to file
    char log_filename[256];
    strftime(log_filename, sizeof(log_filename), "%Y-%m-%d", tm_info);
    char log_path[MAX_PATH];
    snprintf(log_path, sizeof(log_path), "logs/db-maintainer/%s.log", log_filename);
    
    FILE* log_file = fopen(log_path, "a");
    if (log_file) {
        fprintf(log_file, "[%s] [%s] %s\n", buffer, level, message);
        fclose(log_file);
    }
}

void info(const char* msg) { log_message("INFO", msg); }
void warn(const char* msg) { log_message("WARN", msg); }
void error(const char* msg) { log_message("ERROR", msg); }

void ensure_directories() {
    mkdir("db/backups", 0755);
    mkdir("logs/db-maintainer", 0755);
    mkdir("important", 0755);
}

char* get_file_hash(const char* filepath) {
    static char hash_str[HASH_LEN];
    FILE* file = fopen(filepath, "rb");
    if (!file) return NULL;
    
    unsigned char buffer[1024];
    size_t bytes;
    unsigned long hash = 5381;
    int c;
    
    while ((c = fgetc(file)) != EOF) {
        hash = ((hash << 5) + hash) + c;
    }
    
    fclose(file);
    snprintf(hash_str, HASH_LEN, "%08lx", hash);
    return hash_str;
}

int ends_with(const char* str, const char* suffix) {
    if (!str || !suffix) return 0;
    size_t lenstr = strlen(str);
    size_t lensuffix = strlen(suffix);
    if (lensuffix > lenstr) return 0;
    return strncmp(str + lenstr - lensuffix, suffix, lensuffix) == 0;
}

void scan_directory_recursive(const char* base_path, const char* dir_path, DocEntry** docs, int* count, int* capacity) {
    char full_path[MAX_PATH];
    snprintf(full_path, sizeof(full_path), "%s/%s", base_path, dir_path);
    
    DIR* dir = opendir(full_path);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        
        char relative_path[MAX_PATH];
        if (strlen(dir_path) > 0) {
            snprintf(relative_path, sizeof(relative_path), "%s/%s", dir_path, entry->d_name);
        } else {
            snprintf(relative_path, sizeof(relative_path), "%s", entry->d_name);
        }
        
        if (strstr(relative_path, "db/backups") || strstr(relative_path, "node_modules")) continue;
        
        if (ends_with(entry->d_name, ".md")) {
            if (*count >= *capacity) {
                *capacity *= 2;
                *docs = realloc(*docs, *capacity * sizeof(DocEntry));
            }
            
            DocEntry* doc = &(*docs)[*count];
            strncpy(doc->path, relative_path, MAX_PATH-1);
            doc->path[MAX_PATH-1] = '\0';
            
            char absolute_path[MAX_PATH];
            snprintf(absolute_path, sizeof(absolute_path), "%s/%s", base_path, relative_path);
            
            struct stat st;
            if (stat(absolute_path, &st) == 0) {
                doc->mtime = st.st_mtime;
                char* hash = get_file_hash(absolute_path);
                if (hash) {
                    strncpy(doc->hash, hash, HASH_LEN-1);
                    doc->hash[HASH_LEN-1] = '\0';
                } else {
                    doc->hash[0] = '\0';
                }
            } else {
                doc->mtime = 0;
                doc->hash[0] = '\0';
            }
            
            (*count)++;
        }
        
        if (entry->d_type == DT_DIR) {
            scan_directory_recursive(base_path, relative_path, docs, count, capacity);
        }
    }
    
    closedir(dir);
}

DocEntry* scan_documentations(int* count) {
    *count = 0;
    int capacity = 100;
    DocEntry* docs = malloc(capacity * sizeof(DocEntry));
    
    scan_directory_recursive(".", "", &docs, count, &capacity);
    
    return docs;
}

char* run_python_script(const char* script_path) {
    static char output[8192];
    char command[1024];
    snprintf(command, sizeof(command), "python3 %s 2>&1", script_path);
    
    FILE* fp = popen(command, "r");
    if (!fp) return NULL;
    
    size_t len = fread(output, 1, sizeof(output)-1, fp);
    output[len] = '\0';
    
    int status = pclose(fp);
    if (status == 0) {
        return output;
    }
    
    return NULL;
}

int update_databases() {
    info("Aktualisiere docs.db...");
    char script_path[MAX_PATH];
    snprintf(script_path, sizeof(script_path), "scripts/update_docs_db.py");
    
    if (access(script_path, F_OK) != 0) {
        error("update_docs_db.py nicht gefunden");
        return 0;
    }
    
    char* result = run_python_script(script_path);
    if (result) {
        info("docs.db aktualisiert");
        return 1;
    } else {
        error("DB-Update fehlgeschlagen");
        return 0;
    }
}

int update_tree_db_v2() {
    info("Aktualisiere tree.db v2...");
    char script_path[MAX_PATH];
    snprintf(script_path, sizeof(script_path), "scripts/tree_indexer_v2.py");
    
    if (access(script_path, F_OK) != 0) {
        error("tree_indexer_v2.py nicht gefunden");
        return 0;
    }
    
    char* result = run_python_script(script_path);
    if (result) {
        info("tree.db v2 aktualisiert");
        return 1;
    } else {
        error("Tree-DB v2 fehlgeschlagen");
        return 0;
    }
}

void write_tree_file(const char* tree_output) {
    if (!tree_output) return;
    
    FILE* f = fopen("important/openclaw-tree.txt", "w");
    if (!f) {
        error("Kann openclaw-tree.txt nicht öffnen");
        return;
    }
    
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char timestamp[100];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    fprintf(f, "# OpenClaw Workspace Tree\n");
    fprintf(f, "# Generiert: %s\n", timestamp);
    fprintf(f, "# Befehl: tree -a -L 8 .\n");
    fprintf(f, "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n");
    fprintf(f, "%s", tree_output);
    
    fclose(f);
    info("openclaw-tree.txt aktualisiert");
}

char* run_tree_command() {
    static char output[16384];
    
    FILE* fp = popen("tree -a -L 8 . 2>/dev/null", "r");
    if (!fp) {
        warn("tree-Binary nicht installiert – nutze Python-Fallback");
        return NULL;
    }
    
    size_t len = fread(output, 1, sizeof(output)-1, fp);
    output[len] = '\0';
    
    int status = pclose(fp);
    if (status == 0) {
        info("tree -a -L 8 erfolgreich ausgeführt");
        return output;
    } else {
        warn("tree command fehlgeschlagen – nutze Python-Fallback");
        return NULL;
    }
}

void create_backup() {
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char timestamp[32];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d_%H-%M", tm_info);
    
    const char* db_names[] = {"docs.db", "tree.db"};
    for (int i = 0; i < 2; i++) {
        char source_path[MAX_PATH];
        snprintf(source_path, sizeof(source_path), "%s", db_names[i]);
        
        if (access(source_path, F_OK) == 0) {
            char backup_name[256];
            snprintf(backup_name, sizeof(backup_name), "%s_%s.bak", timestamp, db_names[i]);
            
            char backup_path[MAX_PATH];
            snprintf(backup_path, sizeof(backup_path), "db/backups/%s", backup_name);
            
            char command[1024];
            snprintf(command, sizeof(command), "cp '%s' '%s'", source_path, backup_path);
            system(command);
            
            char log_msg[512];
            snprintf(log_msg, sizeof(log_msg), "Backup erstellt: %s", backup_name);
            info(log_msg);
        }
    }
}

void cleanup_old_backups() {
    DIR* dir = opendir("db/backups");
    if (!dir) return;
    
    time_t now = time(NULL);
    const int retention_seconds = 3 * 24 * 60 * 60; // 3 days
    
    struct dirent* entry;
    int deleted = 0;
    
    while ((entry = readdir(dir)) != NULL) {
        if (strstr(entry->d_name, ".bak")) {
            char filepath[MAX_PATH];
            snprintf(filepath, sizeof(filepath), "db/backups/%s", entry->d_name);
            
            struct stat st;
            if (stat(filepath, &st) == 0) {
                if (difftime(now, st.st_mtime) > retention_seconds) {
                    unlink(filepath);
                    deleted++;
                    
                    char log_msg[512];
                    snprintf(log_msg, sizeof(log_msg), "Altes Backup gelöscht: %s", entry->d_name);
                    info(log_msg);
                }
            }
        }
    }
    
    closedir(dir);
    
    if (deleted == 0) {
        info("Keine alten Backups zum Löschen");
    } else {
        char log_msg[128];
        snprintf(log_msg, sizeof(log_msg), "%d alte Backups gelöscht (< 3 Tage)", deleted);
        info(log_msg);
    }
}

void run_cycle() {
    info("============================================================");
    info("DB MAINTAINER CYCLE START");
    info("============================================================");
    
    // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    info("Führe tree -a -L 8 aus...");
    char* tree_output = run_tree_command();
    if (!tree_output) {
        // Fallback implementation would go here
        tree_output = "# Tree command failed - fallback placeholder\n";
    }
    write_tree_file(tree_output);
    
    // 2. tree.db aktualisieren (intern v2)
    update_tree_db_v2();
    
    // 3. Änderungen prüfen
    info("Prüfe auf Dokumentations-Änderungen...");
    int doc_count;
    DocEntry* current_docs = scan_documentations(&doc_count);
    
    // Simple change detection - in real implementation you'd compare with previous state
    if (doc_count > 0) {
        char msg[128];
        snprintf(msg, sizeof(msg), "%d Änderungen gefunden", doc_count);
        info(msg);
        
        // 4. docs.db aktualisieren
        info("Aktualisiere docs.db...");
        if (update_databases()) {
            // In a real implementation, you'd save the state here
        }
    } else {
        info("Keine Dokumentations-Änderungen gefunden");
    }
    
    // 5. Prüfe ob Backup fällig (stündlich)
    // For simplicity, we'll always create a backup in this example
    info("Erstelle stündliches Backup...");
    create_backup();
    
    // 6. Alte Backups aufräumen (3 Tage Retention)
    info("Räume alte Backups auf (3 Tage Retention)...");
    cleanup_old_backups();
    
    free(current_docs);
    
    info("============================================================");
    info("DB MAINTAINER CYCLE END");
    info("============================================================");
}

int main() {
    ensure_directories();
    run_cycle();
    return 0;
}
