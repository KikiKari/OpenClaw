// abstraction-provenance: {"artifact_sha256": "c195ce51aad716b73e37f7e723535b1766913d6ea0ede9784f4fb9435d7f4d20", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "c"}
// ABSTRACTIONS_MANAGER.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/stat.h>

#define KANONISCHER_MANAGER "/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py"

int file_exists(const char *filename) {
    struct stat buffer;
    return (stat(filename, &buffer) == 0);
}

int main() {
    if (!file_exists(KANONISCHER_MANAGER)) {
        fprintf(stderr, "Kanonischer Abstractions Manager fehlt: %s\n", KANONISCHER_MANAGER);
        exit(EXIT_FAILURE);
    }
    
    execl("/usr/bin/python3", "python3", KANONISCHER_MANAGER, (char *)NULL);
    
    perror("Konnte kanonischen Abstractions Manager nicht starten");
    exit(EXIT_FAILURE);
}
