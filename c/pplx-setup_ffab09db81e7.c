// abstraction-provenance: {"artifact_sha256": "28935f126ec8c2eeb2ee07305c182b4a099941abf69fb39a87f9504fe5c966da", "source_sha256": "d32ac11e0dc05ad59745834c2a59aec92d846417b8f7f07d0d21d66ae469c743", "target_language": "c"}
// pplx-setup.sh — portiert nach c
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-setup.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <dirent.h>
#include <libgen.h>

// Function to check if a file exists and is executable
int is_executable(const char* path) {
    struct stat st;
    return (stat(path, &st) == 0) && (st.st_mode & S_IXUSR);
}

// Function to execute a command and capture output
char* execute_command(const char* cmd) {
    static char buffer[1024];
    FILE* pipe = popen(cmd, "r");
    if (!pipe) return NULL;
    
    if (fgets(buffer, sizeof(buffer), pipe) != NULL) {
        // Remove newline if present
        char* newline = strchr(buffer, '\n');
        if (newline) *newline = '\0';
    }
    
    pclose(pipe);
    return buffer[0] ? buffer : NULL;
}

// Function to find latest version directory
char* find_latest_patchright(const char* base_path) {
    static char result[1024];
    DIR* dir = opendir(base_path);
    if (!dir) return NULL;
    
    struct dirent* entry;
    char latest_dir[1024] = "";
    
    while ((entry = readdir(dir)) != NULL) {
        if (strstr(entry->d_name, "nskha.perplexity-vscode-")) {
            char full_path[1024];
            snprintf(full_path, sizeof(full_path), "%s/%s/dist/node_modules/patchright", base_path, entry->d_name);
            
            struct stat st;
            if (stat(full_path, &st) == 0 && S_ISDIR(st.st_mode)) {
                if (strcmp(latest_dir, "") == 0 || strcmp(entry->d_name, latest_dir) > 0) {
                    strcpy(latest_dir, entry->d_name);
                    snprintf(result, sizeof(result), "%s", full_path);
                }
            }
        }
    }
    
    closedir(dir);
    return latest_dir[0] ? result : NULL;
}

int main() {
    char* home_dir = getenv("HOME");
    if (!home_dir) {
        fprintf(stderr, "Could not determine HOME directory\n");
        return 1;
    }
    
    char vscode_extensions_path[1024];
    snprintf(vscode_extensions_path, sizeof(vscode_extensions_path), 
             "%s/.vscode-remote/extensions", home_dir);
    
    // Find the latest patchright installation
    char* extpr = find_latest_patchright(vscode_extensions_path);
    if (!extpr) {
        printf("[setup] extension patchright not found — is the Perplexity extension installed?\n");
        return 0;
    }
    
    // Try to get the expected chromium path
    char node_cmd[2048];
    snprintf(node_cmd, sizeof(node_cmd), 
             "node -e \"const {chromium}=require('%s');console.log(chromium.executablePath())\" 2>/dev/null", extpr);
    
    char* exp_output = execute_command(node_cmd);
    char exp_path[1024] = "";
    if (exp_output) {
        strcpy(exp_path, exp_output);
    }
    
    // Check if chromium already exists and is executable
    if (exp_path[0] && is_executable(exp_path)) {
        printf("[setup] daemon browser already present: %s\n", exp_path);
        return 0;
    }
    
    printf("[setup] installing matching chromium for the extension daemon (expected: %s)...\n", 
           exp_path[0] ? exp_path : "unknown");
    
    // Install chromium using patchright cli
    char install_cmd[2048];
    snprintf(install_cmd, sizeof(install_cmd), "node \"%s/cli.js\" install chromium", extpr);
    int result = system(install_cmd);
    
    if (result == 0) {
        printf("[setup] done.\n");
    } else {
        fprintf(stderr, "[setup] failed to install chromium\n");
        return 1;
    }
    
    return 0;
}
