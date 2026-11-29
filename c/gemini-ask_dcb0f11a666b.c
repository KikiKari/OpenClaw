// abstraction-provenance: {"artifact_sha256": "3bb0cc3a022182083b7c08736ab705cd67a036ca17b3279d69c2181e47852bc0", "source_sha256": "9411ee01f75190a7b3bf9f276fc6bb624d2c943629885c1ddfc9f71a0039070e", "target_language": "c"}
// gemini-ask.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:scripts/gemini-ask.js
// auch in: OpenClaw@gateway2:scripts/gemini-ask.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <curl/curl.h>
#include <json-c/json.h>

#define DEFAULT_MODEL "gemini-pro"
#define MAX_BUFFER_SIZE 1024*1024

// Structure to hold HTTP response data
struct string {
    char *ptr;
    size_t len;
};

// Callback function for curl to write response data
static size_t WriteCallback(void *ptr, size_t size, size_t nmemb, struct string *s) {
    size_t new_len = s->len + size * nmemb;
    char *tmp_ptr = realloc(s->ptr, new_len + 1);
    if (tmp_ptr == NULL) {
        fprintf(stderr, "Error: realloc failed\n");
        exit(EXIT_FAILURE);
    }
    s->ptr = tmp_ptr;
    memcpy(s->ptr + s->len, ptr, size * nmemb);
    s->ptr[new_len] = '\0';
    s->len = new_len;
    return size * nmemb;
}

// Initialize string structure
void init_string(struct string *s) {
    s->len = 0;
    s->ptr = malloc(s->len+1);
    if (s->ptr == NULL) {
        fprintf(stderr, "Error: malloc failed\n");
        exit(EXIT_FAILURE);
    }
    s->ptr[0] = '\0';
}

// Print usage information
void print_usage() {
    fprintf(stderr, "Error: No prompt provided\n");
    fprintf(stderr, "Usage: gemini-ask \"your question\"\n");
    fprintf(stderr, "       gemini-ask --model gemini-pro \"your question\"\n");
    fprintf(stderr, "       echo \"your question\" | gemini-ask\n");
}

// Read entire file into string
char* read_file(const char* filename) {
    FILE *file = fopen(filename, "rb");
    if (!file) {
        fprintf(stderr, "Error: Could not open file %s\n", filename);
        exit(EXIT_FAILURE);
    }
    
    fseek(file, 0, SEEK_END);
    long length = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char *content = malloc(length + 1);
    if (!content) {
        fprintf(stderr, "Error: malloc failed\n");
        fclose(file);
        exit(EXIT_FAILURE);
    }
    
    fread(content, 1, length, file);
    content[length] = '\0';
    fclose(file);
    return content;
}

// Read from stdin
char* read_stdin() {
    size_t bufsize = 1024;
    size_t total_size = 0;
    char *buffer = malloc(bufsize);
    if (!buffer) {
        fprintf(stderr, "Error: malloc failed\n");
        exit(EXIT_FAILURE);
    }
    
    char ch;
    while ((ch = getchar()) != EOF) {
        if (total_size >= bufsize - 1) {
            bufsize *= 2;
            char *tmp = realloc(buffer, bufsize);
            if (!tmp) {
                fprintf(stderr, "Error: realloc failed\n");
                free(buffer);
                exit(EXIT_FAILURE);
            }
            buffer = tmp;
        }
        buffer[total_size++] = ch;
    }
    buffer[total_size] = '\0';
    return buffer;
}

