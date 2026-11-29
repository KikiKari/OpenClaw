// abstraction-provenance: {"artifact_sha256": "b63368d3d91116c3329257afee18c768fdf0a73e4ef3d12c5949d263bd6d338d", "source_sha256": "b77d7ac77e305afea60b0aa9579426471649732bc9d7cb3bce3f14575d0d0bb6", "target_language": "c"}
// check-no-raw-window-open.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-window-open.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <unistd.h>
#include <sys/stat.h>
#include <libgen.h>

// Simple set implementation for string paths
typedef struct {
    char** items;
    int count;
    int capacity;
} StringSet;

void initStringSet(StringSet* set) {
    set->items = malloc(10 * sizeof(char*));
    set->count = 0;
    set->capacity = 10;
}

void addToStringSet(StringSet* set, const char* item) {
    for (int i = 0; i < set->count; i++) {
        if (strcmp(set->items[i], item) == 0) {
            return;
        }
    }
    
    if (set->count >= set->capacity) {
        set->capacity *= 2;
        set->items = realloc(set->items, set->capacity * sizeof(char*));
    }
    
    set->items[set->count] = strdup(item);
    set->count++;
}

int isInStringSet(StringSet* set, const char* item) {
    for (int i = 0; i < set->count; i++) {
        if (strcmp(set->items[i], item) == 0) {
            return 1;
        }
    }
    return 0;
}

void freeStringSet(StringSet* set) {
    for (int i = 0; i < set->count; i++) {
        free(set->items[i]);
    }
    free(set->items);
}

// Utility functions
char* joinPaths(const char* path1, const char* path2) {
    int len1 = strlen(path1);
    int len2 = strlen(path2);
    char* result = malloc(len1 + len2 + 2);
    
    strcpy(result, path1);
    if (result[len1 - 1] != '/') {
        strcat(result, "/");
    }
    strcat(result, path2);
    
    return result;
}

char* getRelativePath(const char* base, const char* filepath) {
    // Simplified relative path calculation
    // In a real implementation, this would need more robust handling
    const char* prefix = "../";
    int prefixLen = strlen(prefix);
    int baseLen = strlen(base);
    int fileLen = strlen(filepath);
    
    if (strncmp(filepath, base, baseLen) == 0 && filepath[baseLen] == '/') {
        char* result = malloc(fileLen - baseLen);
        strcpy(result, filepath + baseLen + 1);
        return result;
    }
    
    char* result = malloc(prefixLen + fileLen + 1);
    strcpy(result, prefix);
    strcat(result, filepath);
    return result;
}

// File reading utilities
char* readFile(const char* filename) {
    FILE* file = fopen(filename, "rb");
    if (!file) {
        return NULL;
    }
    
    fseek(file, 0, SEEK_END);
    long length = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char* content = malloc(length + 1);
    fread(content, 1, length, file);
    content[length] = '\0';
    
    fclose(file);
    return content;
}

// Check if file has specific extension
int hasExtension(const char* filename, const char* extension) {
    const char* dot = strrchr(filename, '.');
    if (!dot) return 0;
    return strcmp(dot, extension) == 0;
}

// Collect TypeScript files recursively
void collectTypeScriptFiles(const char* dirpath, StringSet* files) {
    DIR* dir = opendir(dirpath);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        
        char* filepath = joinPaths(dirpath, entry->d_name);
        
        if (entry->d_type == DT_DIR) {
            collectTypeScriptFiles(filepath, files);
        } else if (hasExtension(entry->d_name, ".ts") || 
                   hasExtension(entry->d_name, ".tsx")) {
            // Skip test files unless they have specific suffixes
            if (strstr(entry->d_name, ".test.") == NULL || 
                strstr(entry->d_name, ".browser.test.") != NULL ||
                strstr(entry->d_name, ".node.test.") != NULL) {
                addToStringSet(files, filepath);
            }
        }
        
        free(filepath);
    }
    
    closedir(dir);
}

// Simple pattern matching for window.open calls
// This is a very basic implementation and would need proper parsing in production
int containsRawWindowOpen(const char* content) {
    // Look for patterns like "window.open(" or "globalThis.open("
    return (strstr(content, "window.open(") != NULL) || 
           (strstr(content, "globalThis.open(") != NULL);
}

// Find line numbers with raw window.open calls
// This is simplified - in reality you'd want to parse the AST
int* findRawWindowOpenLines(const char* content, int* lineCount) {
    *lineCount = 0;
    int* lines = malloc(100 * sizeof(int)); // Assume max 100 matches
    
    // Very basic line counting - just count occurrences per line
    int lineNum = 1;
    const char* ptr = content;
    
    while (*ptr) {
        if (strncmp(ptr, "window.open(", 12) == 0 || 
            strncmp(ptr, "globalThis.open(", 16) == 0) {
            lines[*lineCount] = lineNum;
            (*lineCount)++;
        }
        
        if (*ptr == '\n') {
            lineNum++;
        }
        ptr++;
    }
    
    return lines;
}

int main() {
    // Get current working directory as repo root approximation
    char cwd[1024];
    if (getcwd(cwd, sizeof(cwd)) == NULL) {
        perror("getcwd");
        return 1;
    }
    
    // Build paths
    char* uiSourceDir = joinPaths(joinPaths(cwd, "ui"), "src/ui");
    char* allowedCallsite = joinPaths(uiSourceDir, "open-external-url.ts");
    
    // Initialize allowed callsites set
    StringSet allowedCallsites;
    initStringSet(&allowedCallsites);
    addToStringSet(&allowedCallsites, allowedCallsite);
    
    // Collect files
    StringSet files;
    initStringSet(&files);
    collectTypeScriptFiles(uiSourceDir, &files);
    
    // Check for violations
    StringSet violations;
    initStringSet(&violations);
    
    for (int i = 0; i < files.count; i++) {
        const char* filePath = files.items[i];
        
        if (isInStringSet(&allowedCallsites, filePath)) {
            continue;
        }
        
        char* content = readFile(filePath);
        if (!content) {
            continue;
        }
        
        if (containsRawWindowOpen(content)) {
            int lineCount;
            int* lines = findRawWindowOpenLines(content, &lineCount);
            
            for (int j = 0; j < lineCount; j++) {
                char* relPath = getRelativePath(cwd, filePath);
                char violation[1024];
                snprintf(violation, sizeof(violation), "%s:%d", relPath, lines[j]);
                addToStringSet(&violations, violation);
                free(relPath);
            }
            
            free(lines);
        }
        
        free(content);
    }
    
    // Report violations
    if (violations.count > 0) {
        fprintf(stderr, "Found raw window.open usage outside safe helper:\n");
        for (int i = 0; i < violations.count; i++) {
            fprintf(stderr, "- %s\n", violations.items[i]);
        }
        fprintf(stderr, "Use openExternalUrlSafe(...) from ui/src/ui/open-external-url.ts instead.\n");
        
        freeStringSet(&allowedCallsites);
        freeStringSet(&files);
        freeStringSet(&violations);
        free(uiSourceDir);
        free(allowedCallsite);
        
        return 1;
    }
    
    // Cleanup
    freeStringSet(&allowedCallsites);
    freeStringSet(&files);
    freeStringSet(&violations);
    free(uiSourceDir);
    free(allowedCallsite);
    
    return 0;
}
