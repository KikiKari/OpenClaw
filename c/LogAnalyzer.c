// abstraction-provenance: {"artifact_sha256": "0f9ef49029737f1e8f07886bd290155fc3e5f37032585fbcc69f2ba361114819", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "c"}
// LogAnalyzer.fs — portiert nach c
// Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <regex.h>

// OpenClaw log analyzer (C) — parses gateway access logs from stdin

int main() {
    regex_t regex;
    const char *pattern = "^([^[:space:]]+)[[:space:]]+(INFO|WARN|ERROR)[[:space:]]+([^[:space:]]+)[[:space:]]+(.+)$";
    regcomp(&regex, pattern, REG_EXTENDED);

    char line[1024];
    int counts[3] = {0}; // Index: 0=INFO, 1=WARN, 2=ERROR
    const char *levels[] = {"INFO", "WARN", "ERROR"};
    const int ERROR_IDX = 2, INFO_IDX = 0, WARN_IDX = 1;

    while (fgets(line, sizeof(line), stdin)) {
        // Remove newline
        size_t len = strlen(line);
        if (len > 0 && line[len-1] == '\n') line[len-1] = '\0';

        regmatch_t matches[5];
        if (regexec(&regex, line, 5, matches, 0) == 0) {
            char level[6];
            int level_idx = -1;
            strncpy(level, line + matches[2].rm_so, matches[2].rm_eo - matches[2].rm_so);
            level[matches[2].rm_eo - matches[2].rm_so] = '\0';

            if (strcmp(level, "INFO") == 0) level_idx = INFO_IDX;
            else if (strcmp(level, "WARN") == 0) level_idx = WARN_IDX;
            else if (strcmp(level, "ERROR") == 0) level_idx = ERROR_IDX;

            if (level_idx != -1) {
                counts[level_idx]++;
                if (level_idx == ERROR_IDX) {
                    // Extract timestamp, source, message
                    char timestamp[32], source[64], message[512];
                    strncpy(timestamp, line + matches[1].rm_so, matches[1].rm_eo - matches[1].rm_so);
                    timestamp[matches[1].rm_eo - matches[1].rm_so] = '\0';
                    strncpy(source, line + matches[3].rm_so, matches[3].rm_eo - matches[3].rm_so);
                    source[matches[3].rm_eo - matches[3].rm_so] = '\0';
                    strncpy(message, line + matches[4].rm_so, matches[4].rm_eo - matches[4].rm_so);
                    message[matches[4].rm_eo - matches[4].rm_so] = '\0';
                    printf("⚠ %s [%s] %s\n", timestamp, source, message);
                }
            }
        }
    }

    regfree(&regex);

    printf("\n--- Summary ---\n");
    printf("ERROR: %d\n", counts[ERROR_IDX]);
    printf("INFO: %d\n", counts[INFO_IDX]);
    printf("WARN: %d\n", counts[WARN_IDX]);

    return 0;
}
