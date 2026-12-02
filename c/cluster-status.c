// abstraction-provenance: {"artifact_sha256": "f968126f949c6aa7fe9d80057268ee16b0a2fa9d11c5e336c7f88fb525f2fb4d", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "c"}
// cluster-status.rb — portiert nach c
// Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>
#include <unistd.h>

#define TIMEOUT 3

struct string {
  char *ptr;
  size_t len;
};

// Callback function for writing received data
static size_t write_callback(void *ptr, size_t size, size_t nmemb, struct string *s) {
  size_t new_len = s->len + size * nmemb;
  char *tmp = realloc(s->ptr, new_len + 1);
  if (tmp == NULL) {
    fprintf(stderr, "realloc() failed\n");
    exit(EXIT_FAILURE);
  }
  s->ptr = tmp;
  memcpy(s->ptr + s->len, ptr, size * nmemb);
  s->ptr[new_len] = '\0';
  s->len = new_len;
  return size * nmemb;
}

typedef struct {
  char node[256];
  long status;
  int ok;
  char error[256];
} node_result;

node_result check_node(const char* host, const char* port) {
  node_result result;
  snprintf(result.node, sizeof(result.node), "%s:%s", host, port);
  
  CURL *curl;
  CURLcode res;
  long response_code = 0;
  
  struct string s;
  s.len = 0;
  s.ptr = malloc(1);
  if (s.ptr == NULL) {
    fprintf(stderr, "malloc() failed\n");
    exit(EXIT_FAILURE);
  }
  s.ptr[0] = '\0';
  
  curl = curl_easy_init();
  if(curl) {
    char url[512];
    snprintf(url, sizeof(url), "http://%s:%s/health", host, port);
    
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, write_callback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &s);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, TIMEOUT);
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, TIMEOUT);
    
    res = curl_easy_perform(curl);
    
    if(res != CURLE_OK) {
      result.status = 0;
      result.ok = 0;
      snprintf(result.error, sizeof(result.error), "%s", curl_easy_strerror(res));
    } else {
      curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response_code);
      result.status = response_code;
      result.ok = (response_code == 200);
    }
    
    curl_easy_cleanup(curl);
  } else {
    result.status = 0;
    result.ok = 0;
    snprintf(result.error, sizeof(result.error), "Failed to initialize CURL");
  }
  
  free(s.ptr);
  return result;
}

int main() {
  // Get nodes from environment variable or use default
  char* nodes_env = getenv("OPENCLAW_NODES");
  char* nodes_str = nodes_env ? nodes_env : "localhost:8080,localhost:8081";
  
  // Count number of nodes
  int node_count = 1;
  for (int i = 0; nodes_str[i]; i++) {
    if (nodes_str[i] == ',') node_count++;
  }
  
  // Parse nodes into array
  char** nodes = malloc(node_count * sizeof(char*));
  char* temp_nodes = strdup(nodes_str);
  char* token = strtok(temp_nodes, ",");
  int i = 0;
  while (token != NULL && i < node_count) {
    nodes[i] = strdup(token);
    token = strtok(NULL, ",");
    i++;
  }
  
  // Initialize curl globally
  curl_global_init(CURL_GLOBAL_DEFAULT);
  
  // Check each node
  node_result* results = malloc(node_count * sizeof(node_result));
  for (int j = 0; j < node_count; j++) {
    char* host = strtok(nodes[j], ":");
    char* port = strtok(NULL, ":");
    if (port == NULL) port = "8080";
    
    results[j] = check_node(host, port);
  }
  
  // Print results
  for (int j = 0; j < node_count; j++) {
    printf("%s %s — %ld\n", 
           results[j].ok ? "✓" : "✗",
           results[j].node,
           results[j].status);
  }
  
  // Cleanup
  for (int j = 0; j < node_count; j++) {
    free(nodes[j]);
  }
  free(nodes);
  free(temp_nodes);
  free(results);
  
  curl_global_cleanup();
  
  return 0;
}
