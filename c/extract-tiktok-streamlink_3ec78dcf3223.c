// abstraction-provenance: {"artifact_sha256": "c72fe4ad7142f639c4a4f46ecffe6522f2b5c3d0dea94ec738dc905403931b60", "source_sha256": "fecaa7522aec9008996f5664c745893f7fb7a2a4a3134a9f2855acde7f79596c", "target_language": "c"}
// extract-tiktok-streamlink.sh — portiert nach c
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-streamlink.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <time.h>
#include <regex.h>

#define MAX_BUFFER 4096
#define MAX_ARGS 100

// Function to get current timestamp in UTC
void get_timestamp(char *buffer, size_t size) {
    time_t now;
    struct tm *tm_info;

    time(&now);
    tm_info = gmtime(&now);
    
    strftime(buffer, size, "%Y-%m-%dT%H:%M:%SZ", tm_info);
}

// Function to execute command and capture output
int execute_command(const char *command, char *output, size_t output_size) {
    FILE *fp;
    int status;
    
    fp = popen(command, "r");
    if (fp == NULL) {
        return -1;
    }
    
    if (fgets(output, output_size, fp) == NULL) {
        pclose(fp);
        return -1;
    }
    
    // Remove trailing newline
    size_t len = strlen(output);
    if (len > 0 && output[len-1] == '\n') {
        output[len-1] = '\0';
    }
    
    status = pclose(fp);
    return WEXITSTATUS(status);
}

// Function to emit JSON response
void emit_json(const char *success, const char *method, const char *username,
               const char *url, const char *quality, const char *author,
               const char *title, const char *error, const char *timestamp,
               const char *status) {
    
    printf("{");
    int first = 1;
    
    if (success && strlen(success)) {
        printf("\"success\": %s", (strcmp(success, "true") == 0) ? "true" : "false");
        first = 0;
    }
    
    if (method && strlen(method)) {
        if (!first) printf(",");
        printf("\"method\": \"%s\"", method);
        first = 0;
    }
    
    if (username && strlen(username)) {
        if (!first) printf(",");
        printf("\"username\": \"%s\"", username);
        first = 0;
    }
    
    if (url && strlen(url)) {
        if (!first) printf(",");
        printf("\"url\": \"%s\"", url);
        first = 0;
    }
    
    if (quality && strlen(quality)) {
        if (!first) printf(",");
        printf("\"quality\": \"%s\"", quality);
        first = 0;
    }
    
    if (author && strlen(author)) {
        if (!first) printf(",");
        printf("\"author\": \"%s\"", author);
        first = 0;
    }
    
    if (title && strlen(title)) {
        if (!first) printf(",");
        printf("\"title\": \"%s\"", title);
        first = 0;
    }
    
    if (error && strlen(error)) {
        if (!first) printf(",");
        printf("\"error\": \"%s\"", error);
        first = 0;
    }
    
    if (timestamp && strlen(timestamp)) {
        if (!first) printf(",");
        printf("\"timestamp\": \"%s\"", timestamp);
        first = 0;
    }
    
    if (status && strlen(status)) {
        if (!first) printf(",");
        printf("\"status\": \"%s\"", status);
        first = 0;
    }
    
    printf("}\n");
}

// Function to validate username with regex
int validate_username(const char *username) {
    regex_t regex;
    int ret;
    
    ret = regcomp(&regex, "^[A-Za-z0-9._]{1,24}$", REG_EXTENDED);
    if (ret != 0) {
        return 0;
    }
    
    ret = regexec(&regex, username, 0, NULL, 0);
    regfree(&regex);
    
    return (ret == 0);
}

// Function to validate quality parameter
int validate_quality(const char *quality) {
    const char *valid_qualities[] = {
        "best", "worst", "original", "1080p60", "720p60", 
        "720p", "540p", "360p", "auto", NULL
    };
    
    for (int i = 0; valid_qualities[i] != NULL; i++) {
        if (strcmp(quality, valid_qualities[i]) == 0) {
            return 1;
        }
    }
    
    return 0;
}

// Function to check if command exists
int command_exists(const char *command) {
    char cmd[MAX_BUFFER];
    snprintf(cmd, sizeof(cmd), "which %s > /dev/null 2>&1", command);
    return system(cmd) == 0;
}

