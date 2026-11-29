// abstraction-provenance: {"artifact_sha256": "12b942d6b6e94c150dc76a08453fe032a84e6ce4d3fdeb3bf7a175101ab2bb0d", "source_sha256": "47064dbc7b32c01d57d42222f8cc3ac7caf9c8d82b98029dc5fc6ecb0d32f2c9", "target_language": "c"}
// collect_ist_gateway_a.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/collect_ist_gateway_a.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/utsname.h>
#include <sys/stat.h>
#include <dirent.h>
#include <errno.h>

#define MAX_PATH 1024
#define MAX_BUFFER 4096

void mkdir_p(const char *dir) {
    char tmp[MAX_PATH];
    char *p = NULL;
    size_t len;

    snprintf(tmp, sizeof(tmp), "%s", dir);
    len = strlen(tmp);
    if (tmp[len - 1] == '/')
        tmp[len - 1] = '\0';
    for (p = tmp + 1; *p; p++)
        if (*p == '/') {
            *p = '\0';
            mkdir(tmp, S_IRWXU);
            *p = '/';
        }
    mkdir(tmp, S_IRWXU);
}

char* get_home_dir() {
    static char home[MAX_PATH];
    char *homedir = getenv("HOME");
    if (homedir == NULL) {
        homedir = ".";
    }
    strcpy(home, homedir);
    return home;
}

char* exec_cmd(const char *cmd) {
    static char result[MAX_BUFFER];
    FILE *fp;
    char path[1035];
    
    fp = popen(cmd, "r");
    if (fp == NULL) {
        return "";
    }
    
    result[0] = '\0';
    while (fgets(path, sizeof(path)-1, fp) != NULL) {
        strcat(result, path);
    }
    
    // Remove trailing newline
    int len = strlen(result);
    if (len > 0 && result[len-1] == '\n') {
        result[len-1] = '\0';
    }
    
    pclose(fp);
    return result;
}

int file_exists(const char *filename) {
    struct stat buffer;
    return (stat(filename, &buffer) == 0);
}

void write_ist_file(const char *filename, const char *base_dir, const char *out_dir, 
                   const char *now_local, const char *now_utc) {
    FILE *f = fopen(filename, "w");
    if (!f) return;
    
    char cmd[MAX_BUFFER];
    char *hostname_fqdn = exec_cmd("hostname -f 2>/dev/null || hostname");
    char *hostname_short = exec_cmd("hostname");
    char *arch = exec_cmd("uname -m");
    char *kernel = exec_cmd("uname -r");
    char *os_pretty = exec_cmd("grep '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '\"' || echo ''");
    char *ipv4_all = exec_cmd("hostname -I 2>/dev/null | xargs || echo ''");
    char *public_ip = exec_cmd("curl -4 -s --max-time 4 ifconfig.me 2>/dev/null || echo '(nicht ermittelt)'");
    char *tailscale_ip = exec_cmd("tailscale ip -4 2>/dev/null | head -n1 || echo '(nicht ermittelt)'");
    char *openclaw_ver = exec_cmd("openclaw --version 2>/dev/null || echo '(nicht ermittelt)'");
    char *node_ver = exec_cmd("node -v 2>/dev/null || echo '(nicht ermittelt)'");
    
    fprintf(f, "# IST-Zustand: Gateway A / Node 1\n\n");
    fprintf(f, "Stand (lokal): %s  \n", now_local);
    fprintf(f, "Stand (UTC): %s\n\n", now_utc);
    
    fprintf(f, "## 1) Identitaet & System\n\n");
    fprintf(f, "- Gateway: **A**\n");
    fprintf(f, "- Node: **1**\n");
    fprintf(f, "- Hostname (short): `%s`\n", hostname_short);
    fprintf(f, "- Hostname (FQDN): `%s`\n", hostname_fqdn);
    fprintf(f, "- Architektur: `%s`\n", arch);
    fprintf(f, "- Kernel: `%s`\n", kernel);
    fprintf(f, "- OS: `%s`\n", os_pretty[0] ? os_pretty : "(unbekannt)");
    fprintf(f, "- IPv4 (lokal): `%s`\n", ipv4_all);
    fprintf(f, "- Public IPv4: `%s`\n", public_ip);
    fprintf(f, "- Tailscale IPv4: `%s`\n", tailscale_ip);
    fprintf(f, "- OpenClaw Version: `%s`\n", openclaw_ver);
    fprintf(f, "- Node.js Version: `%s`\n\n", node_ver);
    
    fprintf(f, "## 2) Arbeitsverzeichnisse\n\n");
    fprintf(f, "- Basis: `%s`\n", base_dir);
    fprintf(f, "- Funktionell VSCode: `%s/.vscode`\n", base_dir);
    fprintf(f, "- Workspace Doku: `%s`\n\n", out_dir);
    
    fprintf(f, "## 3) Kernartefakte (Existenz)\n\n");
    
    char path[MAX_PATH];
    snprintf(path, sizeof(path), "%s/openclaw.json", base_dir);
    fprintf(f, "- `%s`: %s\n", path, file_exists(path) ? "vorhanden" : "fehlt");
    
    snprintf(path, sizeof(path), "%s/.env", base_dir);
    fprintf(f, "- `%s`: %s\n", path, file_exists(path) ? "vorhanden" : "fehlt");
    
    snprintf(path, sizeof(path), "%s/gateway.systemd.env", base_dir);
    fprintf(f, "- `%s`: %s\n", path, file_exists(path) ? "vorhanden" : "fehlt");
    
    snprintf(path, sizeof(path), "%s/plugins/installs.json", base_dir);
    fprintf(f, "- `%s`: %s\n", path, file_exists(path) ? "vorhanden" : "fehlt");
    
    snprintf(path, sizeof(path), "%s/plugin-skills", base_dir);
    fprintf(f, "- `%s`: %s\n", path, file_exists(path) ? "vorhanden" : "fehlt");
    
    fclose(f);
}

