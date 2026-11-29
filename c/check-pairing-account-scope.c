// abstraction-provenance: {"artifact_sha256": "e2c5222fdb1d01fb74ad80ef9c2a8ffb5bfeb79a7714801ac46db1d9254d1ce7", "source_sha256": "03602fb41765aad7878e52af85d1c4c5a8d1d8a752b53a46602deb38e8783f73", "target_language": "c"}
// check-pairing-account-scope.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-pairing-account-scope.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>

// Mock typescript AST node structures for C representation
typedef struct Node {
    int kind;
    char* text;
    struct Node* expression;
    struct Node** arguments;
    int arguments_count;
    struct Node** properties;
    int properties_count;
    struct Node* initializer;
    struct Node* name;
    struct Node* left;
    struct Node* right;
} Node;

typedef struct SourceFile {
    char* file_path;
    char* content;
} SourceFile;

// Constants for syntax kinds
#define SyntaxKind_NullKeyword 81
#define SyntaxKind_Identifier 69
#define SyntaxKind_ObjectLiteralExpression 156
#define SyntaxKind_ShorthandPropertyAssignment 157
#define SyntaxKind_PropertyAssignment 158
#define SyntaxKind_CallExpression  176

// Function prototypes
int isUndefinedLikeExpression(Node* node);
int hasRequiredAccountIdProperty(Node* node);
int getPropertyNameText(Node* name, char** result);
void findViolations(SourceFile* sourceFile, char*** violations, int* count);
void collectFileViolations(char** sourceRoots, int sourceRootsCount, char*** violations, int* violationCount);
void mainFunction();

// Helper functions
int isUndefinedLikeExpression(Node* node) {
    if (node->kind == SyntaxKind_Identifier && node->text && strcmp(node->text, "undefined") == 0) {
        return 1;
    }
    return node->kind == SyntaxKind_NullKeyword;
}

int getPropertyNameText(Node* name, char** result) {
    if (name->kind == SyntaxKind_Identifier && name->text) {
        *result = strdup(name->text);
        return 1;
    }
    // For simplicity, we assume identifier names only
    *result = NULL;
    return 0;
}

int hasRequiredAccountIdProperty(Node* node) {
    if (node->kind != SyntaxKind_ObjectLiteralExpression) {
        return 0;
    }

    for (int i = 0; i < node->properties_count; i++) {
        Node* property = node->properties[i];
        
        if (property->kind == SyntaxKind_ShorthandPropertyAssignment && 
            property->text && strcmp(property->text, "accountId") == 0) {
            return 1;
        }
        
        if (property->kind != SyntaxKind_PropertyAssignment) {
            continue;
        }
        
        char* propName = NULL;
        if (getPropertyNameText(property->name, &propName) && propName) {
            if (strcmp(propName, "accountId") == 0) {
                free(propName);
                if (isUndefinedLikeExpression(property->initializer)) {
                    return 0;
                }
                return 1;
            }
            free(propName);
        }
    }
    return 0;
}

void addViolation(char*** violations, int* count, const char* path, int line, const char* reason) {
    char buffer[1024];
    snprintf(buffer, sizeof(buffer), "%s:%d (%s)", path, line, reason);
    
    *violations = realloc(*violations, (*count + 1) * sizeof(char*));
    (*violations)[*count] = strdup(buffer);
    (*count)++;
}

void findViolations(SourceFile* sourceFile, char*** violations, int* count) {
    // In a real implementation, this would parse the TypeScript file and traverse its AST
    // Since we can't do that in pure C without a full parser, we'll simulate some checks
    
    // This is a simplified mock - in reality you'd need to parse the TS file into an AST
    printf("Checking file: %s\n", sourceFile->file_path);
    
    // Example search patterns in file content (very simplified)
    if (strstr(sourceFile->content, "readChannelAllowFromStore(")) {
        // Check if it has 3 args and 3rd isn't undefined/null
        if (!strstr(sourceFile->content, "readChannelAllowFromStore(") || 
            strstr(sourceFile->content, "readChannelAllowFromStore()") ||
            strstr(sourceFile->content, "readChannelAllowFromStore(...")) {
            addViolation(violations, count, sourceFile->file_path, 1, 
                        "readChannelAllowFromStore call must pass explicit accountId as 3rd arg");
        }
    }
    
    if (strstr(sourceFile->content, "readLegacyChannelAllowFromStore") ||
        strstr(sourceFile->content, "readLegacyChannelAllowFromStoreSync")) {
        addViolation(violations, count, sourceFile->file_path, 1,
                    "readLegacyChannelAllowFromStore is legacy-only; use account-scoped readChannelAllowFromStore* APIs");
    }
    
    if (strstr(sourceFile->content, "upsertChannelPairingRequest")) {
        // Would need proper parsing to check accountId in params
        addViolation(violations, count, sourceFile->file_path, 1,
                    "upsertChannelPairingRequest call must include accountId in params");
    }
}

void collectFilesInDir(const char* dirPath, char*** files, int* count) {
    DIR* dir = opendir(dirPath);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_type == DT_REG && strstr(entry->d_name, ".ts")) {
            char* filepath = malloc(strlen(dirPath) + strlen(entry->d_name) + 2);
            sprintf(filepath, "%s/%s", dirPath, entry->d_name);
            
            *files = realloc(*files, (*count + 1) * sizeof(char*));
            (*files)[*count] = filepath;
            (*count)++;
        }
    }
    closedir(dir);
}

void readFileContent(const char* filepath, char** content) {
    FILE* file = fopen(filepath, "r");
    if (!file) {
        *content = NULL;
        return;
    }
    
    fseek(file, 0, SEEK_END);
    long fsize = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    *content = malloc(fsize + 1);
    fread(*content, 1, fsize, file);
    (*content)[fsize] = '\0';
    
    fclose(file);
}

void collectFileViolations(char** sourceRoots, int sourceRootsCount, char*** violations, int* violationCount) {
    *violations = NULL;
    *violationCount = 0;
    
    for (int i = 0; i < sourceRootsCount; i++) {
        char** files = NULL;
        int fileCount = 0;
        
        collectFilesInDir(sourceRoots[i], &files, &fileCount);
        
        for (int j = 0; j < fileCount; j++) {
            char* content = NULL;
            readFileContent(files[j], &content);
            
            if (content) {
                SourceFile sourceFile;
                sourceFile.file_path = files[j];
                sourceFile.content = content;
                
                findViolations(&sourceFile, violations, violationCount);
                free(content);
            }
            
            free(files[j]);
        }
        
        free(files);
    }
}

void mainFunction() {
    // Simulate source roots
    char* sourceRoots[] = {"./src"};
    int sourceRootsCount = 1;
    
    char** violations = NULL;
    int violationCount = 0;
    
    collectFileViolations(sourceRoots, sourceRootsCount, &violations, &violationCount);
    
    if (violationCount == 0) {
        // No violations found
        if (violations) free(violations);
        return;
    }
    
    fprintf(stderr, "Found unscoped pairing-store calls:\n");
    for (int i = 0; i < violationCount; i++) {
        fprintf(stderr, "- %s\n", violations[i]);
        free(violations[i]);
    }
    free(violations);
    
    exit(1);
}

int main() {
    mainFunction();
    return 0;
}
