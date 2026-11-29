// abstraction-provenance: {"artifact_sha256": "8eb823ad0329da780ea70b46723d00799762dbe8987831ff5ff44799dd200e4c", "source_sha256": "a77f5c2629fe7fafac268cfbf2f0b3e77a194322aee8f9c06967eb6c33db043e", "target_language": "c"}
// openclaw-maintenance.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway2:scripts/openclaw-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define OPENCLAW_CMD "openclaw"

int main() {
    char *openclaw_bin = getenv("OPENCLAW_BIN");
    if (openclaw_bin == NULL) {
        openclaw_bin = malloc(strlen(getenv("HOME")) + strlen("/.local/bin/openclaw") + 1);
        strcpy(openclaw_bin, getenv("HOME"));
        strcat(openclaw_bin, "/.local/bin/openclaw");
    }

    if (access(openclaw_bin, X_OK) != 0) {
        fprintf(stderr, "ERROR: OpenClaw binary not found: %s\n", openclaw_bin);
        return 1;
    }

    printf("Using OpenClaw: ");
    if (system(strcat(openclaw_bin, " --version")) != 0) {
        fprintf(stderr, "Failed to get version\n");
        return 1;
    }

    // === 1. Service-/Config-Drift ===
    if (system(strcat(openclaw_bin, " doctor")) != 0) {
        fprintf(stderr, "Doctor command failed\n");
        return 1;
    }

    // === 2. Plugin-Stage (Registry refresh only; updates are explicit/manual) ===
    if (system(strcat(openclaw_bin, " plugins registry --refresh")) != 0) {
        fprintf(stderr, "Plugin registry refresh failed\n");
        return 1;
    }

    char *run_plugin_update = getenv("RUN_PLUGIN_UPDATE");
    if (run_plugin_update && strcmp(run_plugin_update, "1") == 0) {
        if (system(strcat(openclaw_bin, " plugins update --all")) != 0) {
            fprintf(stderr, "Plugin update failed\n");
            return 1;
        }
    } else {
        printf("Skipping plugin update. Run with RUN_PLUGIN_UPDATE=1 to enable.\n");
    }

    // === 3. Tasks ===
    if (system(strcat(openclaw_bin, " tasks maintenance --apply")) != 0) {
        fprintf(stderr, "Tasks maintenance failed\n");
        return 1;
    }

    // === 4. Sessions – alle Agents auf einmal ===
    if (system(strcat(openclaw_bin, " sessions cleanup --enforce --all-agents")) != 0) {
        fprintf(stderr, "Sessions cleanup failed\n");
        return 1;
    }

    // === 5. Memory – status/index decken alle Agents ab ===
    if (system(strcat(openclaw_bin, " memory status --deep --fix")) != 0) {
        fprintf(stderr, "Memory status failed\n");
        return 1;
    }

    if (system(strcat(openclaw_bin, " memory index --force")) != 0) {
        fprintf(stderr, "Memory index failed\n");
        return 1;
    }

    // === 6. Memory promote – MUSS pro Agent ===
    const char *agents[] = {"main", "knecht", "docs", "ops-hub", "cron"};
    for (int i = 0; i < 5; i++) {
        char cmd[256];
        snprintf(cmd, sizeof(cmd), "%s memory promote --apply --agent %s", openclaw_bin, agents[i]);
        if (system(cmd) != 0) {
            fprintf(stderr, "Memory promote for agent %s failed\n", agents[i]);
            return 1;
        }
    }

    // === 7. Secrets ===
    if (system(strcat(openclaw_bin, " secrets reload")) != 0) {
        fprintf(stderr, "Secrets reload failed\n");
        return 1;
    }

    return 0;
}
