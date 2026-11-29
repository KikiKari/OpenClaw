// abstraction-provenance: {"artifact_sha256": "a8290459676b829b72fa878e0ea40da59e853f3b0e4fbbe7fced1a98e93d0c64", "source_sha256": "8621f6f7e524474de82b3d877ee62bbcbd9fa3b247b69c437b063b71fa995f5a", "target_language": "c"}
// ops-hub-heartbeat.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:scripts/ops-hub-heartbeat.js
// auch in: OpenClaw@gateway2:scripts/ops-hub-heartbeat.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifdef _WIN32
#include <windows.h>
#else
#include <unistd.h>
#endif

// Funktion zum Lesen einer Datei in einen String
char* read_file(const char* filename) {
    FILE *file = fopen(filename, "r");
    if (!file) {
        perror("❌ Konnte Datei nicht öffnen");
        return NULL;
    }

    // Positionieren am Ende der Datei, um die Größe zu ermitteln
    if (fseek(file, 0, SEEK_END) != 0) {
        perror("❌ Fehler beim Positionieren in der Datei");
        fclose(file);
        return NULL;
    }

    long file_size = ftell(file);
    if (file_size < 0) {
        perror("❌ Fehler beim Ermitteln der Dateigröße");
        fclose(file);
        return NULL;
    }

    // Zurück zum Anfang der Datei
    if (fseek(file, 0, SEEK_SET) != 0) {
        perror("❌ Fehler beim Positionieren in der Datei");
        fclose(file);
        return NULL;
    }

    // Speicher für den Inhalt reservieren (+1 für das Null-Terminator-Zeichen)
    char *content = malloc(file_size + 1);
    if (!content) {
        fprintf(stderr, "❌ Fehler bei der Speicherallokation\n");
        fclose(file);
        return NULL;
    }

    // Dateiinhalt einlesen
    size_t bytes_read = fread(content, 1, file_size, file);
    if (bytes_read < file_size && !feof(file)) {
        perror("❌ Fehler beim Lesen der Datei");
        free(content);
        fclose(file);
        return NULL;
    }

    content[bytes_read] = '\0'; // Nullterminierung hinzufügen
    fclose(file);
    return content;
}

// Funktion zum Schreiben eines Strings in eine Datei
int write_file(const char* filename, const char* content) {
    FILE *file = fopen(filename, "w");
    if (!file) {
        perror("❌ Konnte Datei nicht schreiben");
        return -1;
    }

    if (fputs(content, file) == EOF) {
        perror("❌ Fehler beim Schreiben der Datei");
        fclose(file);
        return -1;
    }

    fclose(file);
    return 0;
}

// Funktion zum Ersetzen eines Musters in einem String
char* replace_pattern(const char* original, const char* pattern, const char* replacement) {
    char *result;
    char *insert_point;
    const char *tmp = original;
    size_t pattern_len = strlen(pattern);
    size_t replacement_len = strlen(replacement);
    size_t count = 0;

    // Zählen wie oft das Suchmuster vorkommt
    while ((tmp = strstr(tmp, pattern))) {
        count++;
        tmp += pattern_len;
    }

    // Speicher für das Ergebnis reservieren
    size_t result_len = strlen(original) + (replacement_len - pattern_len) * count + 1;
    result = malloc(result_len);

    if (!result) {
        fprintf(stderr, "❌ Fehler bei der Speicherallokation\n");
        return NULL;
    }

    char *current_result_pos = result;
    const char *current_original_pos = original;
    while (count--) {
        insert_point = strstr(current_original_pos, pattern);
        size_t copy_len = insert_point - current_original_pos;
        strncpy(current_result_pos, current_original_pos, copy_len);
        current_result_pos += copy_len;
        strcpy(current_result_pos, replacement);
        current_result_pos += replacement_len;
        current_original_pos = insert_point + pattern_len;
    }
    strcpy(current_result_pos, current_original_pos);
    return result;
}

// Funktion zur Formatierung der aktuellen Zeit als String
void get_current_time_str(char* buffer, size_t buffer_size) {
    time_t rawtime;
    struct tm *timeinfo;

    time(&rawtime);
    timeinfo = localtime(&rawtime);

    // Format: DD.MM.YYYY, HH:MM:SS (europäische Zeit)
    strftime(buffer, buffer_size, "%d.%m.%Y, %H:%M:%S", timeinfo);
}

// Hauptfunktion zur Aktualisierung des Heartbeats
void update_heartbeat(const char* status_path) {
    char* content = read_file(status_path);
    if (!content) {
        return;
    }

    char now[100];
    get_current_time_str(now, sizeof(now));

    // Erstellen des zu ersetzenden Textes
    char old_line[200];
    snprintf(old_line, sizeof(old_line), "(Letzter Heartbeat:) [^\\n]*");

    char new_line[200];
    snprintf(new_line, sizeof(new_line), "(Letzter Heartbeat:) %s", now);

    char* updated_content = replace_pattern(content, "(Letzter Heartbeat:) [^", new_line); // Simplified placeholder for regex-like behavior
    if (!updated_content) {
        free(content);
        return;
    }

    if (write_file(status_path, updated_content) == 0) {
        printf("✅ Heartbeat aktualisiert: %s\n", now);
    }

    free(updated_content);
    free(content);
}

int main(int argc, char *argv[]) {
    // Pfad zur status.md-Datei bestimmen
    const char* base_dir = "../docs/ops-hub/";
    const char* filename = "status.md";
    
    // Maximale Pfadlänge annehmen
    char status_path[512];
    snprintf(status_path, sizeof(status_path), "%s%s", base_dir, filename);

    update_heartbeat(status_path);
    return 0;
}
