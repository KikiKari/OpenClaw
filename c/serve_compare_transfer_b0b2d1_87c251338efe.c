// abstraction-provenance: {"artifact_sha256": "bbb55c3cebd241bc909ceb05a9e6d9ba67ecd9e2c42256a2641caf09c77dd00d", "source_sha256": "b0b2d14634c78d492d814989a9bf887ffef50ac058176565e0d55191bb8ac787", "target_language": "c"}
// serve_compare_transfer.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway2:scripts/serve_compare_transfer.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <limits.h>
#include <errno.h>

#define COMPARE_DIR "/home/openclaw/.openclaw/workspace/vscode/compare"
#define TRANSFER_DIR "/home/openclaw/.openclaw/workspace/vscode/compare/transfer"
#define HOST_IP "89.58.15.220"
#define PORT "80"

// Hilfsfunktion: Gibt den absoluten Pfad der ausführbaren Datei zurück
char* get_self_path() {
    char* self_path = malloc(PATH_MAX);
    if (!self_path) {
        perror("malloc");
        exit(EXIT_FAILURE);
    }
    ssize_t len = readlink("/proc/self/exe", self_path, PATH_MAX - 1);
    if (len == -1) {
        perror("readlink");
        free(self_path);
        exit(EXIT_FAILURE);
    }
    self_path[len] = '\0';
    return self_path;
}

// Hilfsfunktion: Überprüft, ob zwei Pfade identisch sind
int paths_equal(const char* a, const char* b) {
    char resolved_a[PATH_MAX], resolved_b[PATH_MAX];
    return realpath(a, resolved_a) && realpath(b, resolved_b) && strcmp(resolved_a, resolved_b) == 0;
}

// Hilfsfunktion: Extrahiert den Dateinamen aus einem Pfad
const char* basename(const char* path) {
    const char* last_slash = strrchr(path, '/');
    return last_slash ? last_slash + 1 : path;
}

// Sammelt alle regulären Dateien im COMPARE_DIR (außer sich selbst)
char** collect_files(size_t* count) {
    DIR* dir = opendir(COMPARE_DIR);
    if (!dir) {
        if (errno == ENOENT) {
            fprintf(stderr, "Keine Dateien in %s gefunden.\n", COMPARE_DIR);
            exit(1);
        } else {
            perror("opendir");
            exit(EXIT_FAILURE);
        }
    }

    struct dirent* entry;
    char** files = NULL;
    *count = 0;

    // Zuerst sammeln
    while ((entry = readdir(dir))) {
        if (entry->d_type != DT_REG) continue;

        char path[PATH_MAX];
        snprintf(path, sizeof(path), "%s/%s", COMPARE_DIR, entry->d_name);

        // Selbst ausschließen
        char* self_path = get_self_path();
        if (paths_equal(path, self_path)) {
            free(self_path);
            continue;
        }
        free(self_path);

        files = realloc(files, (*count + 1) * sizeof(char*));
        if (!files) {
            perror("realloc");
            exit(EXIT_FAILURE);
        }
        files[*count] = strdup(path);
        if (!files[*count]) {
            perror("strdup");
            exit(EXIT_FAILURE);
        }
        (*count)++;
    }
    closedir(dir);

    // Sortieren mittels system("sort")
    if (*count > 0) {
        // Erstelle temporäre Datei mit Null-terminierten Pfaden
        FILE* tmpf = tmpfile();
        if (!tmpf) {
            perror("tmpfile");
            exit(EXIT_FAILURE);
        }
        for (size_t i = 0; i < *count; i++) {
            fwrite(files[i], 1, strlen(files[i]) + 1, tmpf);
        }
        fflush(tmpf);

        // Sortiere mit sort -z
        FILE* sorted = popen("sort -z", "w");
        if (!sorted) {
            perror("popen sort");
            exit(EXIT_FAILURE);
        }
        rewind(tmpf);
        char c;
        while (fread(&c, 1, 1, tmpf) == 1) {
            fwrite(&c, 1, 1, sorted);
        }
        pclose(sorted);
        fclose(tmpf);

        // Neue temporäre Datei zum Lesen öffnen
        tmpf = tmpfile();
        if (!tmpf) {
            perror("tmpfile");
            exit(EXIT_FAILURE);
        }
        sorted = popen("sort -z", "r");
        if (!sorted) {
            perror("popen sort");
            exit(EXIT_FAILURE);
        }
        while ((c = fgetc(sorted)) != EOF) {
            fputc(c, tmpf);
        }
        pclose(sorted);
        rewind(tmpf);

        // Geordnete Liste neu einlesen
        for (size_t i = 0; i < *count; i++) {
            free(files[i]);
            size_t len = 0;
            char* line = NULL;
            ssize_t read = getdelim(&line, &len, '\0', tmpf);
            if (read == -1) break;
            line[read - 1] = '\0'; // entferne abschließendes \0
            files[i] = line;
        }
        fclose(tmpf);
    }

    return files;
}

int main() {
    char* self_path = get_self_path();
    size_t file_count;
    char** files = collect_files(&file_count);

    if (file_count == 0) {
        fprintf(stderr, "Keine Dateien in %s gefunden.\n", COMPARE_DIR);
        free(self_path);
        exit(1);
    }

    printf("\nBereitgestellte Dateien aus %s:\n", COMPARE_DIR);
    for (size_t i = 0; i < file_count; i++) {
        printf("- %s\n", basename(files[i]));
    }

    printf("\nCopy/Paste auf anderem Gateway (Download nach %s):\n", TRANSFER_DIR);
    for (size_t i = 0; i < file_count; i++) {
        const char* file = basename(files[i]);
        printf("curl -fL --retry 3 --connect-timeout 10 -o %s/%s http://%s:%s/%s\n",
               TRANSFER_DIR, file, HOST_IP, PORT, file);
    }

    printf("\nServer auf Port %s aktiv. Beenden mit STRG+C.\n\n", PORT);

    // In das Verzeichnis wechseln und HTTP-Server starten
    if (chdir(COMPARE_DIR) != 0) {
        perror("chdir");
        exit(EXIT_FAILURE);
    }

    // Python-HTTP-Server starten
    execlp("python3", "python3", "-m", "http.server", PORT, "--bind", "0.0.0.0", (char*)NULL);

    // Falls execlp fehlschlägt
    perror("execlp");
    exit(EXIT_FAILURE);
}
