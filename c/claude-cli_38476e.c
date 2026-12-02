// abstraction-provenance: {"artifact_sha256": "76852222c4827f0922f8d7f8080fe7452da9d05876da7d078b8756b1087cc072", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "c"}
// claude-cli.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <curl/curl.h>

#define DEFAULT_MODEL "claude-haiku-4-5"
#define MAX_TOKENS 4096

// Structure to hold HTTP response data
struct MemoryStruct {
    char *memory;
    size_t size;
};

// Callback function for curl to write response data
static size_t WriteMemoryCallback(void *contents, size_t size, size_t nmemb, struct MemoryStruct *mem) {
    size_t realsize = size * nmemb;
    char *ptr = realloc(mem->memory, mem->size + realsize + 1);
    if(ptr == NULL) {
        fprintf(stderr, "Error: Not enough memory\n");
        return 0;
    }

    mem->memory = ptr;
    memcpy(&(mem->memory[mem->size]), contents, realsize);
    mem->size += realsize;
    mem->memory[mem->size] = 0;

    return realsize;
}

// Function to read file content
char* read_file(const char* filename) {
    FILE *file = fopen(filename, "rb");
    if (!file) {
        perror("Error opening file");
        return NULL;
    }

    fseek(file, 0, SEEK_END);
    long length = ftell(file);
    fseek(file, 0, SEEK_SET);

    char *content = malloc(length + 1);
    if (!content) {
        fclose(file);
        return NULL;
    }

    fread(content, 1, length, file);
    content[length] = '\0';
    fclose(file);
    return content;
}

