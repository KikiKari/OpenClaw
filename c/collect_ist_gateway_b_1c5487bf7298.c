// abstraction-provenance: {"artifact_sha256": "dcb7b474bf6c7a51c45a6d826d2c911dd608c983c1605a481b47540c9507c68a", "source_sha256": "da890cc26fb848b78b6a85373d6cfa4e08f6e7c2002921e1c0247960b8b361d7", "target_language": "c"}
// collect_ist_gateway_b.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway2:scripts/collect_ist_gateway_b.sh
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
        tmp[len - 1] = 0;
    for (p = tmp + 1; *p; p++)
        if (*p == '/') {
            *p = 0;
            mkdir(tmp, S_IRWXU);
            *p = '/';
        }
    mkdir(tmp, S_IRWXU);
}

int file_exists(const char *filename) {
    struct stat buffer;
    return (stat(filename, &buffer) == 0);
}

int dir_exists(const char *dirname) {
    DIR* dir = opendir(dirname);
    if (dir) {
        closedir(dir);
        return 1;
    }
    return 0;
}

char* get_command_output(const char *cmd) {
    static char buffer[MAX_BUFFER];
    FILE *fp;
    size_t len = 0;
    
    fp = popen(cmd, "r");
    if (fp == NULL) {
        return strdup("(nicht ermittelt)");
    }
    
    if (fgets(buffer, sizeof(buffer)-1, fp) != NULL) {
        len = strlen(buffer);
        if (len > 0 && buffer[len-1] == '\n') {
            buffer[len-1] = '\0';
        }
    } else {
        strcpy(buffer, "(nicht ermittelt)");
    }
    
    pclose(fp);
    return buffer;
}

void write_file_list(FILE *fp, const char *path) {
    DIR *dir;
    struct dirent *entry;
    
    dir = opendir(path);
    if (dir == NULL) {
        fprintf(fp, "(nicht vorhanden)\n");
        return;
    }
    
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") != 0 && strcmp(entry->d_name, "..") != 0) {
            fprintf(fp, "%s\n", entry->d_name);
        }
    }
    closedir(dir);
}

void write_detailed_dir_list(FILE *fp, const char *path) {
    char cmd[MAX_BUFFER];
    snprintf(cmd, sizeof(cmd), "ls -la \"%s\"", path);
    system(cmd);
}

void write_env_status(FILE *fp, const char *env_path) {
    FILE *env_file;
    int ch;
    
    env_file = fopen(env_path, "r");
    if (env_file == NULL) {
        fprintf(fp, "# %s fehlt\n", strrchr(env_path, '/') ? strrchr(env_path, '/') + 1 : env_path);
        return;
    }
    
    while ((ch = fgetc(env_file)) != EOF) {
        fputc(ch, fp);
    }
    fclose(env_file);
}

