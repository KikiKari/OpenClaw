// abstraction-provenance: {"artifact_sha256": "ab1db98aad13b1fe0fa2c235c214e98b212ed5e38baad77584e236fe8df7ec79", "source_sha256": "f68a161573356fe83ce98ebe454cffaef6896f81d310cd932a9847500e671f9b", "target_language": "c"}
// json_processor.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <ctype.h>
#include <errno.h>

// JSON parsing library - using cJSON
#include "cjson/cJSON.h"

// Error codes
#define JSON_PROCESSING_ERROR 1
#define JSON_VALIDATION_ERROR 2
#define JSON_REPAIR_ERROR 3

// Forward declarations
typedef struct {
    char* message;
    int code;
} JSONError;

// Function prototypes
char* read_file(const char* filepath);
char* repair_json_string(const char* raw_json);
cJSON* parse_json(const char* raw_input, bool repair);
void free_error(JSONError* error);
JSONError* create_error(const char* message, int code);
bool contains_substring(const char* str, const char* substr);
char* extract_json_from_markdown(const char* raw_input);
char* trim_whitespace(const char* str);
cJSON* safe_json_loads(const char* raw_input, cJSON* default_value, bool repair);
cJSON* extract_json_from_text(const char* text);

// Implementation

JSONError* create_error(const char* message, int code) {
    JSONError* error = malloc(sizeof(JSONError));
    if (!error) return NULL;
    
    error->message = malloc(strlen(message) + 1);
    if (!error->message) {
        free(error);
        return NULL;
    }
    
    strcpy(error->message, message);
    error->code = code;
    return error;
}

void free_error(JSONError* error) {
    if (error) {
        if (error->message) {
            free(error->message);
        }
        free(error);
    }
}

char* read_file(const char* filepath) {
    FILE* file = fopen(filepath, "rb");
    if (!file) {
        return NULL;
    }
    
    // Get file size
    fseek(file, 0, SEEK_END);
    long length = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    // Allocate memory
    char* buffer = malloc(length + 1);
    if (!buffer) {
        fclose(file);
        return NULL;
    }
    
    // Read file
    fread(buffer, 1, length, file);
    buffer[length] = '\0';
    
    fclose(file);
    return buffer;
}

bool contains_substring(const char* str, const char* substr) {
    return strstr(str, substr) != NULL;
}

char* trim_whitespace(const char* str) {
    if (!str) return NULL;
    
    const char* start = str;
    const char* end = str + strlen(str) - 1;
    
    // Trim leading whitespace
    while (*start && isspace((unsigned char)*start)) {
        start++;
    }
    
    // Trim trailing whitespace
    while (end > start && isspace((unsigned char)*end)) {
        end--;
    }
    
    size_t len = end - start + 1;
    char* result = malloc(len + 1);
    if (!result) return NULL;
    
    strncpy(result, start, len);
    result[len] = '\0';
    
    return result;
}

char* extract_json_from_markdown(const char* raw_input) {
    // Simple implementation - look for content between ```json ... ``` or ``` ... ```
    const char* json_start = strstr(raw_input, "```json");
    if (!json_start) {
        json_start = strstr(raw_input, "```");
        if (!json_start) return NULL;
        json_start += 3;
    } else {
        json_start += 7; // Skip "```json"
    }
    
    const char* json_end = strstr(json_start, "```");
    if (!json_end) return NULL;
    
    size_t len = json_end - json_start;
    char* result = malloc(len + 1);
    if (!result) return NULL;
    
    strncpy(result, json_start, len);
    result[len] = '\0';
    
    return result;
}

