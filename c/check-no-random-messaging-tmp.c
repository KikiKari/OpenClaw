// abstraction-provenance: {"artifact_sha256": "919f988b92ec84e733c6e9c0c85925a37fe145a9ae5bf11008965b9755e0720c", "source_sha256": "290dec5062f0c8675bc7304f9c93475a3e9667ed53e93894c5bc66f40e5ae5df", "target_language": "c"}
// check-no-random-messaging-tmp.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-random-messaging-tmp.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <libgen.h>

#define MAX_PATH 4096
#define MAX_LINES 10000

// Simulated constants - these would need to be defined based on your project structure
const char* messagingTmpdirGuardSourceRoots[] = {
    "src/channels",
    "src/infra/outbound",
    "src/line",
    "src/media",
    "src/media-understanding",
    "extensions",
    NULL
};

const char* allowedRelativePaths[] = {
    "feishu/src/dedup.ts", // This is a placeholder - actual path resolution needed
    NULL
};

typedef struct {
    char** lines;
    int count;
} CallLines;

// Function prototypes
int isAllowedPath(const char* path);
int containsTmpdirUsage(const char* content);
CallLines findMessagingTmpdirCallLines(const char* content, const char* fileName);
void printViolation(const char* filePath, const CallLines* calls);
int shouldSkipFile(const char* relativePath);
void scanDirectory(const char* basePath, const char* sourceRoot);
char* readFile(const char* filePath);
char* getRelativePath(const char* fullPath, const char* basePath);

int main() {
    printf("Checking for os.tmpdir()/tmpdir() usage in messaging/channel runtime sources:\n");
    
    // Scan each source root directory
    for (int i = 0; messagingTmpdirGuardSourceRoots[i] != NULL; i++) {
        scanDirectory(messagingTmpdirGuardSourceRoots[i], messagingTmpdirGuardSourceRoots[i]);
    }
    
    printf("Use resolvePreferredOpenClawTmpDir() or plugin-sdk temp helpers instead of host tmp defaults.\n");
    return 0;
}

void scanDirectory(const char* basePath, const char* sourceRoot) {
    DIR* dir = opendir(basePath);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        
        char fullPath[MAX_PATH];
        snprintf(fullPath, sizeof(fullPath), "%s/%s", basePath, entry->d_name);
        
        struct stat statbuf;
        if (stat(fullPath, &statbuf) == 0) {
            if (S_ISDIR(statbuf.st_mode)) {
                scanDirectory(fullPath, sourceRoot);
            } else if (strstr(entry->d_name, ".ts") || strstr(entry->d_name, ".js")) {
                char* relativePath = getRelativePath(fullPath, sourceRoot);
                if (!shouldSkipFile(relativePath)) {
                    char* content = readFile(fullPath);
                    if (content) {
                        CallLines calls = findMessagingTmpdirCallLines(content, entry->d_name);
                        if (calls.count > 0) {
                            printViolation(fullPath, &calls);
                        }
                        free(content);
                    }
                    free(relativePath);
                }
            }
        }
    }
    closedir(dir);
}

CallLines findMessagingTmpdirCallLines(const char* content, const char* fileName) {
    CallLines result = {NULL, 0};
    
    // Simple pattern matching for tmpdir usage
    // In a real implementation, you'd parse TypeScript/JavaScript properly
    if (strstr(content, "tmpdir()") || strstr(content, "os.tmpdir()")) {
        // For simplicity, we're just indicating there are violations
        // A full implementation would track line numbers
        result.lines = malloc(sizeof(char*));
        result.lines[0] = strdup("tmpdir usage found");
        result.count = 1;
    }
    
    return result;
}

int containsTmpdirUsage(const char* content) {
    return (strstr(content, "tmpdir()") != NULL) || 
           (strstr(content, "os.tmpdir()") != NULL);
}

int shouldSkipFile(const char* relativePath) {
    for (int i = 0; allowedRelativePaths[i] != NULL; i++) {
        if (strcmp(relativePath, allowedRelativePaths[i]) == 0) {
            return 1;
        }
    }
    return 0;
}

int isAllowedPath(const char* path) {
    for (int i = 0; allowedRelativePaths[i] != NULL; i++) {
        if (strstr(path, allowedRelativePaths[i])) {
            return 1;
        }
    }
    return 0;
}

void printViolation(const char* filePath, const CallLines* calls) {
    printf("Found os.tmpdir()/tmpdir() usage in %s\n", filePath);
    for (int i = 0; i < calls->count; i++) {
        printf("  Line: %s\n", calls->lines[i]);
    }
}

char* readFile(const char* filePath) {
    FILE* file = fopen(filePath, "r");
    if (!file) return NULL;
    
    fseek(file, 0, SEEK_END);
    long fileSize = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char* buffer = malloc(fileSize + 1);
    if (!buffer) {
        fclose(file);
        return NULL;
    }
    
    fread(buffer, 1, fileSize, file);
    buffer[fileSize] = '\0';
    fclose(file);
    
    return buffer;
}

char* getRelativePath(const char* fullPath, const char* basePath) {
    // Simplified relative path calculation
    size_t baseLen = strlen(basePath);
    size_t fullLen = strlen(fullPath);
    
    if (fullLen <= baseLen || strncmp(fullPath, basePath, baseLen) != 0) {
        return strdup(fullPath);
    }
    
    // Skip the base path and any leading slashes
    const char* relPart = fullPath + baseLen;
    while (*relPart == '/') relPart++;
    
    return strdup(relPart);
}