int main(int argc, char *argv[]) {
    // Check API key
    char *api_key = getenv("GEMINI_API_KEY");
    if (!api_key) {
        fprintf(stderr, "Error: GEMINI_API_KEY environment variable is required\n");
        exit(EXIT_FAILURE);
    }
    
    // Get model name
    char *model_name = getenv("GEMINI_MODEL");
    if (!model_name) {
        model_name = DEFAULT_MODEL;
    }
    
    // Parse arguments
    char *prompt = NULL;
    char *system_prompt = NULL;
    int i;
    
    for (i = 1; i < argc; i++) {
        if ((strcmp(argv[i], "--model") == 0 || strcmp(argv[i], "-m") == 0) && i + 1 < argc) {
            model_name = argv[i + 1];
            // Skip these two arguments in next iterations
            memmove(&argv[i], &argv[i + 2], (argc - i - 2) * sizeof(char*));
            argc -= 2;
            i--;
        } else if ((strcmp(argv[i], "--system") == 0 || strcmp(argv[i], "-s") == 0) && i + 1 < argc) {
            system_prompt = argv[i + 1];
            // Skip these two arguments in next iterations
            memmove(&argv[i], &argv[i + 2], (argc - i - 2) * sizeof(char*));
            argc -= 2;
            i--;
        } else if ((strcmp(argv[i], "--file") == 0 || strcmp(argv[i], "-f") == 0) && i + 1 < argc) {
            prompt = read_file(argv[i + 1]);
            // Skip these two arguments in next iterations
            memmove(&argv[i], &argv[i + 2], (argc - i - 2) * sizeof(char*));
            argc -= 2;
            i--;
        }
    }
    
    // Handle remaining arguments as prompt or read from stdin
    if (!prompt) {
        if (argc > 1) {
            // Join remaining arguments
            size_t total_len = 0;
            for (i = 1; i < argc; i++) {
                total_len += strlen(argv[i]) + 1; // +1 for space
            }
            
            prompt = malloc(total_len);
            if (!prompt) {
                fprintf(stderr, "Error: malloc failed\n");
                exit(EXIT_FAILURE);
            }
            
            prompt[0] = '\0';
            for (i = 1; i < argc; i++) {
                if (i > 1) strcat(prompt, " ");
                strcat(prompt, argv[i]);
            }
        } else if (!isatty(STDIN_FILENO)) {
            prompt = read_stdin();
        }
    }
    
    if (!prompt || strlen(prompt) == 0) {
        print_usage();
        exit(EXIT_FAILURE);
    }
    
    // Build JSON request
    json_object *request_json = json_object_new_object();
    json_object *contents_array = json_object_new_array();
    json_object *content_obj = json_object_new_object();
    json_object *role_obj = json_object_new_string("user");
    json_object *parts_array = json_object_new_array();
    json_object *part_obj = json_object_new_object();
    json_object *text_obj = json_object_new_string(prompt);
    
    json_object_object_add(part_obj, "text", text_obj);
    json_object_array_add(parts_array, part_obj);
    json_object_object_add(content_obj, "role", role_obj);
    json_object_object_add(content_obj, "parts", parts_array);
    json_object_array_add(contents_array, content_obj);
    
    json_object_object_add(request_json, "contents", contents_array);
    
    // Add generation config
    json_object *config_obj = json_object_new_object();
    json_object_object_add(config_obj, "maxOutputTokens", json_object_new_int(8192));
    json_object_object_add(config_obj, "temperature", json_object_new_double(0.7));
    json_object_object_add(config_obj, "topP", json_object_new_double(0.95));
    json_object_object_add(request_json, "generationConfig", config_obj);
    
    const char *json_str = json_object_to_json_string(request_json);
    
    // Build URL
    char url[512];
    snprintf(url, sizeof(url), "https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s", 
             model_name, api_key);
    
    // Initialize curl
    CURL *curl = curl_easy_init();
    if (!curl) {
        fprintf(stderr, "Error: curl initialization failed\n");
        exit(EXIT_FAILURE);
    }
    
    struct string response_data;
    init_string(&response_data);
    
    // Set curl options
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS, json_str);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response_data);
    
    struct curl_slist *headers = NULL;
    headers = curl_slist_append(headers, "Content-Type: application/json");
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    
    // Perform request
    CURLcode res = curl_easy_perform(curl);
    if (res != CURLE_OK) {
        fprintf(stderr, "Error: curl request failed: %s\n", curl_easy_strerror(res));
        curl_easy_cleanup(curl);
        curl_slist_free_all(headers);
        json_object_put(request_json);
        free(prompt);
        free(response_data.ptr);
        exit(EXIT_FAILURE);
    }
    
    // Parse response
    json_object *response_json = json_tokener_parse(response_data.ptr);
    if (!response_json) {
        fprintf(stderr, "Error: Failed to parse response JSON\n");
        fprintf(stderr, "Response: %s\n", response_data.ptr);
        curl_easy_cleanup(curl);
        curl_slist_free_all(headers);
        json_object_put(request_json);
        free(prompt);
        free(response_data.ptr);
        exit(EXIT_FAILURE);
    }
    
    // Extract text from response
    json_object *candidates_array, *candidate_obj, *content_obj_resp, *parts_array_resp, *part_obj_resp, *text_obj_resp;
    if (json_object_object_get_ex(response_json, "candidates", &candidates_array)) {
        if (json_object_array_length(candidates_array) > 0) {
            candidate_obj = json_object_array_get_idx(candidates_array, 0);
            if (json_object_object_get_ex(candidate_obj, "content", &content_obj_resp)) {
                if (json_object_object_get_ex(content_obj_resp, "parts", &parts_array_resp)) {
                    if (json_object_array_length(parts_array_resp) > 0) {
                        part_obj_resp = json_object_array_get_idx(parts_array_resp, 0);
                        if (json_object_object_get_ex(part_obj_resp, "text", &text_obj_resp)) {
                            printf("%s\n", json_object_get_string(text_obj_resp));
                        }
                    }
                }
            }
        }
    } else {
        // Check for error
        json_object *error_obj, *message_obj;
        if (json_object_object_get_ex(response_json, "error", &error_obj)) {
            if (json_object_object_get_ex(error_obj, "message", &message_obj)) {
                fprintf(stderr, "Error: %s\n", json_object_get_string(message_obj));
            } else {
                fprintf(stderr, "Error: Unknown API error\n");
            }
        } else {
            fprintf(stderr, "Error: Unexpected response format\n");
        }
    }
    
    // Cleanup
    curl_easy_cleanup(curl);
    curl_slist_free_all(headers);
    json_object_put(request_json);
    json_object_put(response_json);
    free(prompt);
    free(response_data.ptr);
    
    return 0;
}
