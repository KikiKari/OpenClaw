// abstraction-provenance: {"artifact_sha256": "3b72e865f68fcca2a9aac4266e0ccf12c1a2bb3a34e6b91ad56df39a7b429c98", "source_sha256": "0d861748edb257fc44db6425a576fa977cd0d18c0ffb8eefa390f0b87a3116c8", "target_language": "c"}
// pplx-status.sh — portiert nach c
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-status.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>

#define MAX_PATH 4096
#define MAX_LINE 8192

int file_exists(const char *path) {
    struct stat buffer;
    return (stat(path, &buffer) == 0);
}

void print_json_file(const char *path) {
    FILE *file = fopen(path, "r");
    if (!file) {
        perror("Error opening JSON file");
        return;
    }

    int ch;
    while ((ch = fgetc(file)) != EOF) {
        putchar(ch);
    }
    fclose(file);
    printf("\n");
}

void print_recent_auth_lines(const char *log_path) {
    FILE *file = fopen(log_path, "r");
    if (!file) {
        // If file doesn't exist or can't be opened, silently continue
        return;
    }

    // Store up to 6 matching lines
    char **lines = malloc(6 * sizeof(char*));
    for (int i = 0; i < 6; i++) {
        lines[i] = malloc(MAX_LINE * sizeof(char));
        lines[i][0] = '\0';
    }
    
    int count = 0;
    char line[MAX_LINE];
    
    // Read all lines and keep only the last 6 matching ones
    while (fgets(line, sizeof(line), file)) {
        // Check if line contains any of our search patterns (case insensitive)
        if (strstr(line, "Authenticated as user") ||
            strstr(line, "Account tier") ||
            strstr(line, "Injected") || 
            (strstr(line, "cookies") && strstr(line, "Injected")) ||
            strstr(line, "Reinit requested") ||
            strstr(line, "not-logged-in")) {
            
            // Shift older lines up
            for (int i = 0; i < 5; i++) {
                strcpy(lines[i], lines[i+1]);
            }
            // Add new line at the end
            strncpy(lines[5], line, MAX_LINE-1);
            lines[5][MAX_LINE-1] = '\0';
            if (count < 6) count++;
        }
    }
    
    fclose(file);
    
    printf("--- recent auth lines ---\n");
    // Print the stored lines (skip empty ones)
    for (int i = 6-count; i < 6; i++) {
        if (strlen(lines[i]) > 0) {
            printf("%s", lines[i]);
        }
    }
    
    // Free memory
    for (int i = 0; i < 6; i++) {
        free(lines[i]);
    }
    free(lines);
}

int main() {
    char *config_dir = getenv("PERPLEXITY_CONFIG_DIR");
    char *profile = getenv("PERPLEXITY_PROFILE");
    
    char base_path[MAX_PATH];
    char status_path[MAX_PATH];
    char log_path[MAX_PATH];
    
    // Set default config directory if not set
    if (!config_dir) {
        snprintf(base_path, sizeof(base_path), "%s/.perplexity-mcp", getenv("HOME"));
    } else {
        strncpy(base_path, config_dir, sizeof(base_path) - 1);
        base_path[sizeof(base_path) - 1] = '\0';
    }
    
    // Set default profile if not set
    if (!profile) {
        profile = "codespace";
    }
    
    // Build paths
    snprintf(status_path, sizeof(status_path), "%s/profiles/%s/daemon-status.json", base_path, profile);
    snprintf(log_path, sizeof(log_path), "%s/daemon.log", base_path);
    
    // Check if status file exists and print it
    if (file_exists(status_path)) {
        print_json_file(status_path);
    } else {
        printf("no daemon-status.json at %s\n", status_path);
    }
    
    // Print recent auth lines from log
    print_recent_auth_lines(log_path);
    
    return 0;
}
