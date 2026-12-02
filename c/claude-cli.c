// abstraction-provenance: {"artifact_sha256": "df527c36a7a3433fdd714df36a6e393a3d028df6a1e22c23a97f929018efa637", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "c"}
// claude-cli.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <curl/curl.h>
#include <json-c/json.h>

#define DEFAULT_MODEL "claude-fable-5"
#define MAX_BUFFER_SIZE 1024*1024

// Structure to hold HTTP response data
struct string {
    char *ptr;
    size_t len;
};

// Callback function for libcurl to write received data
static size_t WriteCallback(void *ptr, size_t size, size_t nmemb, struct string *s) {
    size_t new_len = s->len + size * nmemb;
    s->ptr = realloc(s->ptr, new_len + 1);
    if (s->ptr == NULL) {
        fprintf(stderr, "Error: realloc failed\n");
        exit(EXIT_FAILURE);
    }
    memcpy(s->ptr + s->len, ptr, size * nmemb);
    s->ptr[new_len] = '\0';
    s->len = new_len;
    return size * nmemb;
}

// Initialize string structure
void init_string(struct string *s) {
    s->len = 0;
    s->ptr = malloc(1);
    if (s->ptr == NULL) {
        fprintf(stderr, "Error: malloc failed\n");
        exit(EXIT_FAILURE);
    }
    s->ptr[0] = '\0';
}

// Read entire file into string
char* read_file(const char* filename) {
    FILE *file = fopen(filename, "r");
    if (!file) {
        perror("Error opening file");
        exit(EXIT_FAILURE);
    }
    
    fseek(file, 0, SEEK_END);
    long fsize = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char *content = malloc(fsize + 1);
    if (!content) {
        fprintf(stderr, "Error: malloc failed\n");
        exit(EXIT_FAILURE);
    }
    
    fread(content, 1, fsize, file);
    content[fsize] = '\0';
    fclose(file);
    
    return content;
}

// Read from stdin
char* read_stdin() {
    size_t bufsize = 1024;
    char *buffer = malloc(bufsize);
    if (!buffer) {
        fprintf(stderr, "Error: malloc failed\n");
        exit(EXIT_FAILURE);
    }
    
    size_t total_size = 0;
    size_t bytes_read;
    while ((bytes_read = fread(buffer + total_size, 1, bufsize - total_size - 1, stdin)) > 0) {
        total_size += bytes_read;
        if (total_size >= bufsize - 1) {
            bufsize *= 2;
            buffer = realloc(buffer, bufsize);
            if (!buffer) {
                fprintf(stderr, "Error: realloc failed\n");
                exit(EXIT_FAILURE);
            }
        }
    }
    buffer[total_size] = '\0';
    
    return buffer;
}

