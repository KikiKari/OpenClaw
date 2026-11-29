// abstraction-provenance: {"artifact_sha256": "b039f0ac2dddf0b15378dc222023e64752023403032ccf1c83976f58ca6f115e", "source_sha256": "0a55a33f11db266892b50c887fd8d01783f387e3072c8c5b9ed86ca6788a8c52", "target_language": "c"}
// gen_tree.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:scripts/gen_tree.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#define ROOT "/workspace"
#define OUT "/workspace/important/openclaw-tree.txt"
#define MAX_DEPTH 6
#define MAX_PATH 4096

// Comparator function for qsort
static int compare_strings(const void *a, const void *b) {
    return strcmp(*(const char **)a, *(const char **)b);
}

// Function to collect directory entries
int collect(const char *path, const char *prefix, int depth, char ***lines, int *line_count, int *line_capacity) {
    DIR *dir;
    struct dirent *entry;
    char **entries = NULL;
    int entry_count = 0;
    int entry_capacity = 16;
    char full_path[MAX_PATH];
    
    // Allocate initial entries array
    entries = malloc(entry_capacity * sizeof(char*));
    if (!entries) return 0;
    
    dir = opendir(path);
    if (!dir) {
        free(entries);
        return 0;
    }
    
    // Read all entries
    while ((entry = readdir(dir)) != NULL) {
        // Skip "." and ".."
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        
        // Resize entries array if needed
        if (entry_count >= entry_capacity) {
            entry_capacity *= 2;
            char **temp = realloc(entries, entry_capacity * sizeof(char*));
            if (!temp) {
                closedir(dir);
                for (int i = 0; i < entry_count; i++) {
                    free(entries[i]);
                }
                free(entries);
                return 0;
            }
            entries = temp;
        }
        
        entries[entry_count] = strdup(entry->d_name);
        if (entries[entry_count]) {
            entry_count++;
        }
    }
    closedir(dir);
    
    // Sort entries
    qsort(entries, entry_count, sizeof(char*), compare_strings);
    
    // Process each entry
    for (int i = 0; i < entry_count; i++) {
        int is_last = (i == entry_count - 1);
        char *connector = is_last ? "└── " : "├── ";
        char *line = malloc(strlen(prefix) + strlen(connector) + strlen(entries[i]) + 2);
        if (!line) continue;
        
        sprintf(line, "%s%s%s", prefix, connector, entries[i]);
        
        // Add line to results
        if (*line_count >= *line_capacity) {
            *line_capacity *= 2;
            char **temp = realloc(*lines, *line_capacity * sizeof(char*));
            if (!temp) {
                free(line);
                break;
            }
            *lines = temp;
        }
        
        (*lines)[(*line_count)++] = line;
        
        // Build full path
        snprintf(full_path, sizeof(full_path), "%s/%s", path, entries[i]);
        
        // Check if it's a directory (and not a symlink) and within depth limit
        if (depth < MAX_DEPTH) {
            struct stat statbuf;
            if (stat(full_path, &statbuf) == 0 && S_ISDIR(statbuf.st_mode)) {
                // Check if it's not a symlink
                struct stat lstatbuf;
                if (lstat(full_path, &lstatbuf) == 0 && !S_ISLNK(lstatbuf.st_mode)) {
                    char *next_prefix = malloc(strlen(prefix) + 5);
                    if (next_prefix) {
                        sprintf(next_prefix, "%s%s", prefix, is_last ? "    " : "│   ");
                        collect(full_path, next_prefix, depth + 1, lines, line_count, line_capacity);
                        free(next_prefix);
                    }
                }
            }
        }
    }
    
    // Free entries
    for (int i = 0; i < entry_count; i++) {
        free(entries[i]);
    }
    free(entries);
    
    return 1;
}

int main() {
    char **lines = malloc(1024 * sizeof(char*));
    int line_count = 0;
    int line_capacity = 1024;
    time_t now;
    struct tm *timeinfo;
    char timestamp[64];
    
    if (!lines) {
        fprintf(stderr, "Memory allocation failed\n");
        return 1;
    }
    
    // Collect directory tree
    collect(ROOT, "", 1, &lines, &line_count, &line_capacity);
    
    // Get current time for header
    time(&now);
    timeinfo = localtime(&now);
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", timeinfo);
    
    // Create header
    char header[512];
    snprintf(header, sizeof(header),
             "# OpenClaw Workspace Tree\n"
             "# Generiert: %s\n"
             "# Befehl: tree -a -L 6 %s (emuliert via gen_tree.c)\n"
             "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n",
             timestamp, ROOT);
    
    // Write to file
    FILE *f = fopen(OUT, "w");
    if (!f) {
        perror("Failed to open output file");
        // Free allocated lines
        for (int i = 0; i < line_count; i++) {
            free(lines[i]);
        }
        free(lines);
        return 1;
    }
    
    // Write header
    fputs(header, f);
    fputs(".\n", f);
    
    // Write collected lines
    for (int i = 0; i < line_count; i++) {
        fputs(lines[i], f);
        fputc('\n', f);
    }
    
    fclose(f);
    
    // Calculate statistics
    int total_lines = line_count + 1; // +1 for the "." root line
    int content_size = strlen(header) + 2; // +2 for ".\n"
    for (int i = 0; i < line_count; i++) {
        content_size += strlen(lines[i]) + 1; // +1 for newline
    }
    
    printf("written %s: %d lines, %d bytes\n", OUT, total_lines, content_size);
    
    // Free allocated lines
    for (int i = 0; i < line_count; i++) {
        free(lines[i]);
    }
    free(lines);
    
    return 0;
}
