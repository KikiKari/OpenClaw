// abstraction-provenance: {"artifact_sha256": "b1c7991f27c09e9b5393cf373aa5b5e0f28cd7763d5191b00aaf713a493125f2", "source_sha256": "77eca70a7a8f9c0ff8dc240b14d8c37999854c241e031b8167e1fcd650cbd334", "target_language": "c"}
// install_cron.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/install_cron.py
// auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/install_cron.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <fcntl.h>

#define CRON_JOB "# DB Maintainer - Alle 30 Minuten\n*/30 * * * * cd /home/openclaw/.openclaw/workspace && python3 skills/db-maintainer/scripts/db_maintainer.py >> logs/db-maintainer/cron.log 2>&1"

const char* WORKSPACE = "/home/openclaw/.openclaw/workspace";
const char* CRON_FILE = "/home/openclaw/.openclaw/workspace/crons/db-maintainer.cron";
const char* JOBS_JSON = "/home/openclaw/.openclaw/workspace/.openclaw/cron/jobs.json";

void create_directories() {
    char dir_path[512];
    snprintf(dir_path, sizeof(dir_path), "%s/crons", WORKSPACE);
    
    mkdir(dir_path, 0755);
}

int file_exists(const char* path) {
    return access(path, F_OK) == 0;
}

void write_cron_file() {
    FILE* f = fopen(CRON_FILE, "w");
    if (f == NULL) {
        perror("Fehler beim Öffnen der Cron-Datei");
        exit(1);
    }
    
    fprintf(f, "%s\n", CRON_JOB);
    fclose(f);
}

void update_jobs_json() {
    if (!file_exists(JOBS_JSON)) {
        return;
    }
    
    // Lese die vorhandene JSON-Datei
    FILE* f = fopen(JOBS_JSON, "r");
    if (f == NULL) {
        perror("Fehler beim Lesen der jobs.json");
        return;
    }
    
    // Bestimme die Dateigröße
    fseek(f, 0, SEEK_END);
    long fsize = ftell(f);
    fseek(f, 0, SEEK_SET);
    
    // Allokiere Speicher und lese den Inhalt
    char* content = malloc(fsize + 1);
    fread(content, 1, fsize, f);
    content[fsize] = '\0';
    fclose(f);
    
    // Einfache String-Manipulation zur Aktualisierung des JSON-Inhalts
    // In einer echten Implementierung würde man eine JSON-Bibliothek verwenden
    char* new_content = malloc(fsize + 512);
    
    // Entferne letzte schließende Klammer und füge neuen Eintrag hinzu
    char* last_brace = strrchr(content, '}');
    if (last_brace != NULL) {
        *last_brace = '\0';
        snprintf(new_content, fsize + 512, 
                "%s,\n  \"db-maintainer\": {\n    \"schedule\": \"*/30 * * * *\",\n    \"command\": \"python3 skills/db-maintainer/scripts/db_maintainer.py\",\n    \"enabled\": true\n  }\n}", 
                content);
    } else {
        snprintf(new_content, fsize + 512, 
                "{\n  \"db-maintainer\": {\n    \"schedule\": \"*/30 * * * *\",\n    \"command\": \"python3 skills/db-maintainer/scripts/db_maintainer.py\",\n    \"enabled\": true\n  }\n}");
    }
    
    // Schreibe aktualisierten Inhalt zurück
    f = fopen(JOBS_JSON, "w");
    if (f == NULL) {
        perror("Fehler beim Schreiben der jobs.json");
        free(content);
        free(new_content);
        return;
    }
    
    fprintf(f, "%s", new_content);
    fclose(f);
    
    free(content);
    free(new_content);
}

int main() {
    create_directories();
    write_cron_file();
    
    printf("✅ Cron-Job installiert: %s\n", CRON_FILE);
    printf("   Füge zu crontab hinzu mit: crontab < crons/db-maintainer.cron\n");
    
    update_jobs_json();
    
    if (file_exists(JOBS_JSON)) {
        printf("✅ In OpenClaw cron registriert\n");
    }
    
    return 0;
}
