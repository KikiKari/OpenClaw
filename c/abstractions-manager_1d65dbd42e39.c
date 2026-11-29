// abstraction-provenance: {"artifact_sha256": "82ce17253a9c233f92ee10d62920514fa4aff143edb7b72e0d6125cd34c908eb", "source_sha256": "76a9327ec4d8b7b9abcabfcbbbf89350cb4a3a4fdc0c949a0b343fe059dc87a8", "target_language": "c"}
// abstractions-manager.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway2:scripts/abstractions-manager.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char *argv[]) {
    // Setze Umgebungspfad für das auszuführende Skript
    char *script_path = "/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh";
    
    // Erstelle ein Array für die Argumente
    char *args[argc + 1];
    args[0] = script_path;
    
    // Kopiere die übergebenen Argumente
    for (int i = 1; i < argc; i++) {
        args[i] = argv[i];
    }
    args[argc] = NULL;
    
    // Führe das Skript aus (ersetzt den aktuellen Prozess)
    execv(script_path, args);
    
    // Wenn execv fehlschlägt, gib eine Fehlermeldung aus
    perror("Fehler beim Ausführen des Skripts");
    return 1;
}