char* repair_json_string(const char* raw_json) {
    // Basic repair implementation
    // This is a simplified version - in practice you might want more sophisticated repair logic
    
    char* cleaned = trim_whitespace(raw_json);
    if (!cleaned) return NULL;
    
    // Remove single line comments (// ...)
    char* comment_start;
    while ((comment_start = strstr(cleaned, "//")) != NULL) {
        char* line_end = strchr(comment_start, '\n');
        if (line_end) {
            memmove(comment_start, line_end, strlen(line_end) + 1);
        } else {
            *comment_start = '\0';
            break;
        }
    }
    
    // Remove trailing commas before } or ]
    char* comma_pos;
    while ((comma_pos = strrchr(cleaned, ',')) != NULL) {
        char* after_comma = comma_pos + 1;
        // Skip whitespace
        while (*after_comma && isspace((unsigned char)*after_comma)) {
            after_comma++;
        }
        
        if (*after_comma == '}' || *after_comma == ']') {
            memmove(comma_pos, after_comma, strlen(after_comma) + 1);
        } else {
            break;
        }
    }
    
    return cleaned;
}

cJSON* parse_json(const char* raw_input, bool repair) {
    if (!raw_input) return NULL;
    
    char* trimmed = trim_whitespace(raw_input);
    if (!trimmed) return NULL;
    
    // Try direct parsing first
    cJSON* result = cJSON_Parse(trimmed);
    if (result) {
        free(trimmed);
        return result;
    }
    
    // Extract JSON from markdown code blocks
    char* extracted = extract_json_from_markdown(trimmed);
    if (extracted) {
        result = cJSON_Parse(extracted);
        free(extracted);
        if (result) {
            free(trimmed);
            return result;
        }
    }
    
    // Try repair
    if (repair) {
        char* repaired = repair_json_string(trimmed);
        if (repaired) {
            result = cJSON_Parse(repaired);
            free(repaired);
            if (result) {
                free(trimmed);
                return result;
            }
        }
    }
    
    free(trimmed);
    return NULL;
}

cJSON* safe_json_loads(const char* raw_input, cJSON* default_value, bool repair) {
    cJSON* result = parse_json(raw_input, repair);
    if (!result) {
        return default_value;
    }
    return result;
}

cJSON* extract_json_from_text(const char* text) {
    // This is a simplified implementation
    // In practice, you'd want a more robust JSON extraction mechanism
    cJSON* array = cJSON_CreateArray();
    if (!array) return NULL;
    
    // For now, just try to parse the whole text as JSON
    cJSON* obj = parse_json(text, true);
    if (obj) {
        cJSON_AddItemToArray(array, obj);
    }
    
    return array;
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <input> [--file] [--no-repair] [--pretty]\n", argv[0]);
        return 1;
    }
    
    bool is_file = false;
    bool repair = true;
    bool pretty = false;
    
    char* input_arg = argv[1];
    
    // Parse command line arguments
    for (int i = 2; i < argc; i++) {
        if (strcmp(argv[i], "--file") == 0 || strcmp(argv[i], "-f") == 0) {
            is_file = true;
        } else if (strcmp(argv[i], "--no-repair") == 0) {
            repair = false;
        } else if (strcmp(argv[i], "--repair") == 0 || strcmp(argv[i], "-r") == 0) {
            repair = true;
        } else if (strcmp(argv[i], "--pretty") == 0 || strcmp(argv[i], "-p") == 0) {
            pretty = true;
        }
    }
    
    char* content = NULL;
    
    if (is_file) {
        content = read_file(input_arg);
        if (!content) {
            fprintf(stderr, "Error: Could not read file %s\n", input_arg);
            return 1;
        }
    } else {
        content = strdup(input_arg);
        if (!content) {
            fprintf(stderr, "Error: Memory allocation failed\n");
            return 1;
        }
    }
    
    cJSON* result = parse_json(content, repair);
    free(content);
    
    if (!result) {
        fprintf(stderr, "Error: Could not parse JSON\n");
        return 1;
    }
    
    char* output = NULL;
    if (pretty) {
        output = cJSON_Print(result);
    } else {
        output = cJSON_PrintUnformatted(result);
    }
    
    if (output) {
        printf("%s\n", output);
        free(output);
    } else {
        fprintf(stderr, "Error: Could not format JSON output\n");
        cJSON_Delete(result);
        return 1;
    }
    
    cJSON_Delete(result);
    return 0;
}
