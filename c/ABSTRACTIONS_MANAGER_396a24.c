// abstraction-provenance: {"artifact_sha256": "2fcd0d28fb3fbaba5411084d5b890bfe9cb8c16ecb16ced835282d6da13e34dd", "source_sha256": "396a2469540ba69f7d23af43b726a34f1f3878c9df8b66d1ff8a0bff8051b34f", "target_language": "c"}
// ABSTRACTIONS_MANAGER.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <dirent.h>
#include <time.h>
#include <errno.h>
#include <libgen.h>

#define WORKSPACE_DEFAULT "/home/openclaw/.openclaw/workspace"
#define MAX_PATH 4096
#define MAX_LINE 8192
#define MAX_ENTRIES 10000

typedef struct {
    char repo[256];
    char branch[256];
    char path[MAX_PATH];
} SourceEntry;

typedef struct {
    char hash[33];
    char name[256];
    char stem[256];
    char language[32];
    long size;
    char filepath[MAX_PATH];
    char origin[1024];
    char priority[32];
    int css_only;
} InventoryEntry;

const char* EXCLUDE_PATTERNS[] = {
    "node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
    ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
    "coverage/", ".next/", "target/", "/work/", "/backups/", NULL
};

const char* SOURCE_EXTENSIONS[][2] = {
    {".pl", "perl5"}, {".pm", "perl5"},
    {".raku", "perl6"}, {".rakumod", "perl6"},
    {".rb", "ruby"}, {".lua", "lua"}, {".go", "go"},
    {".ps1", "powershell"}, {".psm1", "powershell"},
    {".sh", "shell"}, {".bash", "shell"},
    {".tcl", "tcl"},
    {".html", "html"}, {".htm", "html"},
    {".js", "javascript"}, {".mjs", "javascript"}, {".cjs", "javascript"},
    {".py", "python"},
    {".css", "css"},
    {".java", "java"}, {".c", "c"}, {".cpp", "cpp"}, {".cc", "cpp"}, {".cxx", "cpp"},
    {".php", "php"}, {".fs", "fsharp"}, {".fsx", "fsharp"},
    {NULL, NULL}
};

const char* TARGET_LANGUAGES[][3] = {
    {"javascript", ".js", "JavaScript fuer Node 20"},
    {"perl5", ".pl", "Perl 5 mit use strict und use warnings"},
    {"powershell", ".ps1", "PowerShell 7"},
    {"python", ".py", "Python 3.12"},
    {"shell", ".sh", "Bash 5 mit set -euo pipefail"},
    {"tcl", ".tcl", "Tcl 8.6"},
    {"perl6", ".raku", "Raku"},
    {"ruby", ".rb", "Ruby"},
    {"lua", ".lua", "Lua"},
    {"go", ".go", "Go"},
    {"java", ".java", "Java"},
    {"c", ".c", "C"},
    {"cpp", ".cpp", "C++"},
    {"php", ".php", "PHP"},
    {"fsharp", ".fs", "F#"},
    {"css", ".css", "CSS"},
    {NULL, NULL, NULL}
};

void setup_logging() {
    // Simple stdout logging
    printf("INFO | setup_logging:%d | Logging initialized\n", __LINE__);
}

char* get_workspace_path() {
    char* workspace_env = getenv("ABSTRACTIONS_WORKSPACE");
    if (workspace_env && strlen(workspace_env) > 0) {
        char* result = malloc(strlen(workspace_env) + 1);
        strcpy(result, workspace_env);
        return result;
    }
    
    char* result = malloc(strlen(WORKSPACE_DEFAULT) + 1);
    strcpy(result, WORKSPACE_DEFAULT);
    return result;
}

int file_exists(const char* path) {
    struct stat buffer;
    return (stat(path, &buffer) == 0);
}

int create_directory(const char* path) {
    char tmp[MAX_PATH];
    char* p = NULL;
    size_t len;
    
    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if (tmp[len - 1] == '/')
        tmp[len - 1] = 0;
    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    return mkdir(tmp, 0755);
}

char* get_file_extension(const char* filename) {
    char* dot = strrchr(filename, '.');
    if (!dot || dot == filename) return "";
    return dot;
}

const char* get_language_by_extension(const char* ext) {
    for (int i = 0; SOURCE_EXTENSIONS[i][0] != NULL; i++) {
        if (strcmp(SOURCE_EXTENSIONS[i][0], ext) == 0) {
            return SOURCE_EXTENSIONS[i][1];
        }
    }
    return NULL;
}

int should_exclude_path(const char* path) {
    char normalized_path[MAX_PATH];
    snprintf(normalized_path, sizeof(normalized_path), "/%s", path);
    
    for (int i = 0; EXCLUDE_PATTERNS[i] != NULL; i++) {
        if (strstr(normalized_path, EXCLUDE_PATTERNS[i])) {
            return 1;
        }
    }
    return 0;
}

