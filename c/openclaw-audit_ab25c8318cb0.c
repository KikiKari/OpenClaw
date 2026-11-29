// abstraction-provenance: {"artifact_sha256": "7cfad7036ae19cb315da08a243acb918f962b6ddcaee802686f4c7cf241aa3d1", "source_sha256": "e51b94641336291974fe14bf4bb7299a75ec7dcce49e1d413282c8043e9f09f1", "target_language": "c"}
// openclaw-audit.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-audit.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-audit.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/utsname.h>
#include <libgen.h>

#define MAX_PATH 1024
#define MAX_CMD 2048

void get_timestamp(char *buffer, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    strftime(buffer, size, "%Y-%m-%d", tm_now);
}

void get_iso_timestamp(char *buffer, size_t size) {
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    strftime(buffer, size, "%Y-%m-%dT%H:%M:%S%z", tm_now);
}

void get_script_dir(char *buffer, size_t size) {
    char link_path[MAX_PATH];
    ssize_t len = readlink("/proc/self/exe", link_path, sizeof(link_path) - 1);
    if (len != -1) {
        link_path[len] = '\0';
        char *dir = dirname(link_path);
        strncpy(buffer, dir, size - 1);
        buffer[size - 1] = '\0';
    } else {
        getcwd(buffer, size);
    }
}

void run_cmd(FILE *out_file, const char *title, const char *cmd) {
    char timestamp[MAX_PATH];
    get_iso_timestamp(timestamp, sizeof(timestamp));
    
    fprintf(out_file, "\n");
    fprintf(out_file, "----------------------------------------------------------------\n");
    fprintf(out_file, "### %s\n", title);
    fprintf(out_file, "### $ %s\n", cmd);
    fprintf(out_file, "### %s\n", timestamp);
    fprintf(out_file, "----------------------------------------------------------------\n");
    
    int rc = system(cmd);
    if (rc == -1) {
        fprintf(out_file, "Failed to execute command\n");
    }
    fprintf(out_file, "[exit: %d]\n", WEXITSTATUS(rc));
    fflush(out_file);
}

int main(int argc, char *argv[]) {
    char script_dir[MAX_PATH];
    char date_stamp[MAX_PATH];
    char out_path[MAX_PATH];
    
    get_script_dir(script_dir, sizeof(script_dir));
    get_timestamp(date_stamp, sizeof(date_stamp));
    snprintf(out_path, sizeof(out_path), "%s/openclaw-audit-%s.log", script_dir, date_stamp);
    
    FILE *out_file = fopen(out_path, "w");
    if (!out_file) {
        perror("Failed to create output file");
        return 1;
    }
    
    char timestamp[MAX_PATH];
    get_iso_timestamp(timestamp, sizeof(timestamp));
    
    char hostname[MAX_PATH];
    gethostname(hostname, sizeof(hostname));
    
    char username[MAX_PATH];
    char *user_ptr = getenv("USER");
    if (user_ptr) {
        strncpy(username, user_ptr, sizeof(username) - 1);
        username[sizeof(username) - 1] = '\0';
    } else {
        strcpy(username, "unknown");
    }
    
    fprintf(out_file, "================================================================\n");
    fprintf(out_file, "OpenClaw audit run\n");
    fprintf(out_file, "Started:  %s\n", timestamp);
    fprintf(out_file, "Host:     %s\n", hostname);
    fprintf(out_file, "User:     %s\n", username);
    
    // Get version
    FILE *version_pipe = popen("openclaw --version 2>/dev/null", "r");
    if (version_pipe) {
        char version_str[MAX_PATH] = {0};
        if (fgets(version_str, sizeof(version_str), version_pipe)) {
            version_str[strcspn(version_str, "\n")] = 0; // Remove newline
            fprintf(out_file, "Version:  %s\n", version_str);
        } else {
            fprintf(out_file, "Version:  unknown\n");
        }
        pclose(version_pipe);
    } else {
        fprintf(out_file, "Version:  unknown\n");
    }
    
    fprintf(out_file, "Output:   %s\n", out_path);
    fprintf(out_file, "================================================================\n");
    fflush(out_file);
    
    // Run all commands
    run_cmd(out_file, "tasks audit --severity error", "openclaw --no-color tasks audit --severity error");
    run_cmd(out_file, "secrets audit", "openclaw --no-color secrets audit");
    run_cmd(out_file, "security audit", "openclaw --no-color security audit");
    run_cmd(out_file, "plugins doctor", "openclaw --no-color plugins doctor");
    run_cmd(out_file, "plugins deps", "openclaw --no-color plugins deps");
    run_cmd(out_file, "plugins registry", "openclaw --no-color plugins registry");
    run_cmd(out_file, "skills check", "openclaw --no-color skills check");
    run_cmd(out_file, "hooks check", "openclaw --no-color hooks check");
    run_cmd(out_file, "gateway status --deep", "openclaw --no-color gateway status --deep");
    run_cmd(out_file, "channels status --probe", "openclaw --no-color channels status --probe");
    run_cmd(out_file, "memory status --deep", "openclaw --no-color memory status --deep");
    run_cmd(out_file, "sessions --all-agents", "openclaw --no-color sessions --all-agents");
    run_cmd(out_file, "tasks list", "openclaw --no-color tasks list");
    run_cmd(out_file, "cron list", "openclaw --no-color cron list");
    
    get_iso_timestamp(timestamp, sizeof(timestamp));
    fprintf(out_file, "\n");
    fprintf(out_file, "================================================================\n");
    fprintf(out_file, "Audit complete: %s\n", timestamp);
    fprintf(out_file, "================================================================\n");
    fflush(out_file);
    
    fclose(out_file);
    printf("Audit complete. Output: %s\n", out_path);
    
    return 0;
}