void write_inventory_file(const char *filename, const char *base_dir, const char *now_local) {
    FILE *f = fopen(filename, "w");
    if (!f) return;
    
    fprintf(f, "# Artefakt-Inventar: Gateway A / Node 1\n\n");
    fprintf(f, "Stand: %s\n\n", now_local);
    fprintf(f, "## Top-Level in ~/.openclaw\n\n");
    fprintf(f, "```text\n");
    
    DIR *d = opendir(base_dir);
    if (d) {
        struct dirent *dir;
        while ((dir = readdir(d)) != NULL) {
            if (strcmp(dir->d_name, ".") != 0 && strcmp(dir->d_name, "..") != 0) {
                fprintf(f, "%s\n", dir->d_name);
            }
        }
        closedir(d);
    }
    
    fprintf(f, "```\n\n");
    fprintf(f, "## ~/.openclaw/.vscode\n\n");
    fprintf(f, "```text\n");
    
    char vscode_path[MAX_PATH];
    snprintf(vscode_path, sizeof(vscode_path), "%s/.vscode", base_dir);
    if (file_exists(vscode_path)) {
        snprintf(vscode_path, sizeof(vscode_path), "ls -la %s/.vscode", base_dir);
        char *result = exec_cmd(vscode_path);
        fprintf(f, "%s\n", result);
    } else {
        fprintf(f, "(nicht vorhanden)\n");
    }
    
    fprintf(f, "```\n\n");
    fprintf(f, "## plugin-skills/\n\n");
    fprintf(f, "```text\n");
    
    snprintf(vscode_path, sizeof(vscode_path), "%s/plugin-skills", base_dir);
    if (file_exists(vscode_path)) {
        snprintf(vscode_path, sizeof(vscode_path), "ls -1 %s/plugin-skills", base_dir);
        char *result = exec_cmd(vscode_path);
        fprintf(f, "%s\n", result);
    } else {
        fprintf(f, "(nicht vorhanden)\n");
    }
    
    fprintf(f, "```\n\n");
    fprintf(f, "## openclaw.json Backups\n\n");
    fprintf(f, "```text\n");
    
    snprintf(vscode_path, sizeof(vscode_path), "ls -1 %s/openclaw.json.bak* 2>/dev/null || echo \"(keine gefunden)\"", base_dir);
    char *result = exec_cmd(vscode_path);
    fprintf(f, "%s\n", result);
    
    fprintf(f, "```\n");
    fclose(f);
}

