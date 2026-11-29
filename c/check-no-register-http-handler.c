// abstraction-provenance: {"artifact_sha256": "dfd979d2cc59ccd45beda54b33cefdf6980b10cfef38a0705fc24e5473c118a3", "source_sha256": "a01dcf18c06d5aeb081cedf0088a13b316c08622615e4de86febe2deaee2596d", "target_language": "c"}
// check-no-register-http-handler.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-register-http-handler.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>

// Simple implementation of TypeScript AST traversal in C
// This is a minimal representation for the specific use case

typedef struct {
    char* text;
    int line;
} CallExpression;

// Mock TypeScript AST node types
typedef enum {
    NODE_EXPRESSION,
    NODE_PROPERTY_ACCESS,
    NODE_CALL_EXPRESSION
} NodeType;

typedef struct {
    NodeType type;
    char* text;
    int line;
} ASTNode;

// Function to check if a call expression is deprecated registerHttpHandler
int isDeprecatedRegisterHttpHandlerCall(ASTNode* expression) {
    if (expression->type == NODE_PROPERTY_ACCESS) {
        // Check if the property name is "registerHttpHandler"
        if (strstr(expression->text, "registerHttpHandler")) {
            return 1;
        }
    }
    return 0;
}

// Collect lines with deprecated registerHttpHandler calls
CallExpression* findDeprecatedRegisterHttpHandlerLines(const char* content, const char* fileName, int* count) {
    // This is a simplified implementation that searches for the pattern directly
    // In a real implementation, you would parse the AST
    
    CallExpression* results = malloc(sizeof(CallExpression) * 100); // Arbitrary limit
    *count = 0;
    
    // Search for registerHttpHandler calls in the content
    const char* pattern = "registerHttpHandler(";
    const char* pos = content;
    int line = 1;
    
    while ((pos = strstr(pos, pattern)) != NULL) {
        // Count lines up to this position
        const char* lineStart = content;
        int currentLine = 1;
        
        while (lineStart < pos) {
            if (*lineStart == '\n') {
                currentLine++;
            }
            lineStart++;
        }
        
        // Add to results
        results[*count].text = strdup("registerHttpHandler");
        results[*count].line = currentLine;
        (*count)++;
        
        pos += strlen(pattern);
    }
    
    return results;
}

// Check if a file exists
int fileExists(const char* filename) {
    struct stat buffer;
    return (stat(filename, &buffer) == 0);
}

// Recursively search directories for .ts files
void searchDirectory(const char* dirPath, const char* sourceRoots[], int sourceRootsCount) {
    DIR* dir = opendir(dirPath);
    if (dir == NULL) {
        return;
    }
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        
        char fullPath[1024];
        snprintf(fullPath, sizeof(fullPath), "%s/%s", dirPath, entry->d_name);
        
        struct stat statbuf;
        if (stat(fullPath, &statbuf) == 0) {
            if (S_ISDIR(statbuf.st_mode)) {
                // Recursively search subdirectories
                searchDirectory(fullPath, sourceRoots, sourceRootsCount);
            } else if (strstr(entry->d_name, ".ts") != NULL) {
                // Process .ts file
                FILE* file = fopen(fullPath, "r");
                if (file != NULL) {
                    fseek(file, 0, SEEK_END);
                    long fileSize = ftell(file);
                    fseek(file, 0, SEEK_SET);
                    
                    char* content = malloc(fileSize + 1);
                    fread(content, 1, fileSize, file);
                    content[fileSize] = '\0';
                    
                    int count;
                    CallExpression* calls = findDeprecatedRegisterHttpHandlerLines(content, entry->d_name, &count);
                    
                    if (count > 0) {
                        printf("Found deprecated plugin API call registerHttpHandler(...) in %s:\n", fullPath);
                        for (int i = 0; i < count; i++) {
                            printf("  Line %d: %s\n", calls[i].line, calls[i].text);
                        }
                        printf("Use registerHttpRoute({ path, auth, match, handler }) and registerPluginHttpRoute for dynamic webhook paths.\n");
                    }
                    
                    free(content);
                    fclose(file);
                }
            }
        }
    }
    
    closedir(dir);
}

int main(int argc, char* argv[]) {
    const char* sourceRoots[] = {"src", "extensions"};
    int sourceRootsCount = 2;
    
    printf("Found deprecated plugin API call registerHttpHandler(...):\n");
    
    // Search each source root directory
    for (int i = 0; i < sourceRootsCount; i++) {
        if (fileExists(sourceRoots[i])) {
            searchDirectory(sourceRoots[i], sourceRoots, sourceRootsCount);
        }
    }
    
    return 0;
}
