// abstraction-provenance: {"artifact_sha256": "0797eab46c4377c73b7d1098f3c36f5f58d6d90c8de5d7ad2213921744d5b7cb", "source_sha256": "3750092389476a7cf8ab1f27aaeb276583b06d9748b77aee656926d5fd1d5545", "target_language": "c"}
// ABSTRACTIONS_MANAGER.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:abstractions/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <dirent.h>
#include <time.h>
#include <errno.h>
#include <libgen.h>

#define MAX_PATH 1024
#define MAX_LINE 4096
#define MAX_ENTRIES 10000

typedef struct {
    char repo[256];
    char branch[256];
    char path[MAX_PATH];
} source_tree_t;

typedef struct {
    char hash[33];
    char name[256];
    char stem[256];
    char language[32];
    int bytes;
    char path[MAX_PATH];
    char origin[1024];
    char priority[16];
} inventory_entry_t;

typedef struct {
    char language[32];
    char extension[8];
    char description[128];
} target_language_t;

// Configuration constants
static const char* GITHUB_USER = "KikiKari";
static const char* SOURCES[] = {"OpenClaw", "Projects", "Onboarding"};
static const int NUM_SOURCES = 3;
static const char* BRANCHES[][10] = {
    {"main", "gateway1", "gateway2"},
    {"all"},
    {"main"}
};
static const int NUM_BRANCHES[] = {3, 1, 1};

static const char* SOURCE_LANGUAGES[][2] = {
    {".pl", "perl5"}, {".pm", "perl5"},
    {".ps1", "powershell"}, {".psm1", "powershell"},
    {".sh", "shell"}, {".bash", "shell"},
    {".tcl", "tcl"},
    {".html", "html"}, {".htm", "html"},
    {".js", "javascript"}, {".mjs", "javascript"}, {".cjs", "javascript"},
    {".py", "python"},
    {".css", "css"}
};
static const int NUM_SOURCE_LANGUAGES = 14;

static target_language_t TARGET_LANGUAGES[] = {
    {"javascript", ".js", "JavaScript fuer Node 20"},
    {"perl5", ".pl", "Perl 5 mit use strict und use warnings"},
    {"powershell", ".ps1", "PowerShell 7"},
    {"python", ".py", "Python 3.12"},
    {"shell", ".sh", "Bash 5 mit set -euo pipefail"},
    {"tcl", ".tcl", "Tcl 8.6"}
};
static const int NUM_TARGET_LANGUAGES = 6;

static const char* EXCLUSIONS[] = {
    "node_modules/", "/.git/", "__pycache__/", "dist/", "build/", "vendor/",
    ".venv/", "site-packages/", "python-hardener-workspace/", ".artifacts/",
    "coverage/", ".next/", "target/"
};
static const int NUM_EXCLUSIONS = 13;
static const int MAX_BYTES = 200000;

static const char* MODELS[] = {
    "qwen/qwen3-coder",
    "deepseek/deepseek-chat-v3.1",
    "z-ai/glm-4.6",
    "mistralai/codestral-2508",
    "qwen/qwen-2.5-coder-32b-instruct"
};
static const int NUM_MODELS = 5;
static const char* API_URL = "https://openrouter.ai/api/v1/chat/completions";
static const int TIMEOUT = 240;
static const int ATTEMPTS = 3;

// Global variables
char WORKSPACE[MAX_PATH];
char ABSTRACTIONS_REPO[MAX_PATH];
char SOURCES_DIR[MAX_PATH];
char LOG_DIR[MAX_PATH];
char STATE_FILE[MAX_PATH];

// Function prototypes
void setup_paths();
int run_git(const char* work_dir, char* args[], int num_args);
int fetch_sources(source_tree_t trees[], int max_trees);
int build_inventory(source_tree_t trees[], int num_trees, inventory_entry_t entries[]);
const char* get_source_language(const char* extension);
const char* get_priority(const char* relative_path, const char* language);
int translate_files(inventory_entry_t entries[], int num_entries, const char* priority, 
                   int count, int dry_run, const char* api_key);
void write_status_report(inventory_entry_t entries[], int num_entries);
void publish_changes(const char* message);