void write_config_file(const char *filename, const char *base_dir, const char *now_local) {
    FILE *f = fopen(filename, "w");
    if (!f) return;
    
    fprintf(f, "# OpenClaw Config Snapshot: Gateway A / Node 1\n\n");
    fprintf(f, "Stand: %s\n\n", now_local);
    fprintf(f, "## Schluesselpositionen (grep)\n\n");
    fprintf(f, "```text\n");
    
    char path[MAX_PATH];
    snprintf(path, sizeof(path), "%s/openclaw.json", base_dir);
    if (file_exists(path)) {
        char cmd[MAX_BUFFER];
        snprintf(cmd, sizeof(cmd), "grep -nE '\"gateway\"|\\\"session\\\"|\\\"dmScope\\\"|\\\"auth\\\"|\\\"secrets\\\"|\\\"tools\\\"|\\\"plugins\\\"|\\\"profile\\\"|\\\"alsoAllow\\\"|\\\"denyCommands\\\"' %s/openclaw.json", base_dir);
        char *result = exec_cmd(cmd);
        fprintf(f, "%s\n", result);
    } else {
        fprintf(f, "openclaw.json fehlt\n");
    }
    
    fprintf(f, "```\n\n");
    fprintf(f, "## Ausschnitt gateway/session/auth\n\n");
    fprintf(f, "```json\n");
    
    if (file_exists(path)) {
        char cmd[MAX_BUFFER];
        snprintf(cmd, sizeof(cmd), "sed -n '580,780p' %s/openclaw.json 2>/dev/null || echo ''", base_dir);
        char *result = exec_cmd(cmd);
        fprintf(f, "%s\n", result);
    } else {
        fprintf(f, "{ \"error\": \"openclaw.json fehlt\" }\n");
    }
    
    fprintf(f, "```\n");
    fclose(f);
}

void write_env_file(const char *filename, const char *base_dir, const char *now_local) {
    FILE *f = fopen(filename, "w");
    if (!f) return;
    
    fprintf(f, "# ENV-Status: Gateway A / Node 1\n\n");
    fprintf(f, "Stand: %s\n\n", now_local);
    fprintf(f, "## Dateien\n\n");
    fprintf(f, "```text\n");
    
    char env_dot[MAX_PATH], env_systemd[MAX_PATH];
    snprintf(env_dot, sizeof(env_dot), "%s/.env", base_dir);
    snprintf(env_systemd, sizeof(env_systemd), "%s/gateway.systemd.env", base_dir);
    
    char cmd[MAX_BUFFER];
    snprintf(cmd, sizeof(cmd), "ls -la %s %s 2>/dev/null || echo ''", env_dot, env_systemd);
    char *result = exec_cmd(cmd);
    fprintf(f, "%s\n", result);
    
    fprintf(f, "```\n\n");
    fprintf(f, "## .env (vollstaendig)\n\n");
    fprintf(f, "```dotenv\n");
    
    if (file_exists(env_dot)) {
        FILE *envf = fopen(env_dot, "r");
        if (envf) {
            char line[MAX_BUFFER];
            while (fgets(line, sizeof(line), envf)) {
                fprintf(f, "%s", line);
            }
            fclose(envf);
        }
    } else {
        fprintf(f, "# .env fehlt\n");
    }
    
    fprintf(f, "```\n\n");
    fprintf(f, "## gateway.systemd.env (vollstaendig)\n\n");
    fprintf(f, "```dotenv\n");
    
    if (file_exists(env_systemd)) {
        FILE *envf = fopen(env_systemd, "r");
        if (envf) {
            char line[MAX_BUFFER];
            while (fgets(line, sizeof(line), envf)) {
                fprintf(f, "%s", line);
            }
            fclose(envf);
        }
    } else {
        fprintf(f, "# gateway.systemd.env fehlt\n");
    }
    
    fprintf(f, "```\n");
    fclose(f);
}

