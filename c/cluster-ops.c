// abstraction-provenance: {"artifact_sha256": "4851d9460bf308bc266722e13cdcb08e9d8d0d2be6510f902388e6c229d21752", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "c"}
// cluster-ops.sh — portiert nach c
// Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>
#include <signal.h>
#include <unistd.h>

#define TIMEOUT 5L
#define MAX_NODES 100
#define MAX_NODE_LENGTH 256

char nodes[MAX_NODES][MAX_NODE_LENGTH];
int node_count = 0;

// Callback function to ignore response body
size_t write_callback(void *contents, size_t size, size_t nmemb, void *userp) {
    (void)contents;
    (void)userp;
    return size * nmemb;
}

void usage(const char *program_name) {
    fprintf(stderr, "Usage: %s [health|restart|logs]\n", program_name);
    exit(1);
}

int health() {
    int ok = 0, fail = 0;
    CURL *curl;
    CURLcode res;
    
    curl = curl_easy_init();
    if (!curl) {
        fprintf(stderr, "Failed to initialize curl\n");
        return 0;
    }
    
    // Set timeout
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, TIMEOUT);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, write_callback);
    
    for (int i = 0; i < node_count; i++) {
        char url[512];
        snprintf(url, sizeof(url), "http://%s/health", nodes[i]);
        
        curl_easy_setopt(curl, CURLOPT_URL, url);
        res = curl_easy_perform(curl);
        
        if (res == CURLE_OK) {
            printf("  OK    %s\n", nodes[i]);
            ok++;
        } else {
            printf("  FAIL  %s\n", nodes[i]);
            fail++;
        }
    }
    
    curl_easy_cleanup(curl);
    
    printf("--- %d OK / %d FAIL\n", ok, fail);
    return (fail == 0) ? 1 : 0;
}

void restart() {
    CURL *curl;
    CURLcode res;
    
    curl = curl_easy_init();
    if (!curl) {
        fprintf(stderr, "Failed to initialize curl\n");
        return;
    }
    
    curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, "POST");
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, TIMEOUT);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, write_callback);
    
    for (int i = 0; i < node_count; i++) {
        char url[512];
        printf("Restarting %s...\n", nodes[i]);
        snprintf(url, sizeof(url), "http://%s/admin/restart", nodes[i]);
        
        curl_easy_setopt(curl, CURLOPT_URL, url);
        res = curl_easy_perform(curl);
        
        if (res != CURLE_OK) {
            printf("  WARNING: %s did not respond\n", nodes[i]);
        }
    }
    
    curl_easy_cleanup(curl);
}

void logs(const char *node) {
    CURL *curl;
    CURLcode res;
    char url[512];
    
    printf("Streaming logs from %s (Ctrl+C to stop)...\n", node);
    snprintf(url, sizeof(url), "http://%s/logs/stream", node);
    
    curl = curl_easy_init();
    if (!curl) {
        fprintf(stderr, "Failed to initialize curl\n");
        return;
    }
    
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, fwrite);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, stdout);
    
    res = curl_easy_perform(curl);
    
    if (res != CURLE_OK) {
        fprintf(stderr, "Error streaming logs: %s\n", curl_easy_strerror(res));
    }
    
    curl_easy_cleanup(curl);
}

void parse_nodes(const char *nodes_str) {
    const char *delim = " ";
    char *token;
    char *saveptr;
    char *nodes_copy = strdup(nodes_str);
    
    token = strtok_r(nodes_copy, delim, &saveptr);
    while (token != NULL && node_count < MAX_NODES) {
        strncpy(nodes[node_count], token, MAX_NODE_LENGTH - 1);
        nodes[node_count][MAX_NODE_LENGTH - 1] = '\0';
        node_count++;
        token = strtok_r(NULL, delim, &saveptr);
    }
    
    free(nodes_copy);
}

int main(int argc, char *argv[]) {
    const char *nodes_env = getenv("OPENCLAW_NODES");
    const char *command;
    
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    // Parse nodes from environment variable or use defaults
    if (nodes_env && strlen(nodes_env) > 0) {
        parse_nodes(nodes_env);
    } else {
        strcpy(nodes[0], "localhost:8080");
        strcpy(nodes[1], "localhost:8081");
        node_count = 2;
    }
    
    command = (argc > 1) ? argv[1] : "health";
    
    if (strcmp(command, "health") == 0) {
        int result = health();
        curl_global_cleanup();
        return result ? 0 : 1;
    } else if (strcmp(command, "restart") == 0) {
        restart();
    } else if (strcmp(command, "logs") == 0) {
        const char *target_node = (argc > 2) ? argv[2] : nodes[0];
        logs(target_node);
    } else {
        usage(argv[0]);
    }
    
    curl_global_cleanup();
    return 0;
}
