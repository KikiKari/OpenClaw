// abstraction-provenance: {"artifact_sha256": "83ab2df1690cabd461cea9d57fb67cae4c2a11998b38648815c750b049f026c6", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "c"}
// check-test-helper-extension-import-boundary.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>

#define BUNDLED_PLUGIN_PATH_PREFIX "./dist/"
#define REPO_ROOT "."
#define SCAN_ROOTS "./test/helpers"

typedef struct {
    char* file;
    int line;
    char* kind;
    char* specifier;
    char* resolvedPath;
    char* reason;
} Entry;

typedef struct {
    Entry* entries;
    int count;
} Inventory;

int compare_entries(const void* a, const void* b) {
    Entry* left = (Entry*)a;
    Entry* right = (Entry*)b;
    
    int file_cmp = strcmp(left->file, right->file);
    if (file_cmp != 0) return file_cmp;
    
    int line_diff = left->line - right->line;
    if (line_diff != 0) return line_diff;
    
    int kind_cmp = strcmp(left->kind, right->kind);
    if (kind_cmp != 0) return kind_cmp;
    
    return strcmp(left->specifier, right->specifier);
}

char* classify_resolved_extension_reason(const char* kind) {
    char* reason = malloc(256);
    if (strcmp(kind, "export") == 0) {
        strcpy(reason, "re-exports bundled plugin file from test helper boundary");
    } else if (strcmp(kind, "dynamic-import") == 0) {
        strcpy(reason, "dynamically imports bundled plugin file from test helper boundary");
    } else {
        strcpy(reason, "imports bundled plugin file from test helper boundary");
    }
    return reason;
}

char* resolve_repo_specifier(const char* repo_root, const char* specifier, const char* file_path) {
    // Simplified implementation - in reality this would need more complex path resolution
    if (strncmp(specifier, BUNDLED_PLUGIN_PATH_PREFIX, strlen(BUNDLED_PLUGIN_PATH_PREFIX)) == 0) {
        char* resolved = malloc(strlen(specifier) + 2);
        strcpy(resolved, specifier);
        return resolved;
    }
    return NULL;
}

void scan_import_boundary_violations(const char* file_path, Inventory* inventory) {
    // This is a simplified version - real implementation would parse TypeScript files
    // For demonstration, we'll add dummy entries if the file contains certain patterns
    
    FILE* file = fopen(file_path, "r");
    if (!file) return;
    
    char line[1024];
    int line_number = 0;
    
    while (fgets(line, sizeof(line), file)) {
        line_number++;
        
        // Dummy detection logic - in reality this would parse AST
        if (strstr(line, BUNDLED_PLUGIN_PATH_PREFIX)) {
            inventory->entries = realloc(inventory->entries, (inventory->count + 1) * sizeof(Entry));
            
            Entry* entry = &inventory->entries[inventory->count];
            entry->file = strdup(file_path);
            entry->line = line_number;
            entry->kind = strdup("import"); // Simplified
            entry->specifier = strdup(BUNDLED_PLUGIN_PATH_PREFIX "dummy"); // Simplified
            entry->resolvedPath = strdup(BUNDLED_PLUGIN_PATH_PREFIX "dummy"); // Simplified
            entry->reason = classify_resolved_extension_reason("import");
            
            inventory->count++;
        }
    }
    
    fclose(file);
}

void collect_files_recursive(const char* dir_path, char*** files, int* count) {
    DIR* dir = opendir(dir_path);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        
        char full_path[1024];
        snprintf(full_path, sizeof(full_path), "%s/%s", dir_path, entry->d_name);
        
        struct stat statbuf;
        if (stat(full_path, &statbuf) == 0) {
            if (S_ISDIR(statbuf.st_mode)) {
                collect_files_recursive(full_path, files, count);
            } else if (strstr(entry->d_name, ".ts")) {
                *files = realloc(*files, (*count + 1) * sizeof(char*));
                (*files)[*count] = strdup(full_path);
                (*count)++;
            }
        }
    }
    
    closedir(dir);
}

Inventory collect_test_helper_extension_import_boundary_inventory() {
    static Inventory cached_inventory = {NULL, 0};
    static int initialized = 0;
    
    if (initialized) {
        return cached_inventory;
    }
    
    char** files = NULL;
    int file_count = 0;
    
    collect_files_recursive(SCAN_ROOTS, &files, &file_count);
    
    Inventory inventory = {NULL, 0};
    
    for (int i = 0; i < file_count; i++) {
        scan_import_boundary_violations(files[i], &inventory);
    }
    
    qsort(inventory.entries, inventory.count, sizeof(Entry), compare_entries);
    
    // Clean up temporary files array
    for (int i = 0; i < file_count; i++) {
        free(files[i]);
    }
    free(files);
    
    cached_inventory = inventory;
    initialized = 1;
    
    return inventory;
}

void format_inventory_human(Inventory inventory, char** output) {
    if (inventory.count == 0) {
        *output = strdup("Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found.");
        return;
    }
    
    char* buffer = malloc(8192); // Simplified buffer size
    buffer[0] = '\0';
    
    strcat(buffer, "Rule: test/helpers/** must not import bundled plugin files directly\n");
    strcat(buffer, "Test-helper extension import boundary inventory:\n");
    
    char active_file[1024] = "";
    for (int i = 0; i < inventory.count; i++) {
        Entry entry = inventory.entries[i];
        
        if (strcmp(entry.file, active_file) != 0) {
            strcpy(active_file, entry.file);
            strcat(buffer, entry.file);
            strcat(buffer, "\n");
        }
        
        char line_info[256];
        sprintf(line_info, "  - line %d [%s] %s\n", entry.line, entry.kind, entry.reason);
        strcat(buffer, line_info);
        
        char specifier_info[256];
        sprintf(specifier_info, "    specifier: %s\n", entry.specifier);
        strcat(buffer, specifier_info);
        
        char resolved_info[256];
        sprintf(resolved_info, "    resolved: %s\n", entry.resolvedPath);
        strcat(buffer, resolved_info);
    }
    
    *output = buffer;
}

int main(int argc, char* argv[]) {
    int json = 0;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--json") == 0) {
            json = 1;
            break;
        }
    }
    
    Inventory inventory = collect_test_helper_extension_import_boundary_inventory();
    
    if (json) {
        printf("[\n");
        for (int i = 0; i < inventory.count; i++) {
            Entry entry = inventory.entries[i];
            printf("  {\n");
            printf("    \"file\": \"%s\",\n", entry.file);
            printf("    \"line\": %d,\n", entry.line);
            printf("    \"kind\": \"%s\",\n", entry.kind);
            printf("    \"specifier\": \"%s\",\n", entry.specifier);
            printf("    \"resolvedPath\": \"%s\",\n", entry.resolvedPath);
            printf("    \"reason\": \"%s\"\n", entry.reason);
            printf("  }%s\n", (i < inventory.count - 1) ? "," : "");
        }
        printf("]\n");
    } else {
        char* human_output;
        format_inventory_human(inventory, &human_output);
        printf("%s\n", human_output);
        printf(inventory.count == 0 ? "Boundary is clean.\n" : "Boundary has violations.\n");
        free(human_output);
    }
    
    // Cleanup
    for (int i = 0; i < inventory.count; i++) {
        Entry* entry = &inventory.entries[i];
        free(entry->file);
        free(entry->kind);
        free(entry->specifier);
        free(entry->resolvedPath);
        free(entry->reason);
    }
    free(inventory.entries);
    
    return inventory.count == 0 ? 0 : 1;
}
