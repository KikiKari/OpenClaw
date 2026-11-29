// abstraction-provenance: {"artifact_sha256": "4551758eabf244440d53d6ea2b768bcb86523e82277687df96e8d132c22be731", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "c"}
// tiktok_dispatch.py — portiert nach c
// Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <regex.h>
#include <errno.h>
#include <time.h>
#include <signal.h>
#include <dirent.h>

#define MAX_BUFFER 1024 * 1024
#define DEFAULT_MAX_ACTIVE 1
#define OFFLINE_RECHECK_DELAY_SECONDS 8

typedef struct {
    char *status;
    char *method;
    int exit_code;
    char *url;
    char *info;
    char *qualities;
    char *room_id;
    char *source_data;
} Result;

const char *QUALITY_LABELS[] = {
    "origin", "Original",
    "uhd_60", "1080p60",
    "hd_60", "720p60",
    "hd", "720p",
    "sd", "540p",
    "ld", "360p",
    "ao", "Audio",
    NULL
};

const char *QUALITY_ORDER[] = {"origin", "uhd_60", "hd_60", "hd", "sd", "ld", NULL};

int max_active_dispatchers() {
    char *raw = getenv("TIKTOK_DISPATCH_MAX_ACTIVE");
    if (raw) {
        int val = atoi(raw);
        if (val >= 1 && val <= 32) return val;
    }
    return DEFAULT_MAX_ACTIVE;
}

FILE *acquire_dispatch_slot() {
    char lock_path[256];
    const char *lock_root = getenv("TIKTOK_DISPATCH_LOCK_DIR");
    if (!lock_root) lock_root = "/tmp";
    
    mkdir(lock_root, 0755);
    
    for (int slot = 0; slot < max_active_dispatchers(); slot++) {
        snprintf(lock_path, sizeof(lock_path), "%s/openclaw-tiktok-dispatch-%d-%d.lock", 
                 lock_root, getuid(), slot);
        FILE *lock_file = fopen(lock_path, "a+");
        if (lock_file) {
            if (flock(fileno(lock_file), LOCK_EX | LOCK_NB) == 0) {
                return lock_file;
            }
            fclose(lock_file);
        }
    }
    return NULL;
}

void free_result(Result *result) {
    if (result) {
        free(result->status);
        free(result->method);
        free(result->url);
        free(result->info);
        free(result->qualities);
        free(result->room_id);
        free(result->source_data);
        free(result);
    }
}

Result *create_result(const char *status, const char *method, int exit_code) {
    Result *result = malloc(sizeof(Result));
    if (!result) return NULL;
    
    result->status = status ? strdup(status) : NULL;
    result->method = method ? strdup(method) : NULL;
    result->exit_code = exit_code;
    result->url = NULL;
    result->info = NULL;
    result->qualities = NULL;
    result->room_id = NULL;
    result->source_data = NULL;
    
    return result;
}

char *normalize_handle(const char *raw) {
    if (!raw || strlen(raw) == 0) return NULL;
    
    char *value = strdup(raw);
    char *start = value;
    
    // Strip leading @ and whitespace
    while (*start == '@' || *start == ' ' || *start == '\t') start++;
    
    // Convert to lowercase
    for (char *p = start; *p; p++) {
        if (*p >= 'A' && *p <= 'Z') *p += 32;
    }
    
    // Validate handle format
    regex_t regex;
    if (regcomp(&regex, "^[a-z0-9._]{1,24}$", REG_EXTENDED) == 0) {
        if (regexec(&regex, start, 0, NULL, 0) != 0) {
            regfree(&regex);
            free(value);
            return NULL;
        }
    }
    regfree(&regex);
    
    char *normalized = strdup(start);
    free(value);
    return normalized;
}

