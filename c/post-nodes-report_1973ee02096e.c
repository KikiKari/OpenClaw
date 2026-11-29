// abstraction-provenance: {"artifact_sha256": "c1b4b2a09036b38a2e24643a91e308be37ec52028bcf47379d11f7eb76336a72", "source_sha256": "04afaeaf031d1de3a9c71606dba8c1d6ea78b3b575d8ecf94af9256d4dc3886d", "target_language": "c"}
// post-nodes-report.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:scripts/post-nodes-report.js
// auch in: OpenClaw@gateway2:scripts/post-nodes-report.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define DASHBOARD_PATH "../dashboards/nodes-overview.md"
#define REPORT_LOG "../logs/nodes-report.log"

// Farbcodes
#define GREEN "\033[32m"
#define YELLOW "\033[33m"
#define RED "\033[31m"
#define RESET "\033[0m"

void postReport() {
    FILE *file;
    char *content = NULL;
    long file_size;
    
    // Dashboard-Datei lesen
    file = fopen(DASHBOARD_PATH, "rb");
    if (!file) {
        fprintf(stderr, "%s❌ Fehler beim Lesen der Dashboard-Datei:%s %s\n", RED, RESET, strerror(errno));
        return;
    }
    
    // Dateigröße ermitteln
    fseek(file, 0, SEEK_END);
    file_size = ftell(file);
    rewind(file);
    
    // Speicher für Inhalt reservieren
    content = malloc(file_size + 1);
    if (!content) {
        fprintf(stderr, "%s❌ Fehler bei der Speicherallokation:%s %s\n", RED, RESET, strerror(errno));
        fclose(file);
        return;
    }
    
    // Dateiinhalt lesen
    fread(content, 1, file_size, file);
    content[file_size] = '\0';
    fclose(file);
    
    // Zeilenumbrüche escapen für JSON
    char *escaped_content = malloc(file_size * 2 + 1);
    if (!escaped_content) {
        fprintf(stderr, "%s❌ Fehler bei der Speicherallokation:%s %s\n", RED, RESET, strerror(errno));
        free(content);
        return;
    }
    
    int j = 0;
    for (int i = 0; i < file_size; i++) {
        if (content[i] == '\n') {
            escaped_content[j++] = '\\';
            escaped_content[j++] = 'n';
        } else if (content[i] == '"') {
            escaped_content[j++] = '\\';
            escaped_content[j++] = '"';
        } else {
            escaped_content[j++] = content[i];
        }
    }
    escaped_content[j] = '\0';
    
    // Kommando zum Senden der Nachricht erstellen
    char command[8192];
    snprintf(command, sizeof(command), 
             "openclaw message send --target=main --message \"%s\"", 
             escaped_content);
    
    // Nachricht senden
    int result = system(command);
    
    // Aktuelle Zeit für Log
    time_t now = time(NULL);
    struct tm *tm_info = localtime(&now);
    char timestamp[64];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
    
    if (result == 0) {
        printf("%s✅ Report erfolgreich im 'main'-Channel gepostet.%s\n", GREEN, RESET);
        
        // Erfolg ins Log schreiben
        file = fopen(REPORT_LOG, "a");
        if (file) {
            fprintf(file, "[%s] Report posted.\n", timestamp);
            fclose(file);
        }
    } else {
        fprintf(stderr, "%s❌ Fehler beim Senden der Nachricht:%s\n", RED, RESET);
        
        // Fehler ins Log schreiben
        file = fopen(REPORT_LOG, "a");
        if (file) {
            fprintf(file, "[%s] Failed to post: Command failed with exit code %d\n", timestamp, result);
            fclose(file);
        }
    }
    
    free(content);
    free(escaped_content);
}

int main() {
    printf("%s📤 Sende Nodes-Übersicht in 'main'...%s\n", YELLOW, RESET);
    postReport();
    return 0;
}