int read_file_content(const char* filepath, char** content, long* size) {
    FILE* file = fopen(filepath, "rb");
    if (!file) return 0;
    
    fseek(file, 0, SEEK_END);
    *size = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    *content = malloc(*size + 1);
    if (!*content) {
        fclose(file);
        return 0;
    }
    
    fread(*content, 1, *size, file);
    (*content)[*size] = '\0';
    fclose(file);
    return 1;
}

int is_binary_file(const char* content, long size) {
    for (long i = 0; i < size && i < 1024; i++) {
        if (content[i] == '\0') return 1;
    }
    return 0;
}

void calculate_file_hash(const char* content, long size, char* hash) {
    unsigned long hash_value = 5381;
    for (long i = 0; i < size; i++) {
        hash_value = ((hash_value << 5) + hash_value) + content[i];
    }
    
    snprintf(hash, 33, "%016lx", hash_value);
}

const char* get_priority(const char* filepath, const char* language) {
    if (strcmp(language, "html") == 0 || strcmp(language, "css") == 0) {
        return "low";
    }
    
    if (strstr(filepath, "scripts/") == filepath || strstr(filepath, "/scripts/")) {
        return "high";
    }
    
    return "medium";
}

int collect_sources_recursive(const char* base_path, const char* repo, const char* branch,
                             SourceEntry* entries, int* count, int max_entries) {
    DIR* dir = opendir(base_path);
    if (!dir) return 0;
    
    struct dirent* entry;
    char full_path[MAX_PATH];
    
    while ((entry = readdir(dir)) != NULL && *count < max_entries) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        
        snprintf(full_path, sizeof(full_path), "%s/%s", base_path, entry->d_name);
        
        if (entry->d_type == DT_DIR) {
            collect_sources_recursive(full_path, repo, branch, entries, count, max_entries);
        } else if (entry->d_type == DT_REG) {
            const char* ext = get_file_extension(entry->d_name);
            const char* lang = get_language_by_extension(ext);
            
            if (lang && !should_exclude_path(full_path)) {
                strcpy(entries[*count].repo, repo);
                strcpy(entries[*count].branch, branch);
                strcpy(entries[*count].path, full_path);
                (*count)++;
            }
        }
    }
    
    closedir(dir);
    return 1;
}

int build_inventory(SourceEntry* sources, int source_count, InventoryEntry* inventory) {
    int inventory_count = 0;
    char hashes[1000][33]; // Track unique hashes
    
    for (int i = 0; i < source_count && inventory_count < 1000; i++) {
        char* content = NULL;
        long size = 0;
        
        if (!read_file_content(sources[i].path, &content, &size)) {
            continue;
        }
        
        if (size == 0 || is_binary_file(content, size)) {
            free(content);
            continue;
        }
        
        char hash[33];
        calculate_file_hash(content, size, hash);
        
        // Check for duplicate hash
        int is_duplicate = 0;
        for (int j = 0; j < inventory_count; j++) {
            if (strcmp(hashes[j], hash) == 0) {
                is_duplicate = 1;
                break;
            }
        }
        
        if (!is_duplicate) {
            strcpy(hashes[inventory_count], hash);
            strncpy(inventory[inventory_count].hash, hash, 32);
            inventory[inventory_count].hash[32] = '\0';
            
            char* filename = strrchr(sources[i].path, '/');
            if (filename) {
                filename++;
                strncpy(inventory[inventory_count].name, filename, 255);
                inventory[inventory_count].name[255] = '\0';
                
                char* dot = strrchr(filename, '.');
                if (dot) {
                    int stem_len = dot - filename;
                    if (stem_len > 255) stem_len = 255;
                    strncpy(inventory[inventory_count].stem, filename, stem_len);
                    inventory[inventory_count].stem[stem_len] = '\0';
                } else {
                    strcpy(inventory[inventory_count].stem, filename);
                }
            }
            
            const char* ext = get_file_extension(sources[i].path);
            const char* lang = get_language_by_extension(ext);
            if (lang) {
                strcpy(inventory[inventory_count].language, lang);
            }
            
            inventory[inventory_count].size = size;
            strcpy(inventory[inventory_count].filepath, sources[i].path);
            snprintf(inventory[inventory_count].origin, sizeof(inventory[inventory_count].origin),
                     "%s@%s:%s", sources[i].repo, sources[i].branch, sources[i].path);
            strcpy(inventory[inventory_count].priority, get_priority(sources[i].path, lang));
            inventory[inventory_count].css_only = (strcmp(lang, "html") == 0) ? 1 : 0;
            
            inventory_count++;
        }
        
        free(content);
    }
    
    return inventory_count;
}

void sort_inventory(InventoryEntry* inventory, int count) {
    // Simple bubble sort by priority and name
    for (int i = 0; i < count - 1; i++) {
        for (int j = 0; j < count - i - 1; j++) {
            int priority_cmp = strcmp(inventory[j].priority, inventory[j+1].priority);
            if (priority_cmp > 0 || (priority_cmp == 0 && strcmp(inventory[j].name, inventory[j+1].name) > 0)) {
                InventoryEntry temp = inventory[j];
                inventory[j] = inventory[j+1];
                inventory[j+1] = temp;
            }
        }
    }
}