int main(int argc, char *argv[]) {
    // Check API key
    char *api_key = getenv("ANTHROPIC_API_KEY");
    if (!api_key) {
        fprintf(stderr, "Error: ANTHROPIC_API_KEY environment variable is required\n");
        exit(EXIT_FAILURE);
    }
    
    // Get model name
    char *model = getenv("CLAUDE_MODEL");
    if (!model) {
        model = DEFAULT_MODEL;
    }
    
    // Parse arguments
    char *prompt = NULL;
    int file_mode = 0;
    char *filename = NULL;
    
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--file") == 0 || strcmp(argv[i], "-f") == 0) {
            file_mode = 1;
            if (i + 1 < argc) {
                filename = argv[i + 1];
            } else {
                fprintf(stderr, "Error: No file specified\n");
                exit(EXIT_FAILURE);
            }
            break;
        }
    }
    
    if (file_mode) {
        prompt = read_file(filename);
    } else if (argc > 1) {
        // Join command line arguments
        size_t total_len = 0;
        for (int i = 1; i < argc; i++) {
            total_len += strlen(argv[i]) + 1; // +1 for space
        }
        
        prompt = malloc(total_len);
        if (!prompt) {
            fprintf(stderr, "Error: malloc failed\n");
            exit(EXIT_FAILURE);
        }
        
        prompt[0] = '\0';
        for (int i = 1; i < argc; i++) {
            if (i > 1) strcat(prompt, " ");
            strcat(prompt, argv[i]);
        }
    } else if (!isatty(STDIN_FILENO)) {
        // Read from stdin
        prompt = read_stdin();
    }
    
    if (!prompt || strlen(prompt) == 0) {
        fprintf(stderr, "Error: No prompt provided\n");
        fprintf(stderr, "Usage: claude-cli \"your question\"\n");
        exit(EXIT_FAILURE);
    }
    
    // Initialize curl
    CURL *curl;
    CURLcode res;
    
    curl_global_init(CURL_GLOBAL_DEFAULT);
    curl = curl_easy_init();
    
    if (!curl) {
        fprintf(stderr, "Error: Could not initialize curl\n");
        exit(EXIT_FAILURE);
    }
    
    // Prepare request body
    json_object *jobj = json_object_new_object();
    json_object *jmodel = json_object_new_string(model);
    json_object *jmax_tokens = json_object_new_int(4096);
    
    json_object *jmessages = json_object_new_array();
    json_object *jmessage = json_object_new_object();
    json_object *jrole = json_object_new_string("user");
    
    json_object *jcontent = json_object_new_array();
    json_object *jcontent_item = json_object_new_object();
    json_object *jcontent_type = json_object_new_string("text");
    json_object *jcontent_text = json_object_new_string(prompt);
    
    json_object_object_add(jcontent_item, "type", jcontent_type);
    json_object_object_add(jcontent_item, "text", jcontent_text);
    json_object_array_add(jcontent, jcontent_item);
    
    json_object_object_add(jmessage, "role", jrole);
    json_object_object_add(jmessage, "content", jcontent);
    json_object_array_add(jmessages, jmessage);
    
    json_object_object_add(jobj, "model", jmodel);
    json_object_object_add(jobj, "max_tokens", jmax_tokens);
    json_object_object_add(jobj, "messages", jmessages);
    
    const char *json_str = json_object_to_json_string(jobj);
    
    // Set up curl request
    struct string response;
    init_string(&response);
    
    struct curl_slist *headers = NULL;
    char auth_header[256];
    snprintf(auth_header, sizeof(auth_header), "x-api-key: %s", api_key);
    headers = curl_slist_append(headers, auth_header);
    headers = curl_slist_append(headers, "Content-Type: application/json");
    headers = curl_slist_append(headers, "anthropic-version: 2023-06-01");
    
    curl_easy_setopt(curl, CURLOPT_URL, "https://api.anthropic.com/v1/messages");
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS, json_str);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
    
    // Perform request
    res = curl_easy_perform(curl);
    
    if (res != CURLE_OK) {
        fprintf(stderr, "Error: curl_easy_perform failed: %s\n", curl_easy_strerror(res));
        exit(EXIT_FAILURE);
    }
    
    // Parse response
    json_object *resp_obj = json_tokener_parse(response.ptr);
    if (!resp_obj) {
        fprintf(stderr, "Error: Failed to parse JSON response\n");
        exit(EXIT_FAILURE);
    }
    
    json_object *content_array;
    if (json_object_object_get_ex(resp_obj, "content", &content_array)) {
        if (json_object_is_type(content_array, json_type_array)) {
            int array_len = json_object_array_length(content_array);
            for (int i = 0; i < array_len; i++) {
                json_object *item = json_object_array_get_idx(content_array, i);
                json_object *type_obj, *text_obj;
                
                if (json_object_object_get_ex(item, "type", &type_obj) &&
                    json_object_object_get_ex(item, "text", &text_obj)) {
                    
                    const char *type_str = json_object_get_string(type_obj);
                    if (strcmp(type_str, "text") == 0) {
                        printf("%s\n", json_object_get_string(text_obj));
                    }
                }
            }
        }
    }
    
    // Cleanup
    json_object_put(jobj);
    json_object_put(resp_obj);
    free(response.ptr);
    free(prompt);
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    curl_global_cleanup();
    
    return 0;
}
