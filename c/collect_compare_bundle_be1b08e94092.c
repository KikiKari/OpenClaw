// abstraction-provenance: {"artifact_sha256": "7c6e7a594063ff55811c08ee67fd3c0f1bf7a0e35987904d0fd52ccb69aa4fab", "source_sha256": "5aa602a80e57cbc63f54485d4cd66e205c54bd9f32bc03434218ff9bd388b3ab", "target_language": "c"}
// collect_compare_bundle.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/collect_compare_bundle.sh
// auch in: OpenClaw@gateway2:scripts/collect_compare_bundle.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <dirent.h>
#include <errno.h>

#define ROOT "/home/openclaw/.openclaw"
#define OUT_DIR ROOT "/workspace/vscode/compare"
#define TRANSFER_DIR OUT_DIR "/transfer"
#define MD_FILE OUT_DIR "/local-gateway-config.md"
#define TREE_FILE OUT_DIR "/tree.txt"
#define BACKUP_FILE "/home/openclaw/openclaw-backup.tar.gz"

void mkdir_p(const char *path) {
    struct stat st = {0};
    if (stat(path, &st) == -1) {
        if (mkdir(path, 0755) == -1) {
            perror("mkdir");
            exit(EXIT_FAILURE);
        }
    }
}

int command_exists(const char *cmd) {
    pid_t pid;
    int status;
    char *argv[] = {(char *)"/bin/sh", (char *)"-c", (char *)"command -v ", (char *)cmd, NULL};

    pid = fork();
    if (pid == 0) {
        execv("/bin/sh", argv);
        exit(EXIT_FAILURE);
    } else if (pid > 0) {
        waitpid(pid, &status, 0);
        return WIFEXITED(status) && WEXITSTATUS(status) == 0;
    }
    return 0;
}

void append_file_verbatim(FILE *md_fp, const char *label, const char *path, const char *lang) {
    fprintf(md_fp, "\n## %s\n\nPfad: `%s`\n\n```%s\n", label, path, lang);

    FILE *fp = fopen(path, "r");
    if (fp != NULL) {
        int ch;
        while ((ch = fgetc(fp)) != EOF) {
            fputc(ch, md_fp);
        }
        fclose(fp);
    } else {
        fprintf(md_fp, "[FEHLT] %s\n", path);
    }

    fprintf(md_fp, "\n```\n");
}

void append_env_verbatim(FILE *md_fp) {
    extern char **environ;
    fprintf(md_fp, "\n## Umgebungsvariablen (env)\n\n```text\n");

    for (char **env = environ; *env != NULL; ++env) {
        fprintf(md_fp, "%s\n", *env);
    }

    fprintf(md_fp, "```\n");
}

void append_dir_files_verbatim(FILE *md_fp, const char *section, const char *dir) {
    fprintf(md_fp, "\n## %s\n\n", section);

    DIR *dp = opendir(dir);
    if (!dp) {
        fprintf(md_fp, "[FEHLT] %s\n", dir);
        return;
    }
    closedir(dp);

    fprintf(md_fp, "Basisverzeichnis: `%s`\n", dir);

    char find_cmd[1024];
    snprintf(find_cmd, sizeof(find_cmd), "find '%s' -type f -print0 | sort -z", dir);

    FILE *pipe = popen(find_cmd, "r");
    if (!pipe) {
        perror("popen");
        return;
    }

    char filename[1024];
    size_t pos = 0;
    int c;

    while ((c = fgetc(pipe)) != EOF) {
        if (c == '\0') {
            filename[pos] = '\0';
            pos = 0;

            fprintf(md_fp, "\n### Datei: `%s`\n\n```text\n", filename);

            FILE *file = fopen(filename, "r");
            if (file) {
                int ch;
                while ((ch = fgetc(file)) != EOF) {
                    fputc(ch, md_fp);
                }
                fclose(file);
            }

            fprintf(md_fp, "\n```\n");
        } else {
            filename[pos++] = c;
        }
    }

    pclose(pipe);
}

int main() {
    setenv("LANG", "C", 1); // Ensure consistent date formatting

    mkdir_p(OUT_DIR);
    mkdir_p(TRANSFER_DIR);

    if (!command_exists("tree")) {
        fprintf(stderr, "Fehler: 'tree' ist nicht installiert.\n");
        exit(EXIT_FAILURE);
    }

    time_t rawtime;
    struct tm *timeinfo;
    char now_local[100], now_utc[100], host[256];

    time(&rawtime);
    timeinfo = localtime(&rawtime);
    strftime(now_local, sizeof(now_local), "%Y-%m-%d %H:%M:%S %Z", timeinfo);

    timeinfo = gmtime(&rawtime);
    strftime(now_utc, sizeof(now_utc), "%Y-%m-%dT%H:%M:%SZ", timeinfo);

    if (gethostname(host, sizeof(host)) != 0) {
        strcpy(host, "unknown");
    }

    FILE *md_fp = fopen(MD_FILE, "w");
    if (!md_fp) {
        perror("fopen");
        exit(EXIT_FAILURE);
    }

    fprintf(md_fp,
        "# Lokaler Gateway-Konfigurationsstand\n\n"
        "Generiert: %s\n"
        "UTC: %s\n"
        "Host: %s\n\n"
        "Diese Datei enthaelt den lokalen Stand mit unveraenderten Inhalten.\n",
        now_local, now_utc, host
    );

    append_file_verbatim(md_fp, "openclaw.json", ROOT "/openclaw.json", "json");
    append_file_verbatim(md_fp, "exec-approvals.json", ROOT "/exec-approvals.json", "json");
    append_file_verbatim(md_fp, "gateway.systemd.env", ROOT "/gateway.systemd.env", "dotenv");
    append_file_verbatim(md_fp, ".env", ROOT "/.env", "dotenv");
    append_env_verbatim(md_fp);
    append_dir_files_verbatim(md_fp, ".config (alle Dateien rekursiv)", ROOT "/.config");
    append_dir_files_verbatim(md_fp, "agents (alle Dateien rekursiv)", ROOT "/agents");

    fclose(md_fp);

    char tree_cmd[1024];
    snprintf(tree_cmd, sizeof(tree_cmd), "tree -a -L 6 '%s' > '%s'", ROOT, TREE_FILE);
    system(tree_cmd);

    system("openclaw backup create --output '" BACKUP_FILE "' --verify");

    char cp_cmd[1024];
    snprintf(cp_cmd, sizeof(cp_cmd), "cp '%s' '%s'", BACKUP_FILE, OUT_DIR);
    system(cp_cmd);

    printf("OK\n");
    printf("Erzeugt:\n");
    printf("- %s\n", MD_FILE);
    printf("- %s\n", TREE_FILE);
    printf("- %s\n", BACKUP_FILE);
    printf("- %s (leer)\n", TRANSFER_DIR);

    return 0;
}
