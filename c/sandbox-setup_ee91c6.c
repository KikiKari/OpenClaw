// abstraction-provenance: {"artifact_sha256": "a0e2f759c9e0e0c2e085e9f811c33049c04fcde6bc64f5fbd707ee1dae800c2c", "source_sha256": "ee91c6d59c97c113be329cbf6d85d5b60f185a132a531636ae9e2b7b5200119a", "target_language": "c"}
// sandbox-setup.sh — portiert nach c
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-setup.sh
// Erzeugt: 2026-12-17 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>

#define IMAGE_NAME "openclaw-sandbox:bookworm-slim"

int main(void) {
    const char *docker_build_cmd = "docker build -t \"" IMAGE_NAME "\" -f Dockerfile.sandbox .";
    
    int result = system(docker_build_cmd);
    if (result != 0) {
        fprintf(stderr, "Error: docker build failed\n");
        return 1;
    }
    
    printf("Built %s\n", IMAGE_NAME);
    
    return 0;
}
