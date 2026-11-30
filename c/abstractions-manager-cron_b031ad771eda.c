// abstraction-provenance: {"artifact_sha256": "f771d9f542eba90a369bc9c7f97153abfe016e7dc78b2a78890f74d080b020af", "source_sha256": "1b01ca0f5943b16d3905faf557953600ee54f15ecf1dc18c1461585eba94d376", "target_language": "c"}
// abstractions-manager-cron.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/file.h>
#include <errno.h>
#include <libgen.h>

// Function to read environment variables from file
void load_env_file(const char *filepath) {
    FILE *file = fopen(filepath, ".r");
    if (!file) {
        perror("Fehler beim Öffnen der .env-Datei");
        exit(1);
    }

    char line[1024];
    while (fgets(line, sizeof(line), file)) {
        // Skip empty lines and comments
        if (line[0] == '\n' || line[0] == '#') continue;
        
        // Remove newline
        line[strcspn(line, "\n")] = 0;
        
        // Find equals sign
        char *equals = strchr(line, '=');
        if (equals) {
            *equals = '\0';
            char *key = line;
            char *value = equals + 1;
            
            // Set environment variable
            setenv(key, value, 1);
        }
    }
    
    fclose(file);
}

int main(int argc, char *argv[]) {
    // Set PATH
    setenv("PATH", "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin", 1);
    
    // Load environment variables
    load_env_file("/home/openclaw/.openclaw/.env");
    
    // Check required environment variable
    if (getenv("OPENROUTER_API_KEY") == NULL) {
        fprintf(stderr, "OPENROUTER_API_KEY fehlt\n");
        exit(1);
    }
    
    // Set GITHUB_TOKEN with fallback chain
    char *github_token = getenv("GITHUB_TOKEN");
    char *gh_token = getenv("GH_TOKEN");
    char *gh_access_token = getenv("GH_ACCESS_TOKEN");
    
    if (github_token == NULL) {
        if (gh_token != NULL) {
            setenv("GITHUB_TOKEN", gh_token, 1);
        } else if (gh_access_token != NULL) {
            setenv("GITHUB_TOKEN", gh_access_token, 1);
        }
    }
    
    // Open lock file
    int fd = open("/home/openclaw/.openclaw/locks/abstractions-manager.lock", O_CREAT | O_RDWR, 0644);
    if (fd == -1) {
        perror("Fehler beim Öffnen der Lock-Datei");
        exit(1);
    }
    
    // Try to acquire lock (non-blocking)
    if (flock(fd, LOCK_EX | LOCK_NB) == -1) {
        if (errno == EWOULDBLOCK) {
            fprintf(stderr, "Lock konnte nicht sofort erhalten werden\n");
            close(fd);
            exit(1);
        } else {
            perror("Fehler beim Sperren der Datei");
            close(fd);
            exit(1);
        }
    }
    
    // Prepare arguments for exec
    char *python_args[argc + 3];
    python_args[0] = "/usr/bin/python3";
    python_args[1] = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py";
    
    for (int i = 1; i < argc; i++) {
        python_args[i + 1] = argv[i];
    }
    python_args[argc + 2] = NULL;
    
    // Execute python script
    execv("/usr/bin/python3", python_args);
    
    // If we reach here, exec failed
    perror("Fehler beim Ausführen des Python-Skripts");
    close(fd);
    exit(1);
}
