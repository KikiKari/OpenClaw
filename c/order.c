// abstraction-provenance: {"artifact_sha256": "2e1800a2b00b5551ab556aab0533aef091f98dd7ec80352233742f0140ed58cb", "source_sha256": "35076a5fe68683dcad28e14e21a10a4541844cfd8db1b67abfe35c6d94bf126b", "target_language": "c"}
// order.go — portiert nach c
// Quelle: go, Manager: order.go
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>

typedef struct {
    char *path;
    char *rel;
} orderedFile;

int compareOrderedFiles(const void *a, const void *b) {
    const orderedFile *fa = (const orderedFile *)a;
    const orderedFile *fb = (const orderedFile *)b;
    return strcmp(fa->rel, fb->rel);
}

char* getAbsolutePath(const char *file, const char *docsRoot) {
    size_t len = strlen(file);
    char *abs = malloc(len + 1);
    if (!abs) return NULL;
    
    abs[0] = '\0';
    
    // Check if file is absolute
    if (file[0] == '/') {
        strcpy(abs, file);
        return abs;
    }
    
    // Simple implementation: assume docsRoot exists and append
    size_t rootLen = strlen(docsRoot);
    char *temp = malloc(len + rootLen + 2);
    if (!temp) {
        free(abs);
        return NULL;
    }
    
    strcpy(temp, docsRoot);
    strcat(temp, "/");
    strcat(temp, file);
    
    // In a real scenario, we would use realpath or stat to verify existence
    // Here we just construct the path as Go does for relative paths
    free(abs);
    return temp;
}

char* getRelativePath(const char *abs, const char *docsRoot) {
    size_t absLen = strlen(abs);
    size_t rootLen = strlen(docsRoot);
    
    // Check if abs starts with docsRoot + "/"
    if (absLen < rootLen + 1 || strncmp(abs, docsRoot, rootLen) != 0) {
        // If not relative to docsRoot, return the absolute path as fallback
        return strdup(abs);
    }
    
    char *rel = malloc(absLen - rootLen - 1);
    if (!rel) return NULL;
    
    strcpy(rel, abs + rootLen + 1);
    return rel;
}

int main(int argc, char *argv[]) {
    if (argc < 3) {
        fprintf(stderr, "Usage: %s <docsRoot> <file1> [file2] ...\n", argv[0]);
        return 1;
    }
    
    const char *docsRoot = argv[1];
    int fileCount = argc - 2;
    char **files = malloc(fileCount * sizeof(char *));
    if (!files) {
        fprintf(stderr, "Memory allocation failed\n");
        return 1;
    }
    
    for (int i = 0; i < fileCount; i++) {
        files[i] = argv[2 + i];
    }
    
    orderedFile *entries = malloc(fileCount * sizeof(orderedFile));
    if (!entries) {
        fprintf(stderr, "Memory allocation failed\n");
        free(files);
        return 1;
    }
    
    for (int i = 0; i < fileCount; i++) {
        char *absPath = getAbsolutePath(files[i], docsRoot);
        if (!absPath) {
            fprintf(stderr, "Error getting absolute path for %s\n", files[i]);
            free(entries);
            free(files);
            return 1;
        }
        
        char *relPath = getRelativePath(absPath, docsRoot);
        if (!relPath) {
            fprintf(stderr, "Error getting relative path for %s\n", files[i]);
            free(absPath);
            free(entries);
            free(files);
            return 1;
        }
        
        entries[i].path = absPath;
        entries[i].rel = relPath;
    }
    
    // Sort entries based on relative path
    qsort(entries, fileCount, sizeof(orderedFile), compareOrderedFiles);
    
    char **result = malloc(fileCount * sizeof(char *));
    if (!result) {
        fprintf(stderr, "Memory allocation failed\n");
        free(entries);
        free(files);
        return 1;
    }
    
    for (int i = 0; i < fileCount; i++) {
        result[i] = entries[i].path;
    }
    
    // Output results
    for (int i = 0; i < fileCount; i++) {
        printf("%s\n", result[i]);
    }
    
    // Cleanup
    for (int i = 0; i < fileCount; i++) {
        free(entries[i].path);
        free(entries[i].rel);
    }
    free(entries);
    free(files);
    free(result);
    
    return 0;
}
