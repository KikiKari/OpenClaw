// abstraction-provenance: {"artifact_sha256": "5c65170fdfa827b453c249b3d75bf8c8c918b77a5ebe0c29c543d53c5e147ebb", "source_sha256": "c372bc97113533b0ca2400d318d3cd0e8cd55cea37f0cc563ab714990cc9efb6", "target_language": "c"}
// run_sync_agent.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:scripts/run_sync_agent.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

// Annahme: sync_agent Funktionalität wird über ein externes Python-Script aufgerufen,
// da die eigentliche Logik in Python bleibt. Dieses C-Programm dient als Wrapper,
// der Umgebungsvariablen setzt und das Python-Script ausführt.

int main(int argc, char *argv[]) {
    // Setze PYTHONPATH, um die Skripte zu finden
    setenv("PYTHONPATH", "/workspace/scripts:/workspace/skills/clawhub-git-sync-agent/scripts", 1);

    // Definiere die Pfade als Umgebungsvariablen für das Python-Skript
    setenv("CLAWHUB_DIR", "/workspace/skills", 1);
    setenv("GIT_DIR", "/workspace/git/skills", 1);
    setenv("STATE_FILE", "/workspace/db/sync_state.json", 1);

    // Stelle sicher, dass das Zielverzeichnis für den Zustand existiert
    struct stat st = {0};
    if (stat("/workspace/db", &st) == -1) {
        if (mkdir("/workspace/db", 0755) != 0) {
            fprintf(stderr, "Fehler: Kann /workspace/db nicht anlegen\n");
            return 1;
        }
    }

    // Rufe das eigentliche Python-Skript auf
    char *python_args[] = {
        "python3",
        "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py",
        NULL
    };

    execvp(python_args[0], python_args);

    // Falls execvp fehlschlägt
    fprintf(stderr, "Fehler: Konnte sync_agent.py nicht ausführen.\n");
    return 1;
}