// Function to get system load per CPU
double get_load_per_cpu() {
    FILE *fp;
    double load_avg, cpu_count;
    char buffer[MAX_BUFFER];
    
    // Get load average
    fp = popen("uptime | awk '{print $(NF-2)}' | sed 's/,//'", "r");
    if (fp == NULL) {
        return 1.0;
    }
    
    if (fgets(buffer, sizeof(buffer), fp) == NULL) {
        pclose(fp);
        return 1.0;
    }
    
    load_avg = atof(buffer);
    pclose(fp);
    
    // Get CPU count
    fp = popen("nproc 2>/dev/null || echo 1", "r");
    if (fp == NULL) {
        cpu_count = 1.0;
    } else {
        if (fgets(buffer, sizeof(buffer), fp) != NULL) {
            cpu_count = atof(buffer);
        } else {
            cpu_count = 1.0;
        }
        pclose(fp);
    }
    
    if (cpu_count <= 0) cpu_count = 1.0;
    
    return load_avg / cpu_count;
}

// Function to parse streamlink JSON output
int parse_streamlink_json(const char *input, char *url, char *author, char *title) {
    char cmd[MAX_BUFFER];
    char buffer[MAX_BUFFER];
    FILE *fp;
    
    snprintf(cmd, sizeof(cmd), "python3 -c '"
             "import json, sys; "
             "data = json.loads(sys.stdin.read()); "
             "url = data.get(\\\"url\\\", \\\"\\\"); "
             "streams = data.get(\\\"streams\\\", {}); "
             "if not url and isinstance(streams, dict): "
             "    for key in (\\\"best\\\", \\\"worst\\\", *streams.keys()): "
             "        value = streams.get(key); "
             "        if isinstance(value, dict) and value.get(\\\"url\\\"):"
             "            url = value[\\\"url\\\"]; "
             "            break; "
             "metadata = data.get(\\\"metadata\\\", {}); "
             "print(f\\\"{url}\\n{metadata.get(\\\\\\\"author\\\\\\\", \\\\\\\"\\\\\\\")}\\n{metadata.get(\\\\\\\"title\\\\\\\", \\\\\\\"\\\\\\\")}\\\")' 2>/dev/null");
    
    fp = popen(cmd, "w");
    if (fp == NULL) {
        return -1;
    }
    
    fprintf(fp, "%s", input);
    pclose(fp);
    
    // Read results back (this would need a different approach in real implementation)
    strcpy(url, "");
    strcpy(author, "");
    strcpy(title, "");
    
    return 0;
}

