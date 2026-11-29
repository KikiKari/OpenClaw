// abstraction-provenance: {"artifact_sha256": "41b220f18f400756d6f2658f0722129c9c9dc8276fb5d4438753f7e8a3c93bb1", "source_sha256": "b00f64d55d344bbcc351ae7ade12137f0d9293b556aa0881ede43bef5bcb778b", "target_language": "c"}
// extract-tiktok-yt-dlp.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-yt-dlp.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <time.h>
#include <errno.h>
#include <regex.h>

#define MAX_BUFFER 4096
#define TMP_DIR_TEMPLATE "/tmp/tiktok-yt-dlp.XXXXXX"

typedef struct {
    char success[16];
    char method[32];
    char username[256];
    char url[1024];
    char format[256];
    char error[1024];
    char timestamp[32];
    char status[64];
} Payload;

void emit_json(Payload* p) {
    printf("{");
    int first = 1;
    if (strlen(p->success)) {
        printf("\"success\":%s", strcmp(p->success, "true") == 0 ? "true" : "false");
        first = 0;
    }
    if (strlen(p->method)) {
        if (!first) printf(",");
        printf("\"method\":\"%s\"", p->method);
        first = 0;
    }
    if (strlen(p->username)) {
        if (!first) printf(",");
        printf("\"username\":\"%s\"", p->username);
        first = 0;
    }
    if (strlen(p->url)) {
        if (!first) printf(",");
        printf("\"url\":\"%s\"", p->url);
        first = 0;
    }
    if (strlen(p->format)) {
        if (!first) printf(",");
        printf("\"format\":\"%s\"", p->format);
        first = 0;
    }
    if (strlen(p->error)) {
        if (!first) printf(",");
        printf("\"error\":\"%s\"", p->error);
        first = 0;
    }
    if (strlen(p->timestamp)) {
        if (!first) printf(",");
        printf("\"timestamp\":\"%s\"", p->timestamp);
        first = 0;
    }
    if (strlen(p->status)) {
        if (!first) printf(",");
        printf("\"status\":\"%s\"", p->status);
        first = 0;
    }
    printf("}\n");
}

int validate_username(const char* username) {
    regex_t regex;
    int ret = regcomp(&regex, "^[A-Za-z0-9._]{1,24}$", REG_EXTENDED | REG_NOSUB);
    if (ret != 0) return 0;
    ret = regexec(&regex, username, 0, NULL, 0);
    regfree(&regex);
    return (ret == 0);
}

int validate_format(const char* format) {
    const char* valid_formats[] = {
        "hls-origin/hls-pull/hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-origin/flv-hd/flv-ld",
        "hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
        "hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld",
        "hls-hd/hls-sd/hls-ld/flv-hd/flv-sd/flv-ld",
        "hls-sd/hls-ld/flv-sd/flv-ld",
        "hls-ld/flv-ld",
        "hls-origin/hls-hd/hls-sd/hls-ld/hls-pull/flv-origin/flv-hd/flv-ld",
        NULL
    };
    for (int i = 0; valid_formats[i]; i++) {
        if (strcmp(format, valid_formats[i]) == 0) {
            return 1;
        }
    }
    return 0;
}

double get_load_per_cpu() {
    double loadavg[3];
    if (getloadavg(loadavg, 3) == -1) {
        return -1.0;
    }
    long cpu_count = sysconf(_SC_NPROCESSORS_ONLN);
    if (cpu_count <= 0) cpu_count = 1;
    return loadavg[0] / cpu_count;
}

int file_exists(const char* path) {
    return (access(path, F_OK) == 0);
}

int command_exists(const char* cmd) {
    char* path_env = getenv("PATH");
    if (!path_env) return 0;
    
    char* path_copy = strdup(path_env);
    char* dir = strtok(path_copy, ":");
    while (dir) {
        char full_path[1024];
        snprintf(full_path, sizeof(full_path), "%s/%s", dir, cmd);
        if (file_exists(full_path)) {
            free(path_copy);
            return 1;
        }
        dir = strtok(NULL, ":");
    }
    free(path_copy);
    return 0;
}

void get_timestamp(char* buffer, size_t size) {
    time_t now;
    struct tm *tm_info;
    time(&now);
    tm_info = gmtime(&now);
    strftime(buffer, size, "%Y-%m-%dT%H:%M:%SZ", tm_info);
}

