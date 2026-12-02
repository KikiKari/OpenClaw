// abstraction-provenance: {"artifact_sha256": "88ecb094e6db25ec6a2c06574d10c25ece8f826edeb32cf16279bdf9f9a1559f", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "c"}
// backup_dbs.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <unistd.h>

#define MAX_PATH 1024

int main() {
    char *workspace = getenv("OPENCLAW_WORKSPACE");
    if (workspace == NULL) {
        workspace = "/workspace";
    }
    
    // Create backup directory path
    char backup_dir[MAX_PATH];
    snprintf(backup_dir, sizeof(backup_dir), "%s/db/backups", workspace);
    
    // Ensure backup_dir exists - create parent directories if needed
    char dir_path[MAX_PATH];
    snprintf(dir_path, sizeof(dir_path), "%s/db", workspace);
    mkdir(dir_path, 0755);
    snprintf(dir_path, sizeof(dir_path), "%s/db/backups", workspace);
    mkdir(dir_path, 0755);
    
    // Get timestamp
    time_t now = time(NULL);
    struct tm *tm_now = localtime(&now);
    char timestamp[32];
    strftime(timestamp, sizeof(timestamp), "%Y-%m-%d_%H-%M", tm_now);
    
    // Backup databases
    const char *db_names[] = {"docs.db", "tree.db"};
    int num_dbs = sizeof(db_names) / sizeof(db_names[0]);
    
    for (int i = 0; i < num_dbs; i++) {
        char src[MAX_PATH];
        snprintf(src, sizeof(src), "%s/%s", workspace, db_names[i]);
        
        // Check if source file exists
        if (access(src, F_OK) == 0) {
            char dest[MAX_PATH];
            snprintf(dest, sizeof(dest), "%s/%s_%s.bak", backup_dir, timestamp, db_names[i]);
            
            // Copy file
            FILE *src_file = fopen(src, "rb");
            FILE *dest_file = fopen(dest, "wb");
            
            if (src_file && dest_file) {
                char buffer[8192];
                size_t bytes;
                
                while ((bytes = fread(buffer, 1, sizeof(buffer), src_file)) > 0) {
                    fwrite(buffer, 1, bytes, dest_file);
                }
                
                fclose(src_file);
                fclose(dest_file);
                
                printf("Backup created: %s\n", dest);
            } else {
                if (src_file) fclose(src_file);
                if (dest_file) fclose(dest_file);
                printf("Failed to copy: %s\n", src);
            }
        } else {
            printf("Source db not found: %s\n", src);
        }
    }
    
    return 0;
}