// Function to read from stdin
char* read_stdin() {
    size_t bufsize = 1024;
    char *buffer = malloc(bufsize);
    if (!buffer) return NULL;

    size_t total_size = 0;
    size_t bytes_read;
    
    while ((bytes_read = fread(buffer + total_size, 1, bufsize - total_size - 1, stdin)) > 0) {
        total_size += bytes_read;
        if (total_size >= bufsize - 1) {
            bufsize *= 2;
            char *new_buffer = realloc(buffer, bufsize);
            if (!new_buffer) {
                free(buffer);
                return NULL;
            }
            buffer = new_buffer;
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
        exit(1);
    }

    // Get model from environment or use default
    char *model = getenv("CLAUDE_MODEL");
    if (!model) model = DEFAULT_MODEL;

    // Parse arguments
    char *prompt = NULL;
    
    for (int i = 1; i < argc; i++) {
        if ((strcmp(argv[i], "--file") == 0 || strcmp(argv[i], "-f") == 0) && i + 1 < argc) {
            prompt = read_file(argv[i + 1]);
            if (!prompt) {
                fprintf(stderr, "Error: Could not read file %s\n", argv[i + 1]);
                exit(1);
            }
            break;
        }
    }
    
    if (!prompt && argc > 1) {
        // Check if we have non-option arguments
        int has_options = 0;
        for (int i = 1; i < argc; i++) {
            if (strcmp(argv[i], "--file") == 0 || strcmp(argv[i], "-f") == 0) {
                has_options = 1;
                i++; // Skip next argument
                continue;
            }
        }
        
        if (!has_options || argc > 1 + 2*has_options) {
            // Build prompt from remaining arguments
            size_t total_len = 0;
            for (int i = 1; i < argc; i++) {
                if (strcmp(argv[i], "--file") == 0 || strcmp(argv[i], "-f") == 0) {
                    i++; // Skip file argument
                    continue;
                }
                total_len += strlen(argv[i]) + 1; // +1 for space
            }
            
            prompt = malloc(total_len + 1);
            if (prompt) {
                prompt[0] = '\0';
                int first = 1;
                for (int i = 1; i < argc; i++) {
                    if (strcmp(argv[i], "--file") == 0 || strcmp(argv[i], "-f") == 0) {
                        i++; // Skip file argument
                        continue;
                    }
                    if (!first) strcat(prompt, " ");
                    strcat(prompt, argv[i]);
                    first = 0;
                }
            }
        }
    }
    
    if (!prompt && !isatty(STDIN_FILENO)) {
        // Read from stdin
        prompt = read_stdin();
    }

    if (!prompt || strlen(prompt) == 0) {
        fprintf(stderr, "Error: No prompt provided\n");
        fprintf(stderr, "Usage: claude-cli \"your question\"\n");
        exit(1);
    }

    // Initialize curl
    CURL *curl;
    CURLcode res;
    
    curl = curl_easy_init();
    if(!curl) {
        fprintf(stderr, "Error: Could not initialize curl\n");
        free(prompt);
        exit(1);
    }

    // Prepare JSON request body
    char *json_template = "{"
        "\"model\": \"%s\","
        "\"max_tokens\": %d,"
        "\"messages\": [{\"role\": \"user\", \"content\": \"%s\"}]"
        "}";
    
    // Escape quotes in prompt for JSON
    char *escaped_prompt = malloc(strlen(prompt) * 2 + 1);
    if (!escaped_prompt) {
        fprintf(stderr, "Error: Memory allocation failed\n");
        free(prompt);
        curl_easy_cleanup(curl);
        exit(1);
    }
    
    size_t j = 0;
    for (size_t i = 0; i < strlen(prompt); i++) {
        if (prompt[i] == '"') {
            escaped_prompt[j++] = '\\';
            escaped_prompt[j++] = '"';
        } else if (prompt[i] == '\\') {
            escaped_prompt[j++] = '\\';
            escaped_prompt[j++] = '\\';
        } else {
            escaped_prompt[j++] = prompt[i];
        }
    }
    escaped_prompt[j] = '\0';
    
    // Calculate size needed for JSON
    size_t json_size = strlen(json_template) + strlen(model) + 10 + strlen(escaped_prompt) + 1;
    char *json_body = malloc(json_size);
    if (!json_body) {
        fprintf(stderr, "Error: Memory allocation failed\n");
        free(prompt);
        free(escaped_prompt);
        curl_easy_cleanup(curl);
        exit(1);
    }
    
    snprintf(json_body, json_size, json_template, model, MAX_TOKENS, escaped_prompt);

    struct MemoryStruct chunk;
    chunk.memory = malloc(1);
    chunk.size = 0;
    
    if(!chunk.memory) {
        fprintf(stderr, "Error: Not enough memory\n");
        free(prompt);
        free(escaped_prompt);
        free(json_body);
        curl_easy_cleanup(curl);
        exit(1);
    }

    // Set up curl options
    struct curl_slist *headers = NULL;
    char auth_header[256];
    snprintf(auth_header, sizeof(auth_header), "x-api-key: %s", api_key);
    headers = curl_slist_append(headers, "Content-Type: application/json");
    headers = curl_slist_append(headers, auth_header);
    headers = curl_slist_append(headers, "anthropic-version: 2023-06-01");
    
    curl_easy_setopt(curl, CURLOPT_URL, "https://api.anthropic.com/v1/messages");
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS, json_body);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteMemoryCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, (void *)&chunk);
    curl_easy_setopt(curl, CURLOPT_USERAGENT, "claude-cli/1.0");

    // Perform the request
    res = curl_easy_perform(curl);
    
    if(res != CURLE_OK) {
        fprintf(stderr, "Error: curl_easy_perform() failed: %s\n", curl_easy_strerror(res));
        free(prompt);
        free(escaped_prompt);
        free(json_body);
        free(chunk.memory);
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        exit(1);
    }
    
    // Process response
    // In a real implementation, you would parse the JSON response
    // For this example, we'll just output what we got
    printf("%s\n", chunk.memory);
    
    // Cleanup
    free(prompt);
    free(escaped_prompt);
    free(json_body);
    free(chunk.memory);
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    
    return 0;
}