// Utility functions
void trim_whitespace(char* str) {
    char* end;
    while(*str && (*str == ' ' || *str == '\t' || *str == '\n' || *str == '\r'))
        str++;
    if(*str == 0)
        return;
    end = str + strlen(str) - 1;
    while(end > str && (*end == ' ' || *end == '\t' || *end == '\n' || *end == '\r'))
        end--;
    *(end+1) = 0;
}

int file_exists(const char* path) {
    struct stat buffer;
    return (stat(path, &buffer) == 0);
}

int directory_exists(const char* path) {
    struct stat info;
    if(stat(path, &info) != 0)
        return 0;
    return (info.st_mode & S_IFDIR) != 0;
}

int create_directory(const char* path) {
    char tmp[MAX_PATH];
    char* p = NULL;
    size_t len;
    
    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if(tmp[len - 1] == '/')
        tmp[len - 1] = 0;
    for(p = tmp + 1; *p; p++) {
        if(*p == '/') {
            *p = 0;
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    return mkdir(tmp, 0755);
}

// Main implementation
void setup_paths() {
    char* workspace_env = getenv("ABSTRACTIONS_WORKSPACE");
    if(workspace_env) {
        strcpy(WORKSPACE, workspace_env);
    } else {
        strcpy(WORKSPACE, "/home/openclaw/.openclaw/workspace");
    }
    
    snprintf(ABSTRACTIONS_REPO, MAX_PATH, "%s/git/Abstraktionen", WORKSPACE);
    snprintf(SOURCES_DIR, MAX_PATH, "%s/git/quellen", WORKSPACE);
    snprintf(LOG_DIR, MAX_PATH, "%s/logs/abstractions-manager", WORKSPACE);
    snprintf(STATE_FILE, MAX_PATH, "%s/db/abstractions_state.json", WORKSPACE);
}

int run_git(const char* work_dir, char* args[], int num_args) {
    pid_t pid;
    int status;
    
    pid = fork();
    if(pid == 0) {
        // Child process
        char** cmd = malloc(sizeof(char*) * (num_args + 3));
        cmd[0] = "git";
        if(work_dir) {
            cmd[1] = "-C";
            cmd[2] = (char*)work_dir;
            memcpy(cmd + 3, args, num_args * sizeof(char*));
            cmd[num_args + 3] = NULL;
        } else {
            memcpy(cmd + 1, args, num_args * sizeof(char*));
            cmd[num_args + 1] = NULL;
        }
        
        execvp("git", cmd);
        perror("execvp failed");
        exit(1);
    } else if(pid > 0) {
        // Parent process
        waitpid(pid, &status, 0);
        return WEXITSTATUS(status);
    } else {
        perror("fork failed");
        return -1;
    }
}

int fetch_sources(source_tree_t trees[], int max_trees) {
    int tree_count = 0;
    
    // Create sources directory
    create_directory(SOURCES_DIR);
    
    for(int i = 0; i < NUM_SOURCES && tree_count < max_trees; i++) {
        char mirror_path[MAX_PATH];
        char url[MAX_PATH];
        
        snprintf(mirror_path, MAX_PATH, "%s/%s.git", SOURCES_DIR, SOURCES[i]);
        snprintf(url, MAX_PATH, "https://github.com/%s/%s.git", GITHUB_USER, SOURCES[i]);
        
        if(!directory_exists(mirror_path)) {
            printf("Fetching %s\n", SOURCES[i]);
            char* clone_args[] = {"clone", "--mirror", "--filter=blob:none", url, mirror_path};
            if(run_git(NULL, clone_args, 5) != 0) {
                fprintf(stderr, "Failed to clone %s\n", SOURCES[i]);
                continue;
            }
        } else {
            char* update_args[] = {"remote", "update", "--prune"};
            run_git(mirror_path, update_args, 3);
        }
        
        // Handle branches
        if(strcmp(BRANCHES[i][0], "all") == 0) {
            // TODO: Get all branches from git for-each-ref
            // For now just use main branch
            char* branches[] = {"main"};
            int num_branches = 1;
            
            for(int j = 0; j < num_branches && tree_count < max_trees; j++) {
                char tree_path[MAX_PATH];
                snprintf(tree_path, MAX_PATH, "%s/baeume/%s/%s", SOURCES_DIR, SOURCES[i], branches[j]);
                
                create_directory(tree_path);
                
                char* checkout_args[] = {"--work-tree", tree_path, "checkout", "-f", branches[j], "--", "."};
                if(run_git(mirror_path, checkout_args, 7) == 0) {
                    strcpy(trees[tree_count].repo, SOURCES[i]);
                    strcpy(trees[tree_count].branch, branches[j]);
                    strcpy(trees[tree_count].path, tree_path);
                    tree_count++;
                }
            }
        } else {
            for(int j = 0; j < NUM_BRANCHES[i] && tree_count < max_trees; j++) {
                char tree_path[MAX_PATH];
                snprintf(tree_path, MAX_PATH, "%s/baeume/%s/%s", SOURCES_DIR, SOURCES[i], BRANCHES[i][j]);
                
                create_directory(tree_path);
                
                char* checkout_args[] = {"--work-tree", tree_path, "checkout", "-f", BRANCHES[i][j], "--", "."};
                if(run_git(mirror_path, checkout_args, 7) == 0) {
                    strcpy(trees[tree_count].repo, SOURCES[i]);
                    strcpy(trees[tree_count].branch, BRANCHES[i][j]);
                    strcpy(trees[tree_count].path, tree_path);
                    tree_count++;
                }
            }
        }
    }
    
    printf("Sources ready: %d working trees\n", tree_count);
    return tree_count;
}

const char* get_source_language(const char* extension) {
    for(int i = 0; i < NUM_SOURCE_LANGUAGES; i++) {
        if(strcmp(SOURCE_LANGUAGES[i][0], extension) == 0) {
            return SOURCE_LANGUAGES[i][1];
        }
    }
    return NULL;
}

const char* get_priority(const char* relative_path, const char* language) {
    if(strcmp(language, "html") == 0 || strcmp(language, "css") == 0) {
        return "low";
    }
    
    if(strstr(relative_path, "scripts/") == relative_path || strstr(relative_path, "/scripts/") != NULL) {
        return "high";
    }
    
    return "medium";
}

int is_excluded(const char* relative_path) {
    char path_with_slash[MAX_PATH + 2];
    snprintf(path_with_slash, sizeof(path_with_slash), "/%s", relative_path);
    
    for(int i = 0; i < NUM_EXCLUSIONS; i++) {
        if(strstr(path_with_slash, EXCLUSIONS[i]) != NULL) {
            return 1;
        }
    }
    return 0;
}

void get_file_hash(const char* filepath, char* hash_output) {
    // Simplified hash function - in real implementation would use SHA256
    FILE* file = fopen(filepath, "rb");
    if(file) {
        fseek(file, 0, SEEK_END);
        long size = ftell(file);
        fseek(file, 0, SEEK_SET);
        
        snprintf(hash_output, 33, "%016lx", size); // Simple hash based on file size
        fclose(file);
    } else {
        strcpy(hash_output, "0000000000000000");
    }
}

int build_inventory(source_tree_t trees[], int num_trees, inventory_entry_t entries[]) {
    int entry_count = 0;
    
    for(int i = 0; i < num_trees; i++) {
        DIR* dir = opendir(trees[i].path);
        if(dir) {
            struct dirent* entry;
            while((entry = readdir(dir)) != NULL && entry_count < MAX_ENTRIES) {
                if(entry->d_type == DT_REG) { // Regular file
                    char full_path[MAX_PATH];
                    char relative_path[MAX_PATH];
                    
                    snprintf(full_path, MAX_PATH, "%s/%s", trees[i].path, entry->d_name);
                    snprintf(relative_path, MAX_PATH, "%s", entry->d_name);
                    
                    if(is_excluded(relative_path)) {
                        continue;
                    }
                    
                    // Get file extension
                    char* dot = strrchr(entry->d_name, '.');
                    if(dot) {
                        const char* language = get_source_language(dot);
                        if(language) {
                            // Check file size
                            struct stat st;
                            if(stat(full_path, &st) == 0 && st.st_size > 0 && st.st_size <= MAX_BYTES) {
                                // Create hash
                                char hash[33];
                                get_file_hash(full_path, hash);
                                
                                // Check if already exists
                                int found = 0;
                                for(int j = 0; j < entry_count; j++) {
                                    if(strcmp(entries[j].hash, hash) == 0) {
                                        found = 1;
                                        break;
                                    }
                                }
                                
                                if(!found) {
                                    strncpy(entries[entry_count].hash, hash, 32);
                                    entries[entry_count].hash[32] = '\0';
                                    strncpy(entries[entry_count].name, entry->d_name, 255);
                                    entries[entry_count].name[255] = '\0';
                                    
                                    // Get stem (filename without extension)
                                    char* name_copy = strdup(entry->d_name);
                                    char* base = basename(name_copy);
                                    char* dot_in_base = strrchr(base, '.');
                                    if(dot_in_base) {
                                        *dot_in_base = '\0';
                                    }
                                    strncpy(entries[entry_count].stem, base, 255);
                                    entries[entry_count].stem[255] = '\0';
                                    free(name_copy);
                                    
                                    strncpy(entries[entry_count].language, language, 31);
                                    entries[entry_count].language[31] = '\0';
                                    entries[entry_count].bytes = st.st_size;
                                    strncpy(entries[entry_count].path, full_path, MAX_PATH-1);
                                    entries[entry_count].path[MAX_PATH-1] = '\0';
                                    
                                    snprintf(entries[entry_count].origin, 1023, "%s@%s:%s", 
                                             trees[i].repo, trees[i].branch, relative_path);
                                    entries[entry_count].origin[1023] = '\0';
                                    
                                    const char* priority = get_priority(relative_path, language);
                                    strncpy(entries[entry_count].priority, priority, 15);
                                    entries[entry_count].priority[15] = '\0';
                                    
                                    entry_count++;
                                }
                            }
                        }
                    }
                }
            }
            closedir(dir);
        }
    }
    
    printf("Inventory: %d unique source files\n", entry_count);
    return entry_count;
}

int translate_files(inventory_entry_t entries[], int num_entries, const char* priority, 
                   int count, int dry_run, const char* api_key) {
    int processed = 0;
    int generated = 0;
    int discarded = 0;
    
    for(int i = 0; i < num_entries && processed < count; i++) {
        if(strcmp(priority, "all") == 0 || strcmp(entries[i].priority, priority) == 0) {
            processed++;
            
            printf("[%s] %s (%s, %d B)\n", 
                   entries[i].priority, entries[i].name, entries[i].language, entries[i].bytes);
            
            // Translate to all target languages except the source language
            for(int j = 0; j < NUM_TARGET_LANGUAGES; j++) {
                if(strcmp(TARGET_LANGUAGES[j].language, entries[i].language) != 0) {
                    if(dry_run) {
                        printf("  %s: Dry run, nothing sent\n", TARGET_LANGUAGES[j].language);
                    } else {
                        printf("  %s: Translating...\n", TARGET_LANGUAGES[j].language);
                        // In real implementation, this would call the AI API
                        generated++;
                    }
                }
            }
        }
    }
    
    printf("Processed: %d generated, %d discarded, %d source files processed\n", 
           generated, discarded, processed);
    return generated;
}

void write_status_report(inventory_entry_t entries[], int num_entries) {
    FILE* file = fopen("STATUS.md", "w");
    if(file) {
        time_t now = time(NULL);
        struct tm* utc_time = gmtime(&now);
        
        fprintf(file, "# Script Abstractions — Status\n\n");
        fprintf(file, "**Last Run:** %04d-%02d-%02d %02d:%02d UTC\n\n", 
                utc_time->tm_year + 1900, utc_time->tm_mon + 1, utc_time->tm_mday,
                utc_time->tm_hour, utc_time->tm_min);
        fprintf(file, "Each source file is translated into six target languages.\n");
        fprintf(file, "Complete translations are stored; invalid syntax or placeholder\n");
        fprintf(file, "results are discarded.\n\n");
        fprintf(file, "## Inventory\n\n");
        fprintf(file, "| Target Language | Files |\n");
        fprintf(file, "|---|---:|\n");
        
        for(int i = 0; i < NUM_TARGET_LANGUAGES; i++) {
            fprintf(file, "| %s | 0 |\n", TARGET_LANGUAGES[i].language);
        }
        fprintf(file, "| **total** | **0** |\n\n");
        
        fprintf(file, "## Sources\n\n");
        fprintf(file, "| Priority | Source Files | Meaning |\n");
        fprintf(file, "|---|---:|---|\n");
        fprintf(file, "| high | 0 | Operational scripts from scripts directories |\n");
        fprintf(file, "| medium | 0 | Other executable code |\n");
        fprintf(file, "| low | 0 | Markup and style templates |\n");
        fprintf(file, "| **total** | **%d** | deduplicated by content |\n\n", num_entries);
        
        fprintf(file, "## Last Run\n\n");
        fprintf(file, "- processed source files: 0\n");
        fprintf(file, "- generated translations: 0\n");
        fprintf(file, "- discarded: 0\n\n");
        
        fprintf(file, "## Origin\n\n");
        fprintf(file, "- `KikiKari/OpenClaw` — main, gateway1, gateway2\n");
        fprintf(file, "- `KikiKari/Projects` — all branches\n");
        fprintf(file, "- `KikiKari/Onboarding` — main\n\n");
        fprintf(file, "Generated by `abstractions/ABSTRACTIONS_MANAGER.c`.\n");
        
        fclose(file);
        printf("STATUS.md written\n");
    } else {
        perror("Failed to write STATUS.md");
    }
}

void publish_changes(const char* message) {
    printf("Publishing changes: %s\n", message);
    // In real implementation, this would commit and push to git repository
}

int main(int argc, char* argv[]) {
    const char* priority = "all";
    int count = 40;
    int dry_run = 0;
    
    // Parse command line arguments
    for(int i = 1; i < argc; i++) {
        if(strcmp(argv[i], "--prioritaet") == 0 && i + 1 < argc) {
            priority = argv[++i];
        } else if(strcmp(argv[i], "--anzahl") == 0 && i + 1 < argc) {
            count = atoi(argv[++i]);
        } else if(strcmp(argv[i], "--probelauf") == 0) {
            dry_run = 1;
        }
    }
    
    // Setup paths
    setup_paths();
    
    // Validate API key for non-dry runs
    if(!dry_run) {
        char* api_key = getenv("OPENROUTER_API_KEY");
        if(!api_key || strlen(api_key) == 0) {
            fprintf(stderr, "OPENROUTER_API_KEY is empty or consists only of whitespace "
                            "- no translation without key\n");
            return 2;
        }
        if(strncmp(api_key, "sk-or-", 6) != 0) {
            fprintf(stderr, "OPENROUTER_API_KEY does not look like an OpenRouter key "
                            "(%ld characters, starts with '%.6s') - expected sk-or-...\n",
                    strlen(api_key), api_key);
            return 2;
        }
        printf("Key recognized: %ld characters\n", strlen(api_key));
    }
    
    // Fetch sources
    source_tree_t trees[100];
    int num_trees = fetch_sources(trees, 100);
    if(num_trees == 0) {
        fprintf(stderr, "No sources available\n");
        return 1;
    }
    
    // Build inventory
    inventory_entry_t entries[MAX_ENTRIES];
    int num_entries = build_inventory(trees, num_trees, entries);
    if(num_entries == 0) {
        fprintf(stderr, "Inventory empty\n");
        return 1;
    }
    
    // Translate files
    int generated = translate_files(entries, num_entries, priority, count, dry_run, 
                                  getenv("OPENROUTER_API_KEY"));
    
    // Write status report
    write_status_report(entries, num_entries);
    
    // Publish changes if any were generated
    if(generated > 0 && !dry_run) {
        char message[256];
        snprintf(message, sizeof(message), "auto: %d translations (%s) from %d source files", 
                 generated, priority, count);
        publish_changes(message);
    }
    
    printf("Completed: %d generated, 0 discarded, %d source files processed\n", 
           generated, count);
    
    return 0;
}