char* read_file(const char* filename, size_t* len) {
    FILE* f = fopen(filename, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long fsize = ftell(f);
    fseek(f, 0, SEEK_SET);
    char* content = malloc(fsize + 1);
    fread(content, 1, fsize, f);
    fclose(f);
    content[fsize] = '\0';
    *len = fsize;
    return content;
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <username> [format] [--json]\n", argv[0]);
        return 64;
    }

    char username[256];
    char format[256] = "best";
    int json_flag = 0;
    
    // Process username (remove @ prefix if present)
    if (argv[1][0] == '@') {
        strncpy(username, argv[1] + 1, sizeof(username) - 1);
        username[sizeof(username) - 1] = '\0';
    } else {
        strncpy(username, argv[1], sizeof(username) - 1);
        username[sizeof(username) - 1] = '\0';
    }
    
    if (argc >= 3 && strlen(argv[2]) > 0) {
        strncpy(format, argv[2], sizeof(format) - 1);
        format[sizeof(format) - 1] = '\0';
    }
    
    if (argc >= 4 && strcmp(argv[3], "--json") == 0) {
        json_flag = 1;
    }

    // Validate username
    if (!validate_username(username)) {
        fprintf(stderr, "Invalid TikTok username\n");
        return 64;
    }

    // Validate format
    if (!validate_format(format)) {
        fprintf(stderr, "Invalid yt-dlp format\n");
        return 64;
    }

    // Check system load
    double load_per_cpu = get_load_per_cpu();
    char* max_load_str = getenv("TIKTOK_MAX_LOAD_PER_CPU");
    double max_load = max_load_str ? atof(max_load_str) : 1.5;
    
    if (load_per_cpu > max_load) {
        Payload p = {0};
        strcpy(p.success, "false");
        strcpy(p.method, "yt-dlp");
        strcpy(p.username, username);
        strcpy(p.format, format);
        strcpy(p.error, "host overloaded");
        get_timestamp(p.timestamp, sizeof(p.timestamp));
        strcpy(p.status, "overloaded");
        emit_json(&p);
        return 75;
    }

    // Check if yt-dlp exists
    if (!command_exists("yt-dlp")) {
        Payload p = {0};
        strcpy(p.success, "false");
        strcpy(p.method, "yt-dlp");
        strcpy(p.username, username);
        strcpy(p.format, format);
        strcpy(p.error, "yt-dlp not installed");
        get_timestamp(p.timestamp, sizeof(p.timestamp));
        strcpy(p.status, "dependency_missing");
        emit_json(&p);
        return 2;
    }

    // Create temporary directory
    char tmp_dir_template[] = TMP_DIR_TEMPLATE;
    char* tmp_dir = mkdtemp(tmp_dir_template);
    if (!tmp_dir) {
        perror("mkdtemp failed");
        return 1;
    }

    // Cleanup function
    void cleanup() {
        char rm_cmd[1024];
        snprintf(rm_cmd, sizeof(rm_cmd), "rm -rf %s", tmp_dir);
        system(rm_cmd);
    }
    atexit(cleanup);

    // Build paths
    char stdout_path[1024];
    char stderr_path[1024];
    snprintf(stdout_path, sizeof(stdout_path), "%s/stdout.json", tmp_dir);
    snprintf(stderr_path, sizeof(stderr_path), "%s/stderr.log", tmp_dir);

    // Build yt-dlp command
    char live_url[1024];
    snprintf(live_url, sizeof(live_url), "https://www.tiktok.com/@%s/live", username);

    // Execute yt-dlp
    pid_t pid = fork();
    if (pid == 0) {
        // Child process
        int stdout_fd = open(stdout_path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
        int stderr_fd = open(stderr_path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
        if (stdout_fd == -1 || stderr_fd == -1) {
            exit(1);
        }
        dup2(stdout_fd, STDOUT_FILENO);
        dup2(stderr_fd, STDERR_FILENO);
        close(stdout_fd);
        close(stderr_fd);
        
        execlp("yt-dlp", "yt-dlp", "--no-warnings", "--dump-single-json", "--skip-download", 
               "--format", format, live_url, NULL);
        exit(1); // If exec fails
    } else if (pid > 0) {
        // Parent process
        int status;
        waitpid(pid, &status, 0);
        int exit_code = WEXITSTATUS(status);
        
        if (exit_code != 0) {
            // Read stderr
            size_t len;
            char* stderr_content = read_file(stderr_path, &len);
            if (!stderr_content) {
                Payload p = {0};
                strcpy(p.success, "false");
                strcpy(p.method, "yt-dlp");
                strcpy(p.username, username);
                strcpy(p.format, format);
                strcpy(p.error, "could not read error log");
                get_timestamp(p.timestamp, sizeof(p.timestamp));
                strcpy(p.status, "technical_error");
                emit_json(&p);
                return 2;
            }
            
            // Check for offline conditions
            int is_offline = 0;
            if (strstr(stderr_content, "not currently live") ||
                strstr(stderr_content, "No live cdn found") ||
                strstr(stderr_content, "not available") ||
                strstr(stderr_content, "private video")) {
                is_offline = 1;
            }
            
            Payload p = {0};
            strcpy(p.success, "false");
            strcpy(p.method, "yt-dlp");
            strcpy(p.username, username);
            strcpy(p.format, format);
            
            // Truncate error message to 1000 chars
            size_t copy_len = (len > 1000) ? 1000 : len;
            memcpy(p.error, stderr_content, copy_len);
            p.error[copy_len] = '\0';
            
            get_timestamp(p.timestamp, sizeof(p.timestamp));
            strcpy(p.status, is_offline ? "offline" : "technical_error");
            emit_json(&p);
            
            free(stderr_content);
            return is_offline ? 1 : 2;
        }
        
        // Read JSON output and extract URL
        size_t len;
        char* json_content = read_file(stdout_path, &len);
        if (!json_content) {
            Payload p = {0};
            strcpy(p.success, "false");
            strcpy(p.method, "yt-dlp");
            strcpy(p.username, username);
            strcpy(p.format, format);
            strcpy(p.error, "could not read JSON output");
            get_timestamp(p.timestamp, sizeof(p.timestamp));
            strcpy(p.status, "offline");
            emit_json(&p);
            return 1;
        }
        
        // Simple JSON parsing to extract URLs (this is a basic implementation)
        char url[1024] = {0};
        char* pos = strstr(json_content, "\"url\"");
        if (pos) {
            char* start = strchr(pos, ':');
            if (start) {
                start++;
                while (*start == ' ' || *start == '"') start++;
                char* end = start;
                while (*end && *end != '"' && *end != ',' && *end != '}') end++;
                size_t url_len = end - start;
                if (url_len < sizeof(url) - 1) {
                    memcpy(url, start, url_len);
                    url[url_len] = '\0';
                }
            }
        }
        
        // Also check formats array
        if (strlen(url) == 0) {
            pos = strstr(json_content, "\"formats\"");
            if (pos) {
                char* array_start = strchr(pos, '[');
                if (array_start) {
                    char* item = array_start;
                    while ((item = strstr(item, "\"url\""))) {
                        char* start = strchr(item, ':');
                        if (start) {
                            start++;
                            while (*start == ' ' || *start == '"') start++;
                            char* end = start;
                            while (*end && *end != '"' && *end != ',' && *end != '}') end++;
                            size_t url_len = end - start;
                            if (url_len < sizeof(url) - 1) {
                                char temp_url[1024];
                                memcpy(temp_url, start, url_len);
                                temp_url[url_len] = '\0';
                                
                                // Check if it's a valid video URL
                                char lower_url[1024];
                                strcpy(lower_url, temp_url);
                                for (int i = 0; lower_url[i]; i++) {
                                    lower_url[i] = tolower(lower_url[i]);
                                }
                                
                                if (strncmp(temp_url, "https://", 8) == 0 && 
                                    (strstr(lower_url, ".m3u8") || strstr(lower_url, ".flv")) &&
                                    !strstr(lower_url, "only_audio=1")) {
                                    strcpy(url, temp_url);
                                    break;
                                }
                            }
                        }
                        item += 5;
                    }
                }
            }
        }
        
        free(json_content);
        
        if (strlen(url) == 0) {
            Payload p = {0};
            strcpy(p.success, "false");
            strcpy(p.method, "yt-dlp");
            strcpy(p.username, username);
            strcpy(p.format, format);
            strcpy(p.error, "could not extract HTTPS video URL");
            get_timestamp(p.timestamp, sizeof(p.timestamp));
            strcpy(p.status, "offline");
            emit_json(&p);
            return 1;
        }
        
        if (json_flag) {
            Payload p = {0};
            strcpy(p.success, "true");
            strcpy(p.method, "yt-dlp");
            strcpy(p.username, username);
            strcpy(p.url, url);
            strcpy(p.format, format);
            get_timestamp(p.timestamp, sizeof(p.timestamp));
            strcpy(p.status, "live");
            emit_json(&p);
        } else {
            printf("%s\n", url);
        }
        
    } else {
        perror("fork failed");
        return 1;
    }

    return 0;
}
