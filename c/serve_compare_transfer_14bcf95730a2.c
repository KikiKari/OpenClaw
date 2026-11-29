// abstraction-provenance: {"artifact_sha256": "ad4fe6d1b69974447f674e535d638bc95df2fd8a7cedf064ce2d41e755f67bea", "source_sha256": "d5eb18db536b690023fd61c3dfa4d99f899ec602247f48fb044c53baebb78556", "target_language": "c"}
// serve_compare_transfer.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/serve_compare_transfer.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <limits.h>
#include <signal.h>

#define COMPARE_DIR "/home/openclaw/.openclaw/workspace/vscode/compare"
#define TRANSFER_DIR "/home/openclaw/.openclaw/workspace/vscode/compare/transfer"
#define HOST_IP "152.53.145.65"
#define PORT "80"

volatile sig_atomic_t running = 1;

void handle_signal(int sig) {
    running = 0;
}

int is_regular_file(const char *path) {
    struct stat path_stat;
    if (stat(path, &path_stat) != 0) return 0;
    return S_ISREG(path_stat.st_mode);
}

int is_self_path(const char *path) {
    char self_path[PATH_MAX];
    ssize_t len = readlink("/proc/self/exe", self_path, sizeof(self_path) - 1);
    if (len == -1) return 0;
    self_path[len] = '\0';
    return strcmp(path, self_path) == 0;
}

int main() {
    DIR *dir;
    struct dirent *entry;
    char file_paths[1024][PATH_MAX];
    int file_count = 0;

    // Signal-Handler für sauberes Beenden
    signal(SIGINT, handle_signal);
    signal(SIGTERM, handle_signal);

    // Prüfen, ob COMPARE_DIR existiert und lesbar ist
    dir = opendir(COMPARE_DIR);
    if (!dir) {
        fprintf(stderr, "Fehler: Verzeichnis %s konnte nicht geöffnet werden.\n", COMPARE_DIR);
        return EXIT_FAILURE;
    }

    // Alle Dateien im COMPARE_DIR sammeln (nur reguläre Dateien, keine Unterverzeichnisse)
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
            continue;

        char full_path[PATH_MAX];
        snprintf(full_path, sizeof(full_path), "%s/%s", COMPARE_DIR, entry->d_name);

        if (is_regular_file(full_path) && !is_self_path(full_path)) {
            strncpy(file_paths[file_count], full_path, PATH_MAX - 1);
            file_paths[file_count][PATH_MAX - 1] = '\0';
            file_count++;
        }
    }
    closedir(dir);

    if (file_count == 0) {
        printf("Keine Dateien in %s gefunden.\n", COMPARE_DIR);
        return EXIT_FAILURE;
    }

    // Sortieren der Dateinamen (einfache Bubble-Sort, da qsort mit Strings komplizierter)
    for (int i = 0; i < file_count - 1; i++) {
        for (int j = i + 1; j < file_count; j++) {
            if (strcmp(basename(file_paths[i]), basename(file_paths[j])) > 0) {
                char temp[PATH_MAX];
                strcpy(temp, file_paths[i]);
                strcpy(file_paths[i], file_paths[j]);
                strcpy(file_paths[j], temp);
            }
        }
    }

    printf("\nBereitgestellte Dateien aus %s:\n", COMPARE_DIR);
    for (int i = 0; i < file_count; i++) {
        printf("- %s\n", basename(file_paths[i]));
    }

    printf("\nCopy/Paste auf anderem Gateway (Download nach %s):\n", TRANSFER_DIR);
    for (int i = 0; i < file_count; i++) {
        printf("curl -fL --retry 3 --connect-timeout 10 -o %s/%s http://%s:%s/%s\n",
               TRANSFER_DIR, basename(file_paths[i]), HOST_IP, PORT, basename(file_paths[i]));
    }

    printf("\nServer auf Port %s aktiv. Beenden mit STRG+C.\n\n", PORT);

    // In das Verzeichnis wechseln
    if (chdir(COMPARE_DIR) != 0) {
        perror("chdir");
        return EXIT_FAILURE;
    }

    // Python-HTTP-Server starten
    char command[1024];
    snprintf(command, sizeof(command),
             "python3 -m http.server %s --bind 0.0.0.0", PORT);

    // Server ausführen, bis Signal empfangen wird
    printf("Starte: %s\n", command);
    int result = system(command);

    if (result == -1) {
        perror("system");
        return EXIT_FAILURE;
    }

    return WEXITSTATUS(result);
}