void write_run_file(const char *filename, const char *now_local, const char *now_utc,
                   const char *ist_file, const char *inv_file, const char *cfg_file, const char *env_file) {
    FILE *f = fopen(filename, "w");
    if (!f) return;
    
    fprintf(f, "# Laufprotokoll Gateway A / Node 1\n\n");
    fprintf(f, "- Zeit (lokal): %s\n", now_local);
    fprintf(f, "- Zeit (UTC): %s\n", now_utc);
    fprintf(f, "- Script: collect_ist_gateway_a.c\n\n");
    fprintf(f, "## Erzeugte Dateien\n\n");
    
    char *basename_ist = strrchr(ist_file, '/');
    char *basename_inv = strrchr(inv_file, '/');
    char *basename_cfg = strrchr(cfg_file, '/');
    char *basename_env = strrchr(env_file, '/');
    
    fprintf(f, "- %s\n", basename_ist ? basename_ist + 1 : ist_file);
    fprintf(f, "- %s\n", basename_inv ? basename_inv + 1 : inv_file);
    fprintf(f, "- %s\n", basename_cfg ? basename_cfg + 1 : cfg_file);
    fprintf(f, "- %s\n", basename_env ? basename_env + 1 : env_file);
    
    fclose(f);
}

int main() {
    char base_dir[MAX_PATH];
    char out_dir[MAX_PATH];
    char now_utc[100], now_local[100], ts[100];
    
    time_t t = time(NULL);
    struct tm *tm_utc = gmtime(&t);
    struct tm *tm_local = localtime(&t);
    
    strftime(now_utc, sizeof(now_utc), "%Y-%m-%dT%H:%M:%SZ", tm_utc);
    strftime(now_local, sizeof(now_local), "%Y-%m-%d %H:%M:%S %Z", tm_local);
    strftime(ts, sizeof(ts), "%Y%m%d-%H%M%S", tm_local);
    
    snprintf(base_dir, sizeof(base_dir), "%s/.openclaw", get_home_dir());
    snprintf(out_dir, sizeof(out_dir), "%s/workspace/vscode", base_dir);
    
    mkdir_p(out_dir);
    
    char ist_file[MAX_PATH], inv_file[MAX_PATH], cfg_file[MAX_PATH], env_file[MAX_PATH], run_file[MAX_PATH];
    snprintf(ist_file, sizeof(ist_file), "%s/IST-ZUSTAND_GATEWAY-A_NODE1.md", out_dir);
    snprintf(inv_file, sizeof(inv_file), "%s/ARTEFAKT-INVENTAR_GATEWAY-A_NODE1.md", out_dir);
    snprintf(cfg_file, sizeof(cfg_file), "%s/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-A_NODE1.md", out_dir);
    snprintf(env_file, sizeof(env_file), "%s/ENV-STATUS_GATEWAY-A_NODE1.md", out_dir);
    snprintf(run_file, sizeof(run_file), "%s/RUN-%s.md", out_dir, ts);
    
    write_ist_file(ist_file, base_dir, out_dir, now_local, now_utc);
    write_inventory_file(inv_file, base_dir, now_local);
    write_config_file(cfg_file, base_dir, now_local);
    write_env_file(env_file, base_dir, now_local);
    write_run_file(run_file, now_local, now_utc, ist_file, inv_file, cfg_file, env_file);
    
    printf("OK: IST-Zustand erfasst.\n");
    
    char cmd[MAX_BUFFER];
    snprintf(cmd, sizeof(cmd), "ls -1 %s", out_dir);
    char *result = exec_cmd(cmd);
    
    char *line = strtok(result, "\n");
    while (line != NULL) {
        printf("- %s\n", line);
        line = strtok(NULL, "\n");
    }
    
    return 0;
}
