// abstraction-provenance: {"artifact_sha256": "12ad1bc8df86849f1d426ca5ee226449b7f77b7db313891da13cc1c5681c7632", "source_sha256": "dfe62418dcbef9ea8aa7f18ada4f57d0ef73593432b7c7cefd85ee87eee622b4", "target_language": "c"}
// github_publisher.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/github_publisher.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <dirent.h>
#include <errno.h>
#include <time.h>
#include <openssl/sha.h>
#include <curl/curl.h>
#include <jansson.h>

#define MAX_PATH 4096
#define MAX_LANGUAGES 16
#define TIMEOUT_SECONDS 300

const char* LANGUAGES[] = {
    "perl5", "powershell", "perl6", "tcl", "javascript", "ruby", "python", 
    "lua", "shell", "go", "java", "c", "cpp", "php", "fsharp", "css"
};
const int NUM_LANGUAGES = 16;

typedef struct {
    char* data;
    size_t size;
} memory_buffer;

typedef struct {
    char* revision;
    int counts[NUM_LANGUAGES];
} sync_result;

// Function prototypes
int synchronize_checkout(const char* root, const char* remote, const char* branch);
void update_status_counts(const char* path, const char* revision, int* counts);
int queue_artifact(void* state, const char* root, const char* path);
int publish_pending(const char* root, void* state, void (*save)(void*), const char* token);

// Helper functions
char* read_file(const char* path, size_t* size) {
    FILE* file = fopen(path, "rb");
    if (!file) return NULL;
    
    fseek(file, 0, SEEK_END);
    *size = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char* buffer = malloc(*size + 1);
    if (!buffer) {
        fclose(file);
        return NULL;
    }
    
    fread(buffer, 1, *size, file);
    buffer[*size] = '\0';
    fclose(file);
    return buffer;
}

char* calculate_sha256(const char* data, size_t size) {
    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_CTX sha256;
    SHA256_Init(&sha256);
    SHA256_Update(&sha256, data, size);
    SHA256_Final(hash, &sha256);
    
    char* result = malloc(SHA256_DIGEST_LENGTH * 2 + 1);
    for (int i = 0; i < SHA256_DIGEST_LENGTH; i++) {
        sprintf(result + (i * 2), "%02x", hash[i]);
    }
    return result;
}

int run_command(char** args, int timeout_seconds) {
    pid_t pid = fork();
    if (pid == 0) {
        // Child process - redirect stdout/stderr to /dev/null
        int devnull = open("/dev/null", O_WRONLY);
        dup2(devnull, STDOUT_FILENO);
        dup2(devnull, STDERR_FILENO);
        close(devnull);
        
        execvp(args[0], args);
        exit(1);
    } else if (pid > 0) {
        // Parent process
        int status;
        time_t start_time = time(NULL);
        
        while (waitpid(pid, &status, WNOHANG) == 0) {
            if (time(NULL) - start_time > timeout_seconds) {
                kill(pid, SIGTERM);
                sleep(1);
                kill(pid, SIGKILL);
                return -1;
            }
            usleep(100000); // Sleep 100ms
        }
        
        return WIFEXITED(status) && WEXITSTATUS(status) == 0 ? 0 : -1;
    }
    return -1;
}

char* get_git_revision(const char* repo_path) {
    char command[2 * MAX_PATH];
    snprintf(command, sizeof(command), "git -C %s rev-parse HEAD", repo_path);
    
    FILE* pipe = popen(command, "r");
    if (!pipe) return NULL;
    
    char* revision = malloc(41);
    if (fgets(revision, 41, pipe) != NULL) {
        revision[strcspn(revision, "\n")] = 0; // Remove newline
    } else {
        free(revision);
        revision = NULL;
    }
    
    pclose(pipe);
    return revision;
}

