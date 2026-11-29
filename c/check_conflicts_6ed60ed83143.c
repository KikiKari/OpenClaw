// abstraction-provenance: {"artifact_sha256": "27e14da0ffbb4f25f7209de735450e8e3ea153de3b06880fd8d5204daf92c299", "source_sha256": "5d90ebcd250a3cb80a0de664d94397af7ec03343d9d9fa64a28a9a11ad880754", "target_language": "c"}
// check_conflicts.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/sync-utils/scripts/check_conflicts.py
// auch in: OpenClaw@gateway2:skills/sync-utils/scripts/check_conflicts.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <time.h>
#include <openssl/sha.h>

#define CLAWHUB_DIR "/home/openclaw/.openclaw/workspace/skills"
#define GIT_DIR "/home/openclaw/.openclaw/workspace/git/skills"
#define MAX_PATH 1024

// Structure to hold file information
typedef struct {
    char rel_path[MAX_PATH];
    char full_path[MAX_PATH];
    time_t mtime;
} FileInfo;

// Structure to hold conflict information
typedef struct {
    char file[MAX_PATH];
    char clawhub_modified[20];
    char git_modified[20];
    char newer[10];
} ConflictInfo;

// Structure to hold skill conflicts
typedef struct {
    char skill[256];
    ConflictInfo* conflicts;
    int count;
} SkillConflict;

/**
 * Calculate SHA256 hash of a file
 */
void get_file_hash(const char* filepath, unsigned char* hash) {
    FILE* file = fopen(filepath, "rb");
    if (!file) {
        memset(hash, 0, SHA256_DIGEST_LENGTH);
        return;
    }
    
    SHA256_CTX sha256;
    SHA256_Init(&sha256);
    
    unsigned char buffer[8192];
    size_t bytes;
    
    while ((bytes = fread(buffer, 1, sizeof(buffer), file)) > 0) {
        SHA256_Update(&sha256, buffer, bytes);
    }
    
    SHA256_Final(hash, &sha256);
    fclose(file);
}

/**
 * Compare two file hashes
 */
int compare_hashes(const unsigned char* hash1, const unsigned char* hash2) {
    return memcmp(hash1, hash2, SHA256_DIGEST_LENGTH) == 0;
}

/**
 * Get relative path from base directory
 */
void get_relative_path(const char* full_path, const char* base_dir, char* rel_path) {
    size_t base_len = strlen(base_dir);
    if (strlen(full_path) > base_len && strncmp(full_path, base_dir, base_len) == 0) {
        strcpy(rel_path, full_path + base_len + 1);
    } else {
        strcpy(rel_path, full_path);
    }
}

/**
 * Check if directory exists
 */
int dir_exists(const char* path) {
    DIR* dir = opendir(path);
    if (dir) {
        closedir(dir);
        return 1;
    }
    return 0;
}

/**
 * Recursively collect files from directory
 */
int collect_files(const char* base_dir, const char* current_dir, FileInfo* files, int* count) {
    DIR* dir = opendir(current_dir);
    if (!dir) return 0;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        if (strstr(entry->d_name, ".git") != NULL) continue;
        
        char full_path[MAX_PATH];
        snprintf(full_path, sizeof(full_path), "%s/%s", current_dir, entry->d_name);
        
        if (entry->d_type == DT_DIR) {
            collect_files(base_dir, full_path, files, count);
        } else if (entry->d_type == DT_REG) {
            struct stat st;
            if (stat(full_path, &st) == 0) {
                strcpy(files[*count].full_path, full_path);
                get_relative_path(full_path, base_dir, files[*count].rel_path);
                files[*count].mtime = st.st_mtime;
                (*count)++;
            }
        }
    }
    
    closedir(dir);
    return 1;
}

/**
 * Convert time_t to string
 */
void time_to_string(time_t time_val, char* buffer, size_t buffer_size) {
    struct tm* tm_info = localtime(&time_val);
    strftime(buffer, buffer_size, "%Y-%m-%d %H:%M:%S", tm_info);
}

/**
 * Check conflicts between ClawHub and Git
 */
