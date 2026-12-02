// abstraction-provenance: {"artifact_sha256": "a1fbf0276b485fcaa035776e7d1176c1864aa42ce872a8b7b1b9e6687952b582", "source_sha256": "a31945a81504b911c77559a9bed77b74bf3d3be4f62892c7c85a3398598ddd53", "target_language": "c"}
// db_maintainer_mod.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_mod.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

/*
 * Database Maintainer Sub-Agent
 * Automatisierte Datenbank-Wartung mit 30-Minuten-Checks, stuendlichen Backups
 * (3 Tage Aufbewahrung), band-tree-Befehlsausfuehrung fuer
 * important/openclaw-tree.txt
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <errno.h>
#include <sys/stat.h>
#include <sys/types.h>

#define WORKSPACE     "/workspace"
#define DB_DIR        WORKSPACE "/db"
#define BACKUP_DIR    DB_DIR "/backups"
#define LOG_DIR       WORKSPACE "/logs/db-maintainer"
#define IMPORTANT_DIR WORKSPACE "/important"

#define PATH_MAX_LEN  4096

/* Entspricht Path.mkdir(parents=True, exist_ok=True) */
static int mkdir_p(const char *path)
{
    char tmp[PATH_MAX_LEN];
    size_t len = strlen(path);
    char *p;

    if (len == 0 || len >= sizeof(tmp))
        return -1;

    memcpy(tmp, path, len + 1);

    if (tmp[len - 1] == '/')
        tmp[len - 1] = '\0';

    for (p = tmp + 1; *p != '\0'; p++) {
        if (*p == '/') {
            *p = '\0';
            if (mkdir(tmp, 0777) != 0 && errno != EEXIST)
                return -1;
            *p = '/';
        }
    }

    if (mkdir(tmp, 0777) != 0 && errno != EEXIST)
        return -1;

    return 0;
}

/* Einfacher Logger mit Datei-Ausgabe */
typedef struct {
    char log_file[PATH_MAX_LEN];
} Logger;

static void logger_init(Logger *self)
{
    time_t now = time(NULL);
    struct tm tmv;
    char today[16];

    localtime_r(&now, &tmv);
    strftime(today, sizeof(today), "%Y-%m-%d", &tmv);

    snprintf(self->log_file, sizeof(self->log_file),
             "%s/%s.log", LOG_DIR, today);
}

static void logger_log(Logger *self, const char *level, const char *message)
{
    time_t now = time(NULL);
    struct tm tmv;
    char timestamp[32];
    FILE *f;

    localtime_r(&now, &tmv);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d %H:%M:%S", &tmv);

    printf("[%s] [%s] %s\n", timestamp, level, message);

    f = fopen(self->log_file, "a");
    if (f != NULL) {
        fprintf(f, "[%s] [%s] %s\n", timestamp, level, message);
        fclose(f);
    }
}

int main(void)
{
    Logger logger;

    /* Verzeichnisse erstellen */
    if (mkdir_p(BACKUP_DIR) != 0) {
        fprintf(stderr, "Konnte Verzeichnis nicht erstellen: %s\n", BACKUP_DIR);
        return 1;
    }
    if (mkdir_p(LOG_DIR) != 0) {
        fprintf(stderr, "Konnte Verzeichnis nicht erstellen: %s\n", LOG_DIR);
        return 1;
    }

    logger_init(&logger);

    return 0;
}