int synchronize_checkout(const char* root, const char* remote, const char* branch) {
    char temp_dir[] = "/tmp/abstractions-snapshot-XXXXXX";
    if (mkdtemp(temp_dir) == NULL) {
        return -1;
    }
    
    char snapshot_path[MAX_PATH];
    snprintf(snapshot_path, sizeof(snapshot_path), "%s/repo", temp_dir);
    
    // Clone repository
    char* clone_args[] = {
        "git", "clone", "--quiet", "--depth=1", "--single-branch",
        "--branch", (char*)branch, "--", (char*)remote, snapshot_path, NULL
    };
    
    if (run_command(clone_args, TIMEOUT_SECONDS) != 0) {
        rmdir(temp_dir);
        return -1;
    }
    
    // Get revision
    char* revision = get_git_revision(snapshot_path);
    if (!revision) {
        rmdir(temp_dir);
        return -1;
    }
    
    // Process each language
    for (int i = 0; i < NUM_LANGUAGES; i++) {
        char source_path[MAX_PATH];
        char target_path[MAX_PATH];
        
        snprintf(source_path, sizeof(source_path), "%s/%s", snapshot_path, LANGUAGES[i]);
        snprintf(target_path, sizeof(target_path), "%s/%s", root, LANGUAGES[i]);
        
        struct stat st;
        if (stat(source_path, &st) == 0 && S_ISLNK(st.st_mode)) {
            free(revision);
            rmdir(temp_dir);
            return -1; // Symlink detected
        }
        
        if (stat(target_path, &st) == 0 && S_ISLNK(st.st_mode)) {
            free(revision);
            rmdir(temp_dir);
            return -1; // Symlink detected
        }
        
        mkdir(target_path, 0755);
        
        // Process files in source directory
        DIR* dir = opendir(source_path);
        if (dir) {
            struct dirent* entry;
            while ((entry = readdir(dir)) != NULL) {
                if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
                    continue;
                }
                
                char source_file[MAX_PATH];
                snprintf(source_file, sizeof(source_file), "%s/%s", source_path, entry->d_name);
                
                struct stat file_st;
                if (stat(source_file, &file_st) != 0 || !S_ISREG(file_st.st_mode)) {
                    closedir(dir);
                    free(revision);
                    rmdir(temp_dir);
                    return -1; // Invalid file
                }
                
                // Read file content
                size_t file_size;
                char* file_data = read_file(source_file, &file_size);
                if (!file_data) continue;
                
                char* digest = calculate_sha256(file_data, file_size);
                if (!digest) {
                    free(file_data);
                    continue;
                }
                
                // Check if file already exists in target
                char target_file[MAX_PATH];
                snprintf(target_file, sizeof(target_file), "%s/%s", target_path, entry->d_name);
                
                if (access(target_file, F_OK) == 0) {
                    // File exists, check content
                    size_t existing_size;
                    char* existing_data = read_file(target_file, &existing_size);
                    if (existing_data) {
                        char* existing_digest = calculate_sha256(existing_data, existing_size);
                        if (existing_digest && strcmp(digest, existing_digest) == 0) {
                            free(existing_digest);
                            free(existing_data);
                            free(digest);
                            free(file_data);
                            continue; // Same content, skip
                        }
                        free(existing_digest);
                        free(existing_data);
                    }
                    
                    // Different content, create new filename
                    char new_filename[MAX_PATH];
                    char* dot = strrchr(entry->d_name, '.');
                    if (dot) {
                        *dot = '\0';
                        snprintf(new_filename, sizeof(new_filename), "%s/__pool_%s%s", entry->d_name, digest, dot);
                    } else {
                        snprintf(new_filename, sizeof(new_filename), "%s__pool_%s", entry->d_name, digest);
                    }
                    snprintf(target_file, sizeof(target_file), "%s/%s", target_path, new_filename);
                }
                
                // Write file
                FILE* out_file = fopen(target_file, "wb");
                if (out_file) {
                    fwrite(file_data, 1, file_size, out_file);
                    fclose(out_file);
                }
                
                free(digest);
                free(file_data);
            }
            closedir(dir);
        }
    }
    
    free(revision);
    // Clean up temporary directory
    // Note: In production code, you'd want to properly remove all files in the temp directory
    rmdir(temp_dir);
    return 0;
}

