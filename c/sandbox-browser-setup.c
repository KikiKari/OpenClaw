// abstraction-provenance: {"artifact_sha256": "c703e1454333a309370e31a0ef3fd35dfa90260085469cf531454391a6436f1c", "source_sha256": "6d4e147e945237ebfaf12074a7a6dc2a6d4af3b7c9b9331248f7400e2a23b4fc", "target_language": "c"}
// sandbox-browser-setup.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-browser-setup.sh
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define IMAGE_NAME "openclaw-sandbox-browser:bookworm-slim"

int main(void) {
    char *cmd = NULL;
    
    // Build Docker image
    cmd = malloc(256);
    if (cmd == NULL) {
        fprintf(stderr, "Memory allocation failed\n");
        return 1;
    }
    
    snprintf(cmd, sizeof(cmd), "docker build -t \"%s\" -f Dockerfile.sandbox-browser .", IMAGE_NAME);
    
    // Execute docker build command
    if (system(cmd) != 0) {
        fprintf(stderr, "Docker build failed\n");
        free(cmd);
        return 1;
    }
    
    free(cmd);
    
    // Print success message
    printf("Built %s\n", IMAGE_NAME);
    
    return 0;
}