int main() {
    char base_dir[MAX_PATH];
    char out_dir[MAX_PATH];
    char now_utc[100];
    char now_local[100];
    char ts[100];
    time_t t = time(NULL);
    struct tm *tm_utc, *tm_local;
    
    // Get home directory and set paths
    char *home = getenv("HOME");
    if (!home) {
        fprintf(stderr, "HOME environment variable not set\n");
        return 1;
    }
    
    snprintf(base_dir, sizeof(base_dir), "%s/.openclaw", home);
    snprintf(out_dir, sizeof(out_dir), "%s/workspace/vscode", base_dir);
    
    // Create output directory
    mkdir_p(out_dir);
    
    // Get timestamps
    tm_utc = gmtime(&t);
    tm_local = localtime(&t);
    strftime(now_utc, sizeof(now_utc), "%Y-%m-%dT%H:%M:%SZ", tm_utc);
    strftime(now_local, sizeof(now_local), "%Y-%m-%d %H:%M:%S %Z", tm_local);
    strftime(ts, sizeof(ts), "%Y%m%d-%H%M%S", tm_local);
    
    // File paths
    char ist_file[MAX_PATH], inv_file[MAX_PATH], cfg_file[MAX_PATH], env_file[MAX_PATH], run_file[MAX_PATH];
    char openclaw_json[MAX_PATH], env_dot[MAX_PATH], env_systemd[MAX_PATH], vscode_dir[MAX_PATH];
    
    snprintf(ist_file, sizeof(ist_file), "%s/IST-ZUSTAND_GATEWAY-B_NODE7.md", out_dir);
    snprintf(inv_file, sizeof(inv_file), "%s/ARTEFAKT-INVENTAR_GATEWAY-B_NODE7.md", out_dir);
    snprintf(cfg_file, sizeof(cfg_file), "%s/OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-B_NODE7.md", out_dir);
    snprintf(env_file, sizeof(env_file), "%s/ENV-STATUS_GATEWAY-B_NODE7.md", out_dir);
    snprintf(run_file, sizeof(run_file), "%s/RUN-%s.md", out_dir, ts);
    
    snprintf(openclaw_json, sizeof(openclaw_json), "%s/openclaw.json", base_dir);
    snprintf(env_dot, sizeof(env_dot), "%s/.env", base_dir);
    snprintf(env_systemd, sizeof(env_systemd), "%s/gateway.systemd.env", base_dir);
    snprintf(vscode_dir, sizeof(vscode_dir), "%s/.vscode", base_dir);
    
    // System information
    char hostname_fqdn[256], hostname_short[256], arch[256], kernel[256], os_pretty[256];
    char ipv4_all[1024], public_ip[256], tailscale_ip[256], openclaw_ver[256], node_ver[256];
    
    gethostname(hostname_short, sizeof(hostname_short));
    strcpy(hostname_fqdn, hostname_short); // Simplified - would need getaddrinfo for real FQDN
    
    struct utsname uname_data;
    uname(&uname_data);
    strcpy(arch, uname_data.machine);
    strcpy(kernel, uname_data.release);
    
    // Get OS info
    FILE *os_release = fopen("/etc/os-release", "r");
    if (os_release) {
        char line[512];
        while (fgets(line, sizeof(line), os_release)) {
            if (strncmp(line, "PRETTY_NAME=", 12) == 0) {
                sscanf(line, "PRETTY_NAME=\"%[^\"]\"", os_pretty);
                break;
            }
        }
        fclose(os_release);
    } else {
        strcpy(os_pretty, "Unknown");
    }
    
    // Get network info
    strcpy(ipv4_all, get_command_output("hostname -I"));
    strcpy(public_ip, get_command_output("curl -4 -s --max-time 4 ifconfig.me 2>/dev/null"));
    strcpy(tailscale_ip, get_command_output("tailscale ip -4 2>/dev/null | head -n1"));
    strcpy(openclaw_ver, get_command_output("openclaw --version 2>/dev/null"));
    strcpy(node_ver, get_command_output("node -v 2>/dev/null"));
    
    // Write IST-Zustand file
    FILE *ist_fp = fopen(ist_file, "w");
    if (ist_fp) {
        fprintf(ist_fp, "# IST-Zustand: Gateway B / Node 7\n\n");
        fprintf(ist_fp, "Stand (lokal): %s  \n", now_local);
        fprintf(ist_fp, "Stand (UTC): %s\n\n", now_utc);
        fprintf(ist_fp, "## 1) Identität & System\n\n");
        fprintf(ist_fp, "- Gateway: **B**\n");
        fprintf(ist_fp, "- Node: **7**\n");
        fprintf(ist_fp, "- Hostname (short): `%s`\n", hostname_short);
        fprintf(ist_fp, "- Hostname (FQDN): `%s`\n", hostname_fqdn);
        fprintf(ist_fp, "- Architektur: `%s`\n", arch);
        fprintf(ist_fp, "- Kernel: `%s`\n", kernel);
        fprintf(ist_fp, "- OS: `%s`\n", os_pretty);
        fprintf(ist_fp, "- IPv4 (lokal): `%s`\n", ipv4_all);
        fprintf(ist_fp, "- Public IPv4: `%s`\n", public_ip);
        fprintf(ist_fp, "- Tailscale IPv4: `%s`\n", tailscale_ip);
        fprintf(ist_fp, "- OpenClaw Version: `%s`\n", openclaw_ver);
        fprintf(ist_fp, "- Node.js Version: `%s`\n\n", node_ver);
        
        fprintf(ist_fp, "## 2) Arbeitsverzeichnisse\n\n");
        fprintf(ist_fp, "- Basis: `%s`\n", base_dir);
        fprintf(ist_fp, "- Funktionell VSCode: `%s`\n", vscode_dir);
        fprintf(ist_fp, "- Workspace Doku: `%s`\n\n", out_dir);
        
        fprintf(ist_fp, "## 3) Kernartefakte (Existenz)\n\n");
        fprintf(ist_fp, "- `%s`: %s\n", openclaw_json, file_exists(openclaw_json) ? "vorhanden" : "fehlt");
        fprintf(ist_fp, "- `%s`: %s\n", env_dot, file_exists(env_dot) ? "vorhanden" : "fehlt");
        fprintf(ist_fp, "- `%s`: %s\n", env_systemd, file_exists(env_systemd) ? "vorhanden" : "fehlt");
        fprintf(ist_fp, "- `%s/plugins/installs.json`: %s\n", base_dir, file_exists(base_dir) ? "vorhanden" : "fehlt");
        fprintf(ist_fp, "- `%s/plugin-skills`: %s\n\n", base_dir, dir_exists(base_dir) ? "vorhanden" : "fehlt");
        
        fprintf(ist_fp, "## 4) Hinweis\n\n");
        fprintf(ist_fp, "Diese Datei wird bei jedem Lauf neu geschrieben.\n");
        fprintf(ist_fp, "Zusätzlich wird ein Laufprotokoll als `RUN-*.md` erzeugt.\n");
        fclose(ist_fp);
    }
    
    // Write Inventar file
    FILE *inv_fp = fopen(inv_file, "w");
    if (inv_fp) {
        fprintf(inv_fp, "# Artefakt-Inventar: Gateway B / Node 7\n\n");
        fprintf(inv_fp, "Stand: %s\n\n", now_local);
        fprintf(inv_fp, "## Top-Level in ~/.openclaw\n\n");
        fprintf(inv_fp, "```text\n");
        write_file_list(inv_fp, base_dir);
        fprintf(inv_fp, "```\n\n");
        
        fprintf(inv_fp, "## ~/.openclaw/.vscode\n\n");
        fprintf(inv_fp, "```text\n");
        if (dir_exists(vscode_dir)) {
            write_detailed_dir_list(inv_fp, vscode_dir);
        } else {
            fprintf(inv_fp, "(nicht vorhanden)\n");
        }
        fprintf(inv_fp, "```\n\n");
        
        fprintf(inv_fp, "## plugin-skills/\n\n");
        fprintf(inv_fp, "```text\n");
        char plugin_skills_path[MAX_PATH];
        snprintf(plugin_skills_path, sizeof(plugin_skills_path), "%s/plugin-skills", base_dir);
        if (dir_exists(plugin_skills_path)) {
            write_file_list(inv_fp, plugin_skills_path);
        } else {
            fprintf(inv_fp, "(nicht vorhanden)\n");
        }
        fprintf(inv_fp, "```\n\n");
        
        fprintf(inv_fp, "## openclaw.json Backups\n\n");
        fprintf(inv_fp, "```text\n");
        char backup_cmd[MAX_BUFFER];
        snprintf(backup_cmd, sizeof(backup_cmd), "ls -1 \"%s\"/openclaw.json.bak* 2>/dev/null", base_dir);
        system(backup_cmd);
        fprintf(inv_fp, "```\n");
        fclose(inv_fp);
    }
    
    // Write Config file
    FILE *cfg_fp = fopen(cfg_file, "w");
    if (cfg_fp) {
        fprintf(cfg_fp, "# OpenClaw Config Snapshot: Gateway B / Node 7\n\n");
        fprintf(cfg_fp, "Stand: %s\n\n", now_local);
        fprintf(cfg_fp, "## Schlüsselpositionen (grep)\n\n");
        fprintf(cfg_fp, "```text\n");
        if (file_exists(openclaw_json)) {
            char grep_cmd[MAX_BUFFER];
            snprintf(grep_cmd, sizeof(grep_cmd), 
                "grep -nE '\"gateway\"|\\\"session\\\"|\\\"dmScope\\\"|\\\"auth\\\"|\\\"secrets\\\"|\\\"tools\\\"|\\\"plugins\\\"|\\\"profile\\\"|\\\"alsoAllow\\\"|\\\"denyCommands\\\"' \"%s\"", 
                openclaw_json);
            system(grep_cmd);
        } else {
            fprintf(cfg_fp, "openclaw.json fehlt\n");
        }
        fprintf(cfg_fp, "```\n\n");
        
        fprintf(cfg_fp, "## Ausschnitt gateway/session/auth (ungefiltert, betriebsnah)\n\n");
        fprintf(cfg_fp, "```json\n");
        if (file_exists(openclaw_json)) {
            char sed_cmd[MAX_BUFFER];
            snprintf(sed_cmd, sizeof(sed_cmd), "sed -n '580,780p' \"%s\"", openclaw_json);
            system(sed_cmd);
        } else {
            fprintf(cfg_fp, "{ \"error\": \"openclaw.json fehlt\" }\n");
        }
        fprintf(cfg_fp, "```\n");
        fclose(cfg_fp);
    }
    
    // Write ENV file
    FILE *env_fp = fopen(env_file, "w");
    if (env_fp) {
        fprintf(env_fp, "# ENV-Status: Gateway B / Node 7\n\n");
        fprintf(env_fp, "Stand: %s\n\n", now_local);
        fprintf(env_fp, "## Dateien\n\n");
        fprintf(env_fp, "```text\n");
        char ls_cmd[MAX_BUFFER];
        snprintf(ls_cmd, sizeof(ls_cmd), "ls -la \"%s\" \"%s\" 2>/dev/null", env_dot, env_systemd);
        system(ls_cmd);
        fprintf(env_fp, "```\n\n");
        
        fprintf(env_fp, "## .env (vollständig, ungefiltert)\n\n");
        fprintf(env_fp, "```dotenv\n");
        write_env_status(env_fp, env_dot);
        fprintf(env_fp, "```\n\n");
        
        fprintf(env_fp, "## gateway.systemd.env (vollständig, ungefiltert)\n\n");
        fprintf(env_fp, "```dotenv\n");
        write_env_status(env_fp, env_systemd);
        fprintf(env_fp, "```\n");
        fclose(env_fp);
    }
    
    // Write RUN file
    FILE *run_fp = fopen(run_file, "w");
    if (run_fp) {
        fprintf(run_fp, "# Laufprotokoll Gateway B / Node 7\n\n");
        fprintf(run_fp, "- Zeit (lokal): %s\n", now_local);
        fprintf(run_fp, "- Zeit (UTC): %s\n", now_utc);
        fprintf(run_fp, "- Script: %s\n\n", __FILE__);
        fprintf(run_fp, "## Erzeugte Dateien\n\n");
        fprintf(run_fp, "- %s\n", strrchr(ist_file, '/') ? strrchr(ist_file, '/') + 1 : ist_file);
        fprintf(run_fp, "- %s\n", strrchr(inv_file, '/') ? strrchr(inv_file, '/') + 1 : inv_file);
        fprintf(run_fp, "- %s\n", strrchr(cfg_file, '/') ? strrchr(cfg_file, '/') + 1 : cfg_file);
        fprintf(run_fp, "- %s\n", strrchr(env_file, '/') ? strrchr(env_file, '/') + 1 : env_file);
        fclose(run_fp);
    }
    
    printf("OK: IST-Zustand erfasst.\n");
    printf("Ausgabeordner: %s\n", out_dir);
    printf("Dateien:\n");
    
    DIR *dir = opendir(out_dir);
    if (dir) {
        struct dirent *entry;
        while ((entry = readdir(dir)) != NULL) {
            if (strcmp(entry->d_name, ".") != 0 && strcmp(entry->d_name, "..") != 0) {
                printf("- %s\n", entry->d_name);
            }
        }
        closedir(dir);
    }
    
    return 0;
}