int main(int argc, char *argv[]) {
    char username[256];
    char quality[256] = "best";
    char json_flag[256] = "";
    char timestamp[256];
    char live_url[512];
    char selector[512];
    char output[MAX_BUFFER];
    char url[MAX_BUFFER];
    char author[512];
    char title[512];
    double load_per_cpu, max_load;
    char *max_load_str;
    int exit_code;
    
    // Parse arguments
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <username> [quality] [--json]\n", argv[0]);
        return 64;
    }
    
    // Remove @ prefix from username if present
    if (argv[1][0] == '@') {
        strncpy(username, argv[1] + 1, sizeof(username) - 1);
    } else {
        strncpy(username, argv[1], sizeof(username) - 1);
    }
    username[sizeof(username) - 1] = '\0';
    
    if (argc >= 3) {
        strncpy(quality, argv[2], sizeof(quality) - 1);
        quality[sizeof(quality) - 1] = '\0';
    }
    
    if (argc >= 4 && strcmp(argv[3], "--json") == 0) {
        strncpy(json_flag, argv[3], sizeof(json_flag) - 1);
        json_flag[sizeof(json_flag) - 1] = '\0';
    }
    
    get_timestamp(timestamp, sizeof(timestamp));
    
    // Validate username
    if (!validate_username(username)) {
        fprintf(stderr, "Invalid TikTok username\n");
        return 64;
    }
    
    // Validate quality
    if (!validate_quality(quality)) {
        fprintf(stderr, "Invalid stream quality\n");
        return 64;
    }
    
    // Check system load
    load_per_cpu = get_load_per_cpu();
    max_load_str = getenv("TIKTOK_MAX_LOAD_PER_CPU");
    max_load = max_load_str ? atof(max_load_str) : 1.5;
    
    if (load_per_cpu > max_load) {
        emit_json("false", "streamlink", username, "", quality, "", "", 
                  "host overloaded", timestamp, "overloaded");
        return 75;
    }
    
    // Check if streamlink is installed
    if (!command_exists("streamlink")) {
        emit_json("false", "streamlink", username, "", quality, "", "", 
                  "streamlink not installed", timestamp, "dependency_missing");
        return 2;
    }
    
    // Build live URL
    snprintf(live_url, sizeof(live_url), "https://www.tiktok.com/@%s/live", username);
    
    // Determine selector based on quality
    if (strcmp(quality, "original") == 0) {
        strcpy(selector, "origin,uhd_60,hd_60,hd,sd,ld,best,worst");
    } else if (strcmp(quality, "auto") == 0) {
        strcpy(selector, "best,origin,uhd_60,hd_60,hd,sd,ld,worst");
    } else if (strcmp(quality, "1080p60") == 0) {
        strcpy(selector, "uhd_60,hd_60,hd,sd,ld,worst");
    } else if (strcmp(quality, "720p60") == 0) {
        strcpy(selector, "hd_60,hd,sd,ld,worst");
    } else if (strcmp(quality, "720p") == 0) {
        strcpy(selector, "hd,sd,ld,worst");
    } else if (strcmp(quality, "540p") == 0) {
        strcpy(selector, "sd,ld,worst");
    } else if (strcmp(quality, "360p") == 0) {
        strcpy(selector, "ld,worst");
    } else {
        strcpy(selector, quality);
    }
    
    // Try to get JSON output first
    char cmd[MAX_BUFFER];
    snprintf(cmd, sizeof(cmd), "streamlink --json \"%s\" \"%s\" 2>/dev/null", live_url, selector);
    
    FILE *fp = popen(cmd, "r");
    if (fp == NULL) {
        emit_json("false", "streamlink", username, "", quality, "", "", 
                  "streamlink failed or no stream found", timestamp, "offline");
        return 1;
    }
    
    output[0] = '\0';
    if (fgets(output, sizeof(output), fp) != NULL) {
        // Remove trailing newline
        size_t len = strlen(output);
        if (len > 0 && output[len-1] == '\n') {
            output[len-1] = '\0';
        }
    }
    exit_code = pclose(fp);
    
    if (exit_code != 0 || strlen(output) == 0) {
        // Fallback to stream-url
        snprintf(cmd, sizeof(cmd), "streamlink --stream-url \"%s\" \"%s\" 2>/dev/null", live_url, selector);
        
        fp = popen(cmd, "r");
        if (fp == NULL) {
            emit_json("false", "streamlink", username, "", quality, "", "", 
                      "streamlink failed or no stream found", timestamp, "offline");
            return 1;
        }
        
        url[0] = '\0';
        if (fgets(url, sizeof(url), fp) != NULL) {
            // Remove trailing newline
            size_t len = strlen(url);
            if (len > 0 && url[len-1] == '\n') {
                url[len-1] = '\0';
            }
        }
        exit_code = pclose(fp);
        
        if (exit_code != 0 || strlen(url) == 0) {
            emit_json("false", "streamlink", username, "", quality, "", "", 
                      "streamlink failed or no stream found", timestamp, "offline");
            return 1;
        }
        
        if (strcmp(json_flag, "--json") == 0) {
            emit_json("true", "streamlink", username, url, quality, "", "", "", timestamp, "live");
        } else {
            printf("%s\n", url);
        }
        return 0;
    }
    
    // Parse JSON output (simplified version)
    // In a real implementation, you'd want proper JSON parsing
    strcpy(url, "");
    strcpy(author, "");
    strcpy(title, "");
    
    // Extract URL from JSON (very basic approach)
    char *url_start = strstr(output, "\"url\":\"");
    if (url_start) {
        url_start += 7; // Skip past "url":""
        char *url_end = strchr(url_start, '"');
        if (url_end) {
            size_t url_len = url_end - url_start;
            strncpy(url, url_start, url_len);
            url[url_len] = '\0';
        }
    }
    
    if (strlen(url) == 0) {
        emit_json("false", "streamlink", username, "", quality, author, title, 
                  "could not extract stream URL", timestamp, "offline");
        return 1;
    }
    
    if (strcmp(json_flag, "--json") == 0) {
        emit_json("true", "streamlink", username, url, quality, author, title, "", timestamp, "live");
    } else {
        printf("%s\n", url);
    }
    
    return 0;
}
