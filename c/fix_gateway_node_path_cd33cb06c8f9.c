// abstraction-provenance: {"artifact_sha256": "eaca0196836385161fab95710523027f69e43d21c997b92be8766b032a7b4182", "source_sha256": "04518825207cd6ef771c2d840daf0a025f3144f4e384f1d13b46e016570f59df", "target_language": "c"}
// fix_gateway_node_path.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway1:scripts/fix_gateway_node_path.sh
// auch in: OpenClaw@gateway2:scripts/fix_gateway_node_path.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <fcntl.h>

#define SERVICE_FILE "/etc/systemd/system/openclaw-gateway.service"
#define BACKUP_SUFFIX "_backup-"
#define OLD_NODE_PATH "/home/openclaw/.nvm/versions/node/v22.22.2/bin/node"
#define NEW_NODE_PATH "/usr/bin/node"

int file_exists(const char *filename) {
    struct stat buffer;
    return (stat(filename, &buffer) == 0);
}

int copy_file(const char *src, const char *dst) {
    int src_fd, dst_fd;
    char buffer[4096];
    ssize_t bytes;

    src_fd = open(src, O_RDONLY);
    if (src_fd == -1) {
        perror("Fehler beim Öffnen der Quelldatei");
        return -1;
    }

    dst_fd = open(dst, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (dst_fd == -1) {
        perror("Fehler beim Erstellen der Zieldatei");
        close(src_fd);
        return -1;
    }

    while ((bytes = read(src_fd, buffer, sizeof(buffer))) > 0) {
        if (write(dst_fd, buffer, bytes) != bytes) {
            perror("Fehler beim Schreiben in die Zieldatei");
            close(src_fd);
            close(dst_fd);
            return -1;
        }
    }

    close(src_fd);
    close(dst_fd);
    return 0;
}

char* generate_backup_filename() {
    static char backup_name[256];
    time_t t = time(NULL);
    struct tm *tm_info = localtime(&t);
    char timestamp[32];
    
    strftime(timestamp, sizeof(timestamp), "%Y%m%d_%H%M%S", tm_info);
    snprintf(backup_name, sizeof(backup_name), "%s%s%s", SERVICE_FILE, BACKUP_SUFFIX, timestamp);
    
    return backup_name;
}

int replace_in_file(const char *filename, const char *old_str, const char *new_str) {
    FILE *file = fopen(filename, "r");
    if (!file) {
        perror("Fehler beim Öffnen der Datei zum Lesen");
        return -1;
    }

    // Temporäre Datei erstellen
    char temp_filename[] = "/tmp/service_temp_XXXXXX";
    int temp_fd = mkstemp(temp_filename);
    if (temp_fd == -1) {
        perror("Fehler beim Erstellen der temporären Datei");
        fclose(file);
        return -1;
    }

    char buffer[4096];
    size_t old_len = strlen(old_str);
    size_t new_len = strlen(new_str);
    char *pos;

    while (fgets(buffer, sizeof(buffer), file)) {
        pos = buffer;
        while ((pos = strstr(pos, old_str)) != NULL) {
            // Alles vor dem Fundort schreiben
            *pos = '\0';
            write(temp_fd, buffer, strlen(buffer));
            // Neue Zeichenkette schreiben
            write(temp_fd, new_str, new_len);
            // Rest der Zeile verarbeiten
            pos += old_len;
            write(temp_fd, pos, strlen(pos));
            break;
        }
        if (strstr(buffer, old_str) == NULL) {
            write(temp_fd, buffer, strlen(buffer));
        }
    }

    fclose(file);
    close(temp_fd);

    // Temporäre Datei an Originalort kopieren
    if (copy_file(temp_filename, filename) != 0) {
        unlink(temp_filename);
        return -1;
    }

    unlink(temp_filename);
    return 0;
}

int main() {
    // Prüfen ob Service-Datei existiert
    if (!file_exists(SERVICE_FILE)) {
        fprintf(stderr, "Service-Datei %s nicht gefunden\n", SERVICE_FILE);
        return 1;
    }

    // Backup der originalen Service-Datei
    char *backup_filename = generate_backup_filename();
    printf("Erstelle Backup: %s\n", backup_filename);
    
    if (copy_file(SERVICE_FILE, backup_filename) != 0) {
        fprintf(stderr, "Backup konnte nicht erstellt werden\n");
        return 1;
    }

    // Korrektur des Node.js Pfads in der Service-Datei
    printf("Aktualisiere Node.js Pfad...\n");
    if (replace_in_file(SERVICE_FILE, OLD_NODE_PATH, NEW_NODE_PATH) != 0) {
        fprintf(stderr, "Fehler beim Aktualisieren des Node.js Pfads\n");
        return 1;
    }

    // Service neu laden und neu starten
    printf("Lade systemd Konfiguration neu...\n");
    int result = system("systemctl daemon-reload");
    if (result != 0) {
        fprintf(stderr, "Fehler beim Neuladen der systemd Konfiguration\n");
        return 1;
    }

    printf("Starte openclaw-gateway neu...\n");
    result = system("systemctl restart openclaw-gateway");
    if (result != 0) {
        fprintf(stderr, "Fehler beim Neustarten des Services\n");
        return 1;
    }

    // Status prüfen
    printf("Zeige Service-Status:\n");
    result = system("systemctl status openclaw-gateway --no-pager");
    
    return (result == 0) ? 0 : 1;
}
