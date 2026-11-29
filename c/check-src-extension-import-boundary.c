// abstraction-provenance: {"artifact_sha256": "0f1a15ddd39f2e4124d1d5a82a7c39e420478e212cebc8fadf055550622a46d0", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "c"}
// check-src-extension-import-boundary.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <libgen.h>
#include <fnmatch.h>

// Mocking some JavaScript/TypeScript concepts in C
#define BUNDLED_PLUGIN_PATH_PREFIX "bundled-plugins"

typedef struct {
    char* file;
    int line;
    char* kind;
    char* specifier;
    char* resolvedPath;
    char* reason;
} InventoryEntry;

typedef struct {
    InventoryEntry* entries;
    int count;
    int capacity;
} Inventory;

// Function prototypes
void collectSrcExtensionImportBoundaryInventory(Inventory* inventory);
void formatInventoryHuman(Inventory* inventory);
int shouldSkipFile(const char* filePath);
int shouldParseSource(const char* source);
void scanImportBoundaryViolations(const char* sourceFile, const char* filePath, Inventory* inventory);
char* normalizeRepoPath(const char* repoRoot, const char* filePath);
char* resolveRepoSpecifier(const char* repoRoot, const char* specifier, const char* filePath);
char* classifyResolvedExtensionReason(const char* kind);
void writeLine(FILE* stream, const char* line);
void freeInventory(Inventory* inventory);

// Helper functions
char* concat_strings(const char* s1, const char* s2) {
    char* result = malloc(strlen(s1) + strlen(s2) + 1);
    strcpy(result, s1);
    strcat(result, s2);
    return result;
}

char* get_file_content(const char* filename) {
    FILE* file = fopen(filename, "r");
    if (!file) return NULL;
    
    fseek(file, 0, SEEK_END);
    long fsize = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char* content = malloc(fsize + 1);
    fread(content, 1, fsize, file);
    content[fsize] = '\0';
    fclose(file);
    
    return content;
}

void initInventory(Inventory* inventory) {
    inventory->entries = NULL;
    inventory->count = 0;
    inventory->capacity = 0;
}

void addEntry(Inventory* inventory, const char* file, int line, const char* kind, 
              const char* specifier, const char* resolvedPath, const char* reason) {
    if (inventory->count >= inventory->capacity) {
        inventory->capacity = inventory->capacity == 0 ? 10 : inventory->capacity * 2;
        inventory->entries = realloc(inventory->entries, inventory->capacity * sizeof(InventoryEntry));
    }
    
    InventoryEntry* entry = &inventory->entries[inventory->count];
    entry->file = strdup(file);
    entry->line = line;
    entry->kind = strdup(kind);
    entry->specifier = strdup(specifier);
    entry->resolvedPath = strdup(resolvedPath);
    entry->reason = strdup(reason);
    
    inventory->count++;
}

int compareEntries(const void* a, const void* b) {
    const InventoryEntry* left = (const InventoryEntry*)a;
    const InventoryEntry* right = (const InventoryEntry*)b;
    
    int file_cmp = strcmp(left->file, right->file);
    if (file_cmp != 0) return file_cmp;
    
    int line_cmp = left->line - right->line;
    if (line_cmp != 0) return line_cmp;
    
    int kind_cmp = strcmp(left->kind, right->kind);
    if (kind_cmp != 0) return kind_cmp;
    
    return strcmp(left->specifier, right->specifier);
}

char* classifyResolvedExtensionReason(const char* kind) {
    if (strcmp(kind, "export") == 0) {
        return strdup("re-exports bundled plugin file from src boundary");
    } else if (strcmp(kind, "dynamic-import") == 0) {
        return strdup("dynamically imports bundled plugin file from src boundary");
    } else {
        return strdup("imports bundled plugin file from src boundary");
    }
}

int shouldSkipFile(const char* filePath) {
    return (strstr(filePath, ".test.ts") != NULL) ||
           (strstr(filePath, ".test.tsx") != NULL) ||
           (strstr(filePath, ".e2e.test.ts") != NULL) ||
           (strstr(filePath, ".e2e.test.tsx") != NULL);
}

int shouldParseSource(const char* source) {
    return strstr(source, BUNDLED_PLUGIN_PATH_PREFIX) != NULL;
}

char* normalizeRepoPath(const char* repoRoot, const char* filePath) {
    // Simplified implementation - just return the file path as-is
    return strdup(filePath);
}