void check_conflicts() {
    // Check if directories exist
    if (!dir_exists(CLAWHUB_DIR) || !dir_exists(GIT_DIR)) {
        printf("❌ ClawHub or Git directory does not exist!\n");
        return;
    }
    
    // Collect skills from both directories
    DIR* clawhub_root = opendir(CLAWHUB_DIR);
    DIR* git_root = opendir(GIT_DIR);
    
    if (!clawhub_root || !git_root) {
        printf("❌ Cannot open ClawHub or Git directory!\n");
        if (clawhub_root) closedir(clawhub_root);
        if (git_root) closedir(git_root);
        return;
    }
    
    // Simple approach: assume max 1000 skills
    char common_skills[1000][256];
    int skill_count = 0;
    
    // Find common skills (simplified approach)
    struct dirent* entry;
    while ((entry = readdir(clawhub_root)) != NULL) {
        if (entry->d_name[0] == '.') continue;
        if (entry->d_type == DT_DIR) {
            char git_skill_path[MAX_PATH];
            snprintf(git_skill_path, sizeof(git_skill_path), "%s/%s", GIT_DIR, entry->d_name);
            
            if (dir_exists(git_skill_path)) {
                strcpy(common_skills[skill_count], entry->d_name);
                skill_count++;
            }
        }
    }
    
    closedir(clawhub_root);
    closedir(git_root);
    
    printf("Prüfe %d Skills auf Konflikte...\n\n", skill_count);
    
    // Store all conflicts
    SkillConflict all_conflicts[1000];
    int total_conflicts = 0;
    
    // Process each common skill
    for (int i = 0; i < skill_count; i++) {
        char* skill = common_skills[i];
        char clawhub_skill_path[MAX_PATH];
        char git_skill_path[MAX_PATH];
        
        snprintf(clawhub_skill_path, sizeof(clawhub_skill_path), "%s/%s", CLAWHUB_DIR, skill);
        snprintf(git_skill_path, sizeof(git_skill_path), "%s/%s", GIT_DIR, skill);
        
        // Collect files from both locations
        FileInfo clawhub_files[1000];
        FileInfo git_files[1000];
        int clawhub_count = 0;
        int git_count = 0;
        
        collect_files(clawhub_skill_path, clawhub_skill_path, clawhub_files, &clawhub_count);
        collect_files(git_skill_path, git_skill_path, git_files, &git_count);
        
        // Find conflicting files
        ConflictInfo conflicts[1000];
        int conflict_count = 0;
        
        for (int c = 0; c < clawhub_count; c++) {
            for (int g = 0; g < git_count; g++) {
                if (strcmp(clawhub_files[c].rel_path, git_files[g].rel_path) == 0) {
                    // Compare file hashes
                    unsigned char clawhub_hash[SHA256_DIGEST_LENGTH];
                    unsigned char git_hash[SHA256_DIGEST_LENGTH];
                    
                    get_file_hash(clawhub_files[c].full_path, clawhub_hash);
                    get_file_hash(git_files[g].full_path, git_hash);
                    
                    if (!compare_hashes(clawhub_hash, git_hash)) {
                        // Files are different - potential conflict
                        ConflictInfo* conflict = &conflicts[conflict_count];
                        strcpy(conflict->file, clawhub_files[c].rel_path);
                        
                        time_to_string(clawhub_files[c].mtime, conflict->clawhub_modified, sizeof(conflict->clawhub_modified));
                        time_to_string(git_files[g].mtime, conflict->git_modified, sizeof(conflict->git_modified));
                        
                        if (clawhub_files[c].mtime > git_files[g].mtime) {
                            strcpy(conflict->newer, "clawhub");
                        } else {
                            strcpy(conflict->newer, "git");
                        }
                        
                        conflict_count++;
                    }
                    break;
                }
            }
        }
        
        if (conflict_count > 0) {
            strcpy(all_conflicts[total_conflicts].skill, skill);
            all_conflicts[total_conflicts].conflicts = malloc(conflict_count * sizeof(ConflictInfo));
            memcpy(all_conflicts[total_conflicts].conflicts, conflicts, conflict_count * sizeof(ConflictInfo));
            all_conflicts[total_conflicts].count = conflict_count;
            total_conflicts++;
        }
    }
    
    // Output results
    if (total_conflicts > 0) {
        printf("⚠️  KONFLIKTE GEFUNDEN:\n");
        printf("================================================================================\n");
        
        for (int i = 0; i < total_conflicts; i++) {
            printf("\n📦 Skill: %s\n", all_conflicts[i].skill);
            printf("----------------------------------------\n");
            
            for (int j = 0; j < all_conflicts[i].count; j++) {
                ConflictInfo* conflict = &all_conflicts[i].conflicts[j];
                printf("  📄 %s\n", conflict->file);
                printf("     ClawHub: %s\n", conflict->clawhub_modified);
                printf("     Git:     %s\n", conflict->git_modified);
                printf("     Neuer:   %s\n", conflict->newer);
                printf("\n");
            }
        }
        
        printf("================================================================================\n");
        printf("Gesamt: %d Skills mit Konflikten\n", total_conflicts);
        printf("\nNutze 'sync_utils/scripts/resolve_conflict.py' zum Auflösen.\n");
        
        // Free allocated memory
        for (int i = 0; i < total_conflicts; i++) {
            free(all_conflicts[i].conflicts);
        }
    } else {
        printf("✅ Keine Konflikte gefunden!\n");
        printf("Alle gemeinsamen Skills sind synchron.\n");
    }
}

/**
 * Hauptfunktion
 */
int main() {
    check_conflicts();
    return 0;
}