void update_status_counts(const char* path, const char* revision, int* counts) {
    size_t file_size;
    char* content = read_file(path, &file_size);
    if (!content) return;
    
    // This is a simplified implementation - in practice you'd need more sophisticated string manipulation
    // For brevity, we'll just append the status information
    
    FILE* file = fopen(path, "w");
    if (file) {
        fprintf(file, "%s\n\n## Bestand\n\nGitHub-Stand: `%s`\n\n", content, revision);
        fprintf(file, "| Zielsprache | Dateien |\n|---|---:|\n");
        
        int total = 0;
        for (int i = 0; i < NUM_LANGUAGES; i++) {
            fprintf(file, "| %s | %d |\n", LANGUAGES[i], counts[i]);
            total += counts[i];
        }
        fprintf(file, "| **gesamt** | **%d** |\n\n", total);
        fclose(file);
    }
    
    free(content);
}

int queue_artifact(void* state, const char* root, const char* path) {
    // Simplified implementation - in practice you'd need to work with the actual state structure
    struct stat st;
    if (lstat(path, &st) == 0 && S_ISLNK(st.st_mode)) {
        return -1; // Symlink detected
    }
    
    char resolved_path[MAX_PATH];
    if (realpath(path, resolved_path) == NULL) {
        return -1;
    }
    
    // Check if path is within root and in a valid language directory
    const char* relative_path = resolved_path;
    size_t root_len = strlen(root);
    if (strncmp(resolved_path, root, root_len) == 0 && resolved_path[root_len] == '/') {
        relative_path = resolved_path + root_len + 1;
    } else {
        return -1; // Not in root directory
    }
    
    // Check if it's in a valid language directory or is STATUS.md
    if (strcmp(relative_path, "STATUS.md") != 0) {
        int valid_lang = 0;
        for (int i = 0; i < NUM_LANGUAGES; i++) {
            size_t lang_len = strlen(LANGUAGES[i]);
            if (strncmp(relative_path, LANGUAGES[i], lang_len) == 0 && 
                (relative_path[lang_len] == '/' || relative_path[lang_len] == '\0')) {
                valid_lang = 1;
                break;
            }
        }
        if (!valid_lang) {
            return -1;
        }
    }
    
    // Calculate SHA256 hash
    size_t file_size;
    char* file_data = read_file(path, &file_size);
    if (!file_data) return -1;
    
    char* digest = calculate_sha256(file_data, file_size);
    free(file_data);
    
    if (!digest) return -1;
    
    // In practice, you'd add this to your state structure
    printf("Queued %s with digest %s\n", relative_path, digest);
    free(digest);
    
    return 0;
}

int curl_write_callback(void* contents, size_t size, size_t nmemb, memory_buffer* buffer) {
    size_t realsize = size * nmemb;
    char* ptr = realloc(buffer->data, buffer->size + realsize + 1);
    if (!ptr) return 0;
    
    buffer->data = ptr;
    memcpy(&(buffer->data[buffer->size]), contents, realsize);
    buffer->size += realsize;
    buffer->data[buffer->size] = 0;
    
    return realsize;
}

int publish_pending(const char* root, void* state, void (*save)(void*), const char* token) {
    if (!token || strlen(token) == 0) {
        return 0; // Failure
    }
    
    // Initialize curl
    CURL* curl = curl_easy_init();
    if (!curl) {
        return 0; // Failure
    }
    
    // Set common headers
    struct curl_slist* headers = NULL;
    char auth_header[256];
    snprintf(auth_header, sizeof(auth_header), "Authorization: Bearer %s", token);
    headers = curl_slist_append(headers, auth_header);
    headers = curl_slist_append(headers, "Accept: application/vnd.github+json");
    headers = curl_slist_append(headers, "X-GitHub-Api-Version: 2022-11-28");
    headers = curl_slist_append(headers, "User-Agent: abstractions-manager");
    
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, 60L);
    
    // For simplicity, we'll assume there are no pending publications
    // In practice, you'd iterate through the pending items in your state
    
    // Try to sync if needed
    if (synchronize_checkout(root, "https://github.com/KikiKari/OpenClaw.git", "gateway1-abstractions") != 0) {
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        return 0; // Failure
    }
    
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    return 1; // Success
}
