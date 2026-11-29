// abstraction-provenance: {"artifact_sha256": "3bc27fb772cc2ed979a8b7c30772f3aed03eea2ea19be44b7e34aed45179fb07", "source_sha256": "2a9ca592fdc915cfb281aa77dde9f07ffd3de83ce5abb8d87c77d46668d75dd6", "target_language": "c"}
// openclaw-maintenance.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// Function to execute a command and return its exit status
int run_command(const char* command) {
    printf("Executing: %s\n", command);
    return system(command);
}

// Function to execute a command for each agent in the list
void run_for_agents(const char* base_command) {
    const char* agents[] = {"main", "knecht", "docs", "ops-hub", "cron"};
    const int num_agents = sizeof(agents) / sizeof(agents[0]);
    
    char full_command[512];
    int i;
    
    for (i = 0; i < num_agents; i++) {
        snprintf(full_command, sizeof(full_command), "%s --agent \"%s\"", base_command, agents[i]);
        if (run_command(full_command) != 0) {
            fprintf(stderr, "Warning: Command failed for agent %s: %s\n", agents[i], full_command);
        }
    }
}

int main() {
    int result = 0;
    
    // === 1. Service-/Config-Drift ===
    result = run_command("openclaw doctor");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw doctor failed with exit code %d\n", result);
        return result;
    }
    
    // === 2. Plugin-Stage (aktive Varianten, NICHT plugins doctor) ===
    result = run_command("openclaw plugins registry --refresh");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw plugins registry --refresh failed with exit code %d\n", result);
        return result;
    }
    
    result = run_command("openclaw plugins update --all");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw plugins update --all failed with exit code %d\n", result);
        return result;
    }
    
    // === 3. Tasks ===
    result = run_command("openclaw tasks maintenance --apply");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw tasks maintenance --apply failed with exit code %d\n", result);
        return result;
    }
    
    // === 4. Sessions – alle Agents auf einmal ===
    result = run_command("openclaw sessions cleanup --enforce --all-agents");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw sessions cleanup --enforce --all-agents failed with exit code %d\n", result);
        return result;
    }
    
    // === 5. Memory – status/index decken alle Agents ab ===
    result = run_command("openclaw memory status --deep --fix");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw memory status --deep --fix failed with exit code %d\n", result);
        return result;
    }
    
    result = run_command("openclaw memory index --force");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw memory index --force failed with exit code %d\n", result);
        return result;
    }
    
    // === 6. Memory promote – MUSS pro Agent ===
    run_for_agents("openclaw memory promote --apply");
    
    // === 7. Secrets ===
    result = run_command("openclaw secrets reload");
    if (result != 0) {
        fprintf(stderr, "Error: openclaw secrets reload failed with exit code %d\n", result);
        return result;
    }
    
    printf("All maintenance tasks completed successfully.\n");
    return 0;
}