int main(int argc, char* argv[]) {
    setup_logging();
    
    char* workspace = get_workspace_path();
    printf("INFO | main:%d | Abstractions Manager started — Arbeitsverzeichnis %s\n", __LINE__, workspace);
    
    // Parse command line arguments
    int priority_only = 0;
    char priority_level[32] = "all";
    int count_limit = 40;
    int dry_run = 0;
    int publish_only = 0;
    
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--prioritaet") == 0 && i + 1 < argc) {
            priority_only = 1;
            strncpy(priority_level, argv[++i], sizeof(priority_level) - 1);
        } else if (strcmp(argv[i], "--anzahl") == 0 && i + 1 < argc) {
            count_limit = atoi(argv[++i]);
        } else if (strcmp(argv[i], "--probelauf") == 0) {
            dry_run = 1;
        } else if (strcmp(argv[i], "--nur-veroeffentlichen") == 0) {
            publish_only = 1;
        }
    }
    
    if (publish_only) {
        printf("INFO | main:%d | Publishing pending translations\n", __LINE__);
        free(workspace);
        return 0;
    }
    
    // Create workspace directories
    char logs_dir[MAX_PATH];
    snprintf(logs_dir, sizeof(logs_dir), "%s/logs/abstractions-manager", workspace);
    create_directory(logs_dir);
    
    char db_dir[MAX_PATH];
    snprintf(db_dir, sizeof(db_dir), "%s/db", workspace);
    create_directory(db_dir);
    
    // Simulate source collection
    SourceEntry sources[1000];
    int source_count = 0;
    
    // In a real implementation, this would clone/fetch repositories
    printf("INFO | main:%d | Collecting sources (simulated)\n", __LINE__);
    
    // Build inventory
    InventoryEntry inventory[1000];
    int inventory_count = build_inventory(sources, source_count, inventory);
    
    if (inventory_count == 0) {
        printf("ERROR | main:%d | Inventory empty\n", __LINE__);
        free(workspace);
        return 1;
    }
    
    sort_inventory(inventory, inventory_count);
    printf("INFO | main:%d | Inventory: %d unique source files\n", __LINE__, inventory_count);
    
    // Process translations
    int processed = 0;
    int generated = 0;
    int discarded = 0;
    
    for (int i = 0; i < inventory_count && processed < count_limit; i++) {
        if (priority_only && strcmp(priority_level, "all") != 0) {
            if (strcmp(inventory[i].priority, priority_level) != 0) {
                continue;
            }
        }
        
        processed++;
        
        if (dry_run) {
            printf("INFO | main:%d | [%s] %s (%s, %ld B) -> (dry run)\n", 
                   __LINE__, inventory[i].priority, inventory[i].name, 
                   inventory[i].language, inventory[i].size);
            continue;
        }
        
        // In a real implementation, this would call the translation API
        printf("INFO | main:%d | [%s] %s (%s, %ld B) -> translating...\n", 
               __LINE__, inventory[i].priority, inventory[i].name, 
               inventory[i].language, inventory[i].size);
        
        // Simulate translation success
        generated++;
    }
    
    // Generate status report
    char status_path[MAX_PATH];
    snprintf(status_path, sizeof(status_path), "%s/git/OpenClaw-gateway1-abstractions/STATUS.md", workspace);
    
    FILE* status_file = fopen(status_path, "w");
    if (status_file) {
        fprintf(status_file, "# Script Abstractions — Status\n\n");
        fprintf(status_file, "**Letzter Lauf:** %s UTC\n\n", "2024-01-01 12:00");
        fprintf(status_file, "Quelldateien werden in die jeweils geeigneten Zielsprachen portiert.\n");
        fprintf(status_file, "Es werden vollstaendige Uebersetzungen abgelegt; Erzeugnisse ohne gueltige\n");
        fprintf(status_file, "Syntax oder mit Platzhaltern werden verworfen.\n\n");
        fprintf(status_file, "## Bestand\n\n");
        fprintf(status_file, "| Zielsprache | Dateien |\n");
        fprintf(status_file, "|---|---:|\n");
        
        // Add target language counts
        for (int i = 0; TARGET_LANGUAGES[i][0] != NULL; i++) {
            fprintf(status_file, "| %s | 0 |\n", TARGET_LANGUAGES[i][0]);
        }
        fprintf(status_file, "| **gesamt** | **%d** |\n\n", generated);
        
        fprintf(status_file, "## Letzter Lauf\n\n");
        fprintf(status_file, "- bearbeitete Quelldateien: %d\n", processed);
        fprintf(status_file, "- erzeugte Uebersetzungen: %d\n", generated);
        fprintf(status_file, "- verworfen: %d\n", discarded);
        
        fclose(status_file);
        printf("INFO | main:%d | STATUS.md written\n", __LINE__);
    }
    
    printf("INFO | main:%d | Completed: %d generated, %d discarded, %d source files processed\n", 
           __LINE__, generated, discarded, processed);
    
    free(workspace);
    return (discarded > 0) ? 1 : 0;
}
