// abstraction-provenance: {"artifact_sha256": "4e284823c1fcdf887f9400404fa537cc33596167ca6d1e93fa49c44dd0a6477f", "source_sha256": "47740d82dac30833751ad7e0c569c7c084b01b1468243a6aebaf3f4a526f0a93", "target_language": "c"}
// pplx-refresh.sh — portiert nach c
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-refresh.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <errno.h>

#define MAX_PATH 1024
#define MAX_CMD 4096

// Helper function to execute command and capture output
char* exec_cmd(const char* cmd) {
    static char buffer[4096];
    FILE *fp;
    if ((fp = popen(cmd, "r")) == NULL) {
        return NULL;
    }
    if (fgets(buffer, sizeof(buffer), fp) == NULL) {
        pclose(fp);
        return NULL;
    }
    // Remove trailing newline
    buffer[strcspn(buffer, "\n")] = 0;
    pclose(fp);
    return buffer;
}

// Helper function to check if file exists and is not empty
int file_exists_nonempty(const char* path) {
    struct stat st;
    return (stat(path, &st) == 0 && st.st_size > 0);
}

// Helper function to get environment variable or default
const char* getenv_or_default(const char* name, const char* def) {
    const char* val = getenv(name);
    return val ? val : def;
}

int main(int argc, char *argv[]) {
    char here[MAX_PATH];
    char cfg[MAX_PATH];
    char profile[256];
    char cookie_file[MAX_PATH];
    char lock_path[MAX_PATH];
    char stat_path[MAX_PATH];
    char reinit_path[MAX_PATH];
    char cmd[MAX_CMD];
    char *dist = NULL;

    // Get script directory
    if (getcwd(here, sizeof(here)) == NULL) {
        fprintf(stderr, "✗ Failed to get current directory\n");
        return 1;
    }

    // Set configuration paths
    snprintf(cfg, sizeof(cfg), "%s", getenv_or_default("PERPLEXITY_CONFIG_DIR", ""));
    if (cfg[0] == '\0') {
        snprintf(cfg, sizeof(cfg), "%s/.perplexity-mcp", getenv("HOME"));
    }
    snprintf(profile, sizeof(profile), "%s", getenv_or_default("PERPLEXITY_PROFILE", "codespace"));

    // Set cookie file path
    if (argc > 1) {
        snprintf(cookie_file, sizeof(cookie_file), "%s", argv[1]);
    } else {
        snprintf(cookie_file, sizeof(cookie_file), "%s/pplx-cookies.txt", getenv("HOME"));
    }

    // Validate cookie file
    if (!file_exists_nonempty(cookie_file)) {
        fprintf(stderr, "✗ Cookie file empty/missing: %s\n", cookie_file);
        fprintf(stderr, "  Export __Secure-next-auth.session-token from your local browser\n");
        fprintf(stderr, "  (DevTools → Application → Cookies → www.perplexity.ai) into that file.\n");
        return 1;
    }

    // 1. Ensure the extension daemon has a usable browser (idempotent)
    snprintf(cmd, sizeof(cmd), "%s/pplx-setup.sh", here);
    int setup_result = system(cmd);
    if (setup_result != 0) {
        fprintf(stderr, "✗ pplx-setup.sh failed\n");
        return 1;
    }

    // 2. Daemon pid + vault passphrase
    snprintf(lock_path, sizeof(lock_path), "%s/daemon.lock", cfg);
    if (access(lock_path, F_OK) != 0) {
        fprintf(stderr, "✗ no daemon.lock at %s — is the extension running?\n", lock_path);
        return 1;
    }

    // Extract PID from lock file
    snprintf(cmd, sizeof(cmd), "python3 -c \"import json;print(json.load(open('%s'))['pid'])\"", lock_path);
    char* pid_str = exec_cmd(cmd);
    if (!pid_str || strlen(pid_str) == 0) {
        fprintf(stderr, "✗ Failed to extract daemon PID\n");
        return 1;
    }

    // Check if process is running
    snprintf(cmd, sizeof(cmd), "kill -0 %s >/dev/null 2>&1", pid_str);
    if (system(cmd) != 0) {
        fprintf(stderr, "✗ daemon pid %s not running\n", pid_str);
        return 1;
    }

    // Extract passphrase from daemon environment
    char environ_path[MAX_PATH];
    snprintf(environ_path, sizeof(environ_path), "/proc/%s/environ", pid_str);
    FILE *environ_fp = fopen(environ_path, "rb");
    if (!environ_fp) {
        fprintf(stderr, "✗ Cannot access daemon environment\n");
        return 1;
    }

    char pass[1024] = {0};
    char ch;
    while ((ch = fgetc(environ_fp)) != EOF) {
        if (ch == '\0') continue;
        if (strncmp(ftell(environ_fp) - 1, "PERPLEXITY_VAULT_PASSPHRASE=", 28) == 0) {
            fseek(environ_fp, ftell(environ_fp) - 1, SEEK_SET);
            fscanf(environ_fp, "PERPLEXITY_VAULT_PASSPHRASE=%1023s", pass);
            break;
        }
    }
    fclose(environ_fp);

    if (strlen(pass) == 0) {
        fprintf(stderr, "✗ no PERPLEXITY_VAULT_PASSPHRASE in daemon env\n");
        return 1;
    }

    // 3. Locate the perplexity-user-mcp dist
    snprintf(cmd, sizeof(cmd), "find \"%s/.npm/_npx\" -type d -path '*perplexity-user-mcp/dist' 2>/dev/null | head -1", getenv("HOME"));
    dist = exec_cmd(cmd);
    
    if (!dist || strlen(dist) == 0) {
        // Try installing via npx
        system("npx -y perplexity-user-mcp --version >/dev/null 2>&1");
        dist = exec_cmd(cmd);
    }
    
    if (!dist || strlen(dist) == 0) {
        fprintf(stderr, "✗ Could not locate perplexity-user-mcp dist\n");
        return 1;
    }

    // 4. Inject
    char inject_cmd[MAX_CMD];
    snprintf(inject_cmd, sizeof(inject_cmd),
             "PERPLEXITY_VAULT_PASSPHRASE='%s' PERPLEXITY_CONFIG_DIR='%s' PERPLEXITY_PROFILE='%s' PPLX_DIST='%s' "
             "node '%s/pplx-inject.mjs' '%s'",
             pass, cfg, profile, dist, here, cookie_file);
             
    int inject_result = system(inject_cmd);
    if (inject_result != 0) {
        fprintf(stderr, "✗ Injection failed\n");
        return 1;
    }

    // 5. Trigger daemon reinit
    snprintf(reinit_path, sizeof(reinit_path), "%s/profiles/%s/.reinit", cfg, profile);
    FILE *reinit_fp = fopen(reinit_path, "w");
    if (!reinit_fp) {
        fprintf(stderr, "✗ Cannot write to .reinit file\n");
        return 1;
    }
    fprintf(reinit_fp, "%ld\n", time(NULL));
    fclose(reinit_fp);
    printf("→ reinit triggered, waiting for daemon...\n");

    // 6. Verify authentication status
    snprintf(stat_path, sizeof(stat_path), "%s/profiles/%s/daemon-status.json", cfg, profile);
    
    for (int i = 0; i < 20; i++) {
        sleep(1);
        
        // Read authentication status
        snprintf(cmd, sizeof(cmd), 
                 "python3 -c \"import json;print(json.load(open('%s')).get('authenticated', False))\" 2>/dev/null", 
                 stat_path);
        char* auth_str = exec_cmd(cmd);
        
        // Read tier information
        snprintf(cmd, sizeof(cmd), 
                 "python3 -c \"import json;print(json.load(open('%s')).get('tier', 'unknown'))\" 2>/dev/null", 
                 stat_path);
        char* tier_str = exec_cmd(cmd);
        
        if (auth_str && strcmp(auth_str, "True") == 0) {
            printf("✅ authenticated — tier: %s\n", tier_str ? tier_str : "unknown");
            return 0;
        }
    }
    
    fprintf(stderr, "⚠️  not authenticated yet. Check: tail -20 %s/daemon.log\n", cfg);
    return 1;
}
