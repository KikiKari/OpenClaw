// abstraction-provenance: {"artifact_sha256": "f8ccd7acdbfc105c894e8320f0b3db7c52a719da5f183f7c7123cbd8bf777b29", "source_sha256": "4c10c6b6fd911cb95da119f761f402073d1a836cab6b40a9f3b989536d5df5ec", "target_language": "c"}
// git_publish.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/git-publish-agent/scripts/git_publish.py
// auch in: OpenClaw@gateway2:skills/git-publish-agent/scripts/git_publish.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <dirent.h>

#define SKILLS_DIR "/.openclaw/workspace/skills"
#define MAX_PATH 1024
#define MAX_OUTPUT 4096

char* get_home_dir() {
    char* home = getenv("HOME");
    if (!home) {
        home = ".";
    }
    return home;
}

int run_command(const char* cmd, char* output, size_t output_size) {
    FILE* fp = popen(cmd, "r");
    if (!fp) {
        return -1;
    }
    
    if (output && output_size > 0) {
        size_t len = 0;
        char* ptr = output;
        size_t remaining = output_size - 1;
        
        while (fgets(ptr + len, remaining, fp) != NULL) {
            size_t read_len = strlen(ptr + len);
            len += read_len;
            remaining -= read_len;
            if (remaining <= 1) break;
        }
        output[len] = '\0';
    }
    
    int status = pclose(fp);
    return WEXITSTATUS(status);
}

int git_commit(const char* skill_name, const char* message) {
    char cmd[MAX_PATH * 2];
    char full_path[MAX_PATH];
    char home_dir[MAX_PATH];
    
    strcpy(home_dir, get_home_dir());
    snprintf(full_path, sizeof(full_path), "%s%s/%s", home_dir, SKILLS_DIR, skill_name);
    
    char commit_message[MAX_PATH];
    if (!message) {
        time_t now = time(NULL);
        struct tm* tm_info = localtime(&now);
        char timestamp[100];
        strftime(timestamp, sizeof(timestamp), "%Y-%m-%dT%H:%M:%S", tm_info);
        snprintf(commit_message, sizeof(commit_message), 
                "[skill] Auto-update %s - %s", skill_name, timestamp);
    } else {
        strncpy(commit_message, message, sizeof(commit_message) - 1);
        commit_message[sizeof(commit_message) - 1] = '\0';
    }
    
    char parent_dir[MAX_PATH];
    snprintf(parent_dir, sizeof(parent_dir), "%s/.openclaw/workspace", home_dir);
    
    // git add
    snprintf(cmd, sizeof(cmd), "cd '%s' && git add '%s'", parent_dir, full_path);
    if (system(cmd) != 0) {
        return 0;
    }
    
    // git commit
    snprintf(cmd, sizeof(cmd), "cd '%s' && git commit -m '%s'", parent_dir, commit_message);
    return system(cmd) == 0;
}

int clawhub_publish(const char* skill_name, char* output, size_t output_size) {
    char cmd[MAX_PATH * 2];
    char full_path[MAX_PATH];
    char home_dir[MAX_PATH];
    
    strcpy(home_dir, get_home_dir());
    snprintf(full_path, sizeof(full_path), "%s%s/%s", home_dir, SKILLS_DIR, skill_name);
    
    snprintf(cmd, sizeof(cmd), "clawhub publish '%s' --slug %s --version 1.0.0", 
             full_path, skill_name);
    
    return run_command(cmd, output, output_size) == 0;
}

void batch_publish() {
    char cmd[MAX_PATH * 2];
    char home_dir[MAX_PATH];
    char output[MAX_OUTPUT];
    
    strcpy(home_dir, get_home_dir());
    snprintf(cmd, sizeof(cmd), "cd '%s/.openclaw/workspace' && git status --short '%s'",
             home_dir, &SKILLS_DIR[1]); // Remove leading '/'
    
    if (run_command(cmd, output, sizeof(output)) != 0) {
        printf("Failed to check git status\n");
        return;
    }
    
    char* changed_skills[100];
    int skill_count = 0;
    char line[MAX_PATH];
    char* saveptr;
    
    char* output_copy = strdup(output);
    char* line_ptr = strtok_r(output_copy, "\n", &saveptr);
    
    while (line_ptr && skill_count < 100) {
        if (strlen(line_ptr) > 0 && strstr(line_ptr, "skills/")) {
            char* skill_start = strstr(line_ptr, "skills/") + 7;
            char* skill_end = strchr(skill_start, '/');
            
            if (skill_end) {
                *skill_end = '\0';
                
                int found = 0;
                for (int i = 0; i < skill_count; i++) {
                    if (strcmp(changed_skills[i], skill_start) == 0) {
                        found = 1;
                        break;
                    }
                }
                
                if (!found) {
                    changed_skills[skill_count] = strdup(skill_start);
                    skill_count++;
                }
            }
        }
        line_ptr = strtok_r(NULL, "\n", &saveptr);
    }
    
    free(output_copy);
    
    printf("Changed skills: [");
    for (int i = 0; i < skill_count; i++) {
        printf("%s%s", changed_skills[i], i < skill_count - 1 ? ", " : "");
    }
    printf("]\n");
    
    // Publish with delay (max 5 per batch)
    int publish_limit = skill_count > 5 ? 5 : skill_count;
    for (int i = 0; i < publish_limit; i++) {
        if (i > 0) {
            printf("Waiting 15min for rate limit...\n");
            // In real: sleep(900);
        }
        
        printf("Publishing %s...\n", changed_skills[i]);
        
        if (git_commit(changed_skills[i], NULL)) {
            char publish_output[MAX_OUTPUT];
            int pub_result = clawhub_publish(changed_skills[i], publish_output, sizeof(publish_output));
            printf("  %s %s\n", pub_result ? "✓" : "✗", publish_output);
        }
        
        free(changed_skills[i]);
    }
}

int main(int argc, char* argv[]) {
    char* skill_name = NULL;
    int publish_all = 0;
    int no_publish = 0;
    char* message = NULL;
    
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--skill") == 0 && i + 1 < argc) {
            skill_name = argv[++i];
        } else if (strcmp(argv[i], "--all") == 0) {
            publish_all = 1;
        } else if (strcmp(argv[i], "--no-publish") == 0) {
            no_publish = 1;
        } else if (strcmp(argv[i], "--message") == 0 && i + 1 < argc) {
            message = argv[++i];
        }
    }
    
    if (skill_name) {
        char full_path[MAX_PATH];
        char home_dir[MAX_PATH];
        strcpy(home_dir, get_home_dir());
        snprintf(full_path, sizeof(full_path), "%s%s/%s", home_dir, SKILLS_DIR, skill_name);
        
        if (no_publish) {
            git_commit(skill_name, message);
        } else {
            git_commit(skill_name, message);
            char output[MAX_OUTPUT];
            clawhub_publish(skill_name, output, sizeof(output));
        }
    } else if (publish_all) {
        batch_publish();
    } else {
        printf("Use --skill <name> or --all\n");
    }
    
    return 0;
}