char* resolveRepoSpecifier(const char* repoRoot, const char* specifier, const char* filePath) {
    // Simplified implementation - check if specifier starts with bundled plugin prefix
    if (strncmp(specifier, BUNDLED_PLUGIN_PATH_PREFIX, strlen(BUNDLED_PLUGIN_PATH_PREFIX)) == 0) {
        return strdup(specifier);
    }
    return NULL;
}

void scanImportBoundaryViolations(const char* sourceFile, const char* filePath, Inventory* inventory) {
    char* content = get_file_content(filePath);
    if (!content) return;
    
    char* relativeFile = normalizeRepoPath("", filePath);
    
    // This is a simplified mock-up of scanning for module specifiers
    // In reality, you would need a proper TypeScript parser here
    if (strstr(content, BUNDLED_PLUGIN_PATH_PREFIX)) {
        char* resolvedPath = resolveRepoSpecifier("", BUNDLED_PLUGIN_PATH_PREFIX, filePath);
        if (resolvedPath) {
            char* reason = classifyResolvedExtensionReason("import");
            addEntry(inventory, relativeFile, 1, "import", BUNDLED_PLUGIN_PATH_PREFIX, resolvedPath, reason);
            free(reason);
            free(resolvedPath);
        }
    }
    
    free(relativeFile);
    free(content);
}

void collectSrcExtensionImportBoundaryInventory(Inventory* inventory) {
    initInventory(inventory);
    
    // Simulate collecting TypeScript files from roots
    // This is highly simplified and would need actual directory traversal in real implementation
    DIR* dir = opendir("src");
    if (dir) {
        struct dirent* entry;
        while ((entry = readdir(dir)) != NULL) {
            if (entry->d_type == DT_REG && strstr(entry->d_name, ".ts")) {
                char path[1024];
                snprintf(path, sizeof(path), "src/%s", entry->d_name);
                
                if (!shouldSkipFile(path)) {
                    scanImportBoundaryViolations(NULL, path, inventory);
                }
            }
        }
        closedir(dir);
    }
    
    // Sort entries
    qsort(inventory->entries, inventory->count, sizeof(InventoryEntry), compareEntries);
}

void formatInventoryHuman(Inventory* inventory) {
    if (inventory->count == 0) {
        printf("Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found.\n");
        return;
    }

    printf("Rule: production src/** must not import bundled plugin files\nSrc extension import boundary inventory:\n");
    
    char* activeFile = "";
    for (int i = 0; i < inventory->count; i++) {
        InventoryEntry* entry = &inventory->entries[i];
        
        if (strcmp(entry->file, activeFile) != 0) {
            activeFile = entry->file;
            printf("%s\n", activeFile);
        }
        
        printf("  - line %d [%s] %s\n", entry->line, entry->kind, entry->reason);
        printf("    specifier: %s\n", entry->specifier);
        printf("    resolved: %s\n", entry->resolvedPath);
    }
}

void writeLine(FILE* stream, const char* line) {
    fprintf(stream, "%s\n", line);
}

void freeInventory(Inventory* inventory) {
    for (int i = 0; i < inventory->count; i++) {
        free(inventory->entries[i].file);
        free(inventory->entries[i].kind);
        free(inventory->entries[i].specifier);
        free(inventory->entries[i].resolvedPath);
        free(inventory->entries[i].reason);
    }
    free(inventory->entries);
    inventory->entries = NULL;
    inventory->count = 0;
    inventory->capacity = 0;
}

int main(int argc, char* argv[]) {
    int json = 0;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--json") == 0) {
            json = 1;
        }
    }
    
    Inventory inventory;
    collectSrcExtensionImportBoundaryInventory(&inventory);
    
    if (json) {
        printf("[\n");
        for (int i = 0; i < inventory.count; i++) {
            InventoryEntry* entry = &inventory.entries[i];
            printf("  {\n");
            printf("    \"file\": \"%s\",\n", entry->file);
            printf("    \"line\": %d,\n", entry->line);
            printf("    \"kind\": \"%s\",\n", entry->kind);
            printf("    \"specifier\": \"%s\",\n", entry->specifier);
            printf("    \"resolvedPath\": \"%s\",\n", entry->resolvedPath);
            printf("    \"reason\": \"%s\"\n", entry->reason);
            printf("  }%s\n", (i < inventory.count - 1) ? "," : "");
        }
        printf("]\n");
    } else {
        formatInventoryHuman(&inventory);
        if (inventory.count == 0) {
            printf("Boundary is clean.\n");
        } else {
            printf("Boundary has violations.\n");
        }
    }
    
    int result = (inventory.count == 0) ? 0 : 1;
    freeInventory(&inventory);
    return result;
}