int run_bounded(char **command, int timeout, char **stdout_output, char **stderr_output) {
    int pipe_stdout[2], pipe_stderr[2];
    pid_t pid;
    
    if (pipe(pipe_stdout) == -1 || pipe(pipe_stderr) == -1) {
        return -1;
    }
    
    pid = fork();
    if (pid == 0) {
        close(pipe_stdout[0]);
        close(pipe_stderr[0]);
        dup2(pipe_stdout[1], STDOUT_FILENO);
        dup2(pipe_stderr[1], STDERR_FILENO);
        close(pipe_stdout[1]);
        close(pipe_stderr[1]);
        
        setpgid(0, 0);
        execvp(command[0], command);
        exit(127);
    } else if (pid > 0) {
        close(pipe_stdout[1]);
        close(pipe_stderr[1]);
        
        time_t start_time = time(NULL);
        int status;
        int timed_out = 0;
        
        while (1) {
            pid_t result = waitpid(pid, &status, WNOHANG);
            if (result == pid) break;
            
            if (difftime(time(NULL), start_time) > timeout) {
                kill(-pid, SIGTERM);
                sleep(3);
                kill(-pid, SIGKILL);
                waitpid(pid, &status, 0);
                timed_out = 1;
                break;
            }
            usleep(100000); // 100ms
        }
        
        char *stdout_buf = malloc(MAX_BUFFER + 1);
        char *stderr_buf = malloc(MAX_BUFFER + 1);
        ssize_t stdout_len = 0, stderr_len = 0;
        
        if (stdout_buf && stderr_buf) {
            stdout_len = read(pipe_stdout[0], stdout_buf, MAX_BUFFER);
            stderr_len = read(pipe_stderr[0], stderr_buf, MAX_BUFFER);
            
            if (stdout_len > 0) stdout_buf[stdout_len] = '\0';
            if (stderr_len > 0) stderr_buf[stderr_len] = '\0';
            
            *stdout_output = stdout_buf;
            *stderr_output = stderr_buf;
        }
        
        close(pipe_stdout[0]);
        close(pipe_stderr[0]);
        
        if (timed_out) return -2;
        if (WIFEXITED(status)) return WEXITSTATUS(status);
        return -1;
    }
    
    return -1;
}

int dispatch(const char *operation, const char *handle, const char *quality, int timeout, int json_flag) {
    FILE *slot = acquire_dispatch_slot();
    Result *final_result = NULL;
    
    if (slot == NULL) {
        final_result = create_result("overloaded", "concurrency_preflight", 75);
    } else {
        // Placeholder for actual implementation
        final_result = create_result("technical_error", "not_implemented", 2);
        flock(fileno(slot), LOCK_UN);
        fclose(slot);
    }
    
    if (final_result) {
        if (json_flag || strcmp(operation, "check") == 0 || strcmp(final_result->status, "overloaded") == 0) {
            printf("{\"status\":\"%s\",\"method\":\"%s\",\"exit_code\":%d", 
                   final_result->status, final_result->method, final_result->exit_code);
            if (final_result->url) printf(",\"url\":\"%s\"", final_result->url);
            printf("}\n");
        } else if (final_result->url) {
            printf("%s\n", final_result->url);
        }
        
        int exit_code = final_result->exit_code;
        free_result(final_result);
        return exit_code;
    }
    
    return 2;
}

void show_usage(const char *program_name) {
    fprintf(stderr, "Usage: %s {check|url} <handle> [--json] [--quality QUALITY] [--timeout TIMEOUT]\n", program_name);
    fprintf(stderr, "Quality options: ld, sd, hd, hd_60, uhd_60, origin, auto, 360p, 540p, 720p, 720p60, 1080p60, original\n");
    fprintf(stderr, "Timeout: 1-120 seconds\n");
}

int main(int argc, char *argv[]) {
    if (argc < 3) {
        show_usage(argv[0]);
        return 64;
    }
    
    const char *operation = argv[1];
    const char *handle_input = argv[2];
    
    if (strcmp(operation, "check") != 0 && strcmp(operation, "url") != 0) {
        fprintf(stderr, "Operation must be 'check' or 'url'\n");
        return 64;
    }
    
    char *handle = normalize_handle(handle_input);
    if (!handle) {
        fprintf(stderr, "Invalid TikTok handle\n");
        return 64;
    }
    
    const char *quality = "hd";
    int timeout = 45;
    int json_flag = 0;
    
    for (int i = 3; i < argc; i++) {
        if (strcmp(argv[i], "--json") == 0) {
            json_flag = 1;
        } else if (strcmp(argv[i], "--quality") == 0 && i + 1 < argc) {
            quality = argv[++i];
        } else if (strcmp(argv[i], "--timeout") == 0 && i + 1 < argc) {
            timeout = atoi(argv[++i]);
            if (timeout < 1 || timeout > 120) {
                fprintf(stderr, "Timeout must be between 1 and 120 seconds\n");
                free(handle);
                return 64;
            }
        }
    }
    
    int result = dispatch(operation, handle, quality, timeout, json_flag);
    free(handle);
    return result;
}
