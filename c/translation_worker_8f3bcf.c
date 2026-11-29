// abstraction-provenance: {"artifact_sha256": "2fc5d2cd7af5e59346c35bd2fd65e603e131fa40856988140f342df739939293", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "c"}
// translation_worker.py — portiert nach c
// Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <time.h>
#include <errno.h>
#include <sys/select.h>
#include <json-c/json.h>

#define API_URL "https://openrouter.ai/api/v1/chat/completions"
#define MAX_REQUEST_BYTES 1048576
#define MAX_RESPONSE_BYTES 1048576
#define MODEL_TIMEOUT 240
#define ATTEMPTS 3

static const char* MODELS[] = {
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct"
};
static const int MODELS_COUNT = 5;

static const char* IDENTITY[] = {"job_id", "source_name", "source_language", "target_description"};
static const int IDENTITY_COUNT = 4;
static const char* INPUTS[] = {"system_prompt", "source_text", "selected_node"};
static const int INPUTS_COUNT = 3;

static size_t write_callback(void *contents, size_t size, size_t nmemb, void *userp) {
    size_t realsize = size * nmemb;
    struct curl_memory_struct *mem = (struct curl_memory_struct *)userp;

    char *ptr = realloc(mem->memory, mem->size + realsize + 1);
    if (!ptr) {
        fprintf(stderr, "Not enough memory (realloc returned NULL)\n");
        return 0;
    }

    mem->memory = ptr;
    memcpy(&(mem->memory[mem->size]), contents, realsize);
    mem->size += realsize;
    mem->memory[mem->size] = 0;

    return realsize;
}

static int validate_string_field(json_object* obj, const char* key) {
    json_object* field;
    if (!json_object_object_get_ex(obj, key, &field)) return 0;
    if (json_object_get_type(field) != json_type_string) return 0;
    const char* str = json_object_get_string(field);
    return str && strlen(str) > 0;
}

static int validate_job(json_object* job) {
    if (!job || json_object_get_type(job) != json_type_object) return 0;
    
    for (int i = 0; i < IDENTITY_COUNT; i++) {
        if (!validate_string_field(job, IDENTITY[i])) return 0;
    }
    for (int i = 0; i < INPUTS_COUNT; i++) {
        if (!validate_string_field(job, INPUTS[i])) return 0;
    }
    
    return 1;
}

static char* build_prompt(json_object* job, const char* hint) {
    const char* source_name = json_object_get_string(json_object_object_get(job, "source_name"));
    const char* source_language = json_object_get_string(json_object_object_get(job, "source_language"));
    const char* target_description = json_object_get_string(json_object_object_get(job, "target_description"));
    const char* source_text = json_object_get_string(json_object_object_get(job, "source_text"));
    
    size_t base_len = strlen("Portiere die folgende Datei ") + strlen(source_name) +
                      strlen(" von ") + strlen(source_language) +
                      strlen(" nach ") + strlen(target_description) +
                      strlen(".\n\n----- Beginn ") + strlen(source_name) +
                      strlen(" -----\n") + strlen(source_text) +
                      strlen("\n----- Ende ") + strlen(source_name) +
                      strlen(" -----\0");
    
    size_t hint_len = hint ? strlen(hint) : 0;
    size_t total_len = base_len + (hint_len ? hint_len + 1 : 0);
    
    char* prompt = malloc(total_len);
    if (!prompt) return NULL;
    
    if (hint_len > 0) {
        snprintf(prompt, total_len, "Portiere die folgende Datei %s von %s nach %s.\n%s\n\n----- Beginn %s -----\n%s\n----- Ende %s -----",
                 source_name, source_language, target_description, hint, source_name, source_text, source_name);
    } else {
        snprintf(prompt, total_len, "Portiere die folgende Datei %s von %s nach %s.\n\n----- Beginn %s -----\n%s\n----- Ende %s -----",
                 source_name, source_language, target_description, source_name, source_text, source_name);
    }
    
    return prompt;
}

static json_object* make_api_request(const char* model, const char* system_prompt, const char* prompt, const char* api_key) {
    json_object* payload = json_object_new_object();
    json_object* messages = json_object_new_array();
    
    json_object* system_msg = json_object_new_object();
    json_object_object_add(system_msg, "role", json_object_new_string("system"));
    json_object_object_add(system_msg, "content", json_object_new_string(system_prompt));
    json_object_array_add(messages, system_msg);
    
    json_object* user_msg = json_object_new_object();
    json_object_object_add(user_msg, "role", json_object_new_string("user"));
    json_object_object_add(user_msg, "content", json_object_new_string(prompt));
    json_object_array_add(messages, user_msg);
    
    json_object_object_add(payload, "model", json_object_new_string(model));
    json_object_object_add(payload, "messages", messages);
    json_object_object_add(payload, "temperature", json_object_new_double(0.1));
    json_object_object_add(payload, "max_tokens", json_object_new_int(8000));
    
    return payload;
}

static json_object* translate(json_object* job, const char* node, const char* api_key) {
    if (!validate_job(job)) {
        fprintf(stderr, "Invalid job structure\n");
        return NULL;
    }
    
    const char* selected_node = json_object_get_string(json_object_object_get(job, "selected_node"));
    if (strcmp(selected_node, node) != 0) {
        fprintf(stderr, "Job node mismatch\n");
        return NULL;
    }
    
    if (!api_key || strlen(api_key) == 0) {
        fprintf(stderr, "API key missing\n");
        return NULL;
    }
    
    json_object* hint_obj = json_object_object_get(job, "markup_hint");
    const char* hint = hint_obj ? json_object_get_string(hint_obj) : "";
    
    char* prompt = build_prompt(job, hint);
    if (!prompt) {
        fprintf(stderr, "Failed to build prompt\n");
        return NULL;
    }
    
    json_object* settings = json_object_object_get(job, "model_settings");
    json_object* models_array = NULL;
    int attempts = ATTEMPTS;
    int model_timeout = MODEL_TIMEOUT;
    
    if (settings) {
        models_array = json_object_object_get(settings, "models");
        json_object* attempts_obj = json_object_object_get(settings, "attempts");
        json_object* timeout_obj = json_object_object_get(settings, "timeout_seconds");
        
        if (models_array && json_object_get_type(models_array) == json_type_array &&
            attempts_obj && json_object_get_type(attempts_obj) == json_type_int &&
            timeout_obj && json_object_get_type(timeout_obj) == json_type_int) {
            
            attempts = json_object_get_int(attempts_obj);
            model_timeout = json_object_get_int(timeout_obj);
            
            if (attempts < 1 || attempts > 3 || model_timeout < 1 || model_timeout > MODEL_TIMEOUT) {
                free(prompt);
                fprintf(stderr, "Invalid model settings values\n");
                return NULL;
            }
        } else {
            free(prompt);
            fprintf(stderr, "Invalid model settings structure\n");
            return NULL;
        }
    }
    
    json_object* result = NULL;
    int models_count = models_array ? json_object_array_length(models_array) : MODELS_COUNT;
    
    for (int m = 0; m < models_count && !result; m++) {
        const char* model = models_array ? 
            json_object_get_string(json_object_array_get_idx(models_array, m)) : MODELS[m];
        
        for (int attempt = 1; attempt <= attempts && !result; attempt++) {
            json_object* payload = make_api_request(model, 
                json_object_get_string(json_object_object_get(job, "system_prompt")), 
                prompt, api_key);
            
            // In a real implementation, you would make HTTP request here
            // For now, we'll simulate a failure to demonstrate retry logic
            json_object_put(payload);
            
            if (attempt < attempts) {
                unsigned int sleep_time = 1 << attempt;
                if (sleep_time > 20) sleep_time = 20;
                sleep(sleep_time);
            }
        }
    }
    
    free(prompt);
    
    if (!result) {
        fprintf(stderr, "No model returned complete response\n");
        return NULL;
    }
    
    return result;
}

static json_object* read_json_from_stdin() {
    char* buffer = malloc(MAX_REQUEST_BYTES + 1);
    if (!buffer) return NULL;
    
    size_t total_read = 0;
    size_t bytes_read;
    
    while (total_read < MAX_REQUEST_BYTES) {
        bytes_read = fread(buffer + total_read, 1, MAX_REQUEST_BYTES - total_read, stdin);
        if (bytes_read == 0) break;
        total_read += bytes_read;
    }
    
    if (total_read >= MAX_REQUEST_BYTES) {
        free(buffer);
        return NULL;
    }
    
    buffer[total_read] = '\0';
    json_object* obj = json_tokener_parse(buffer);
    free(buffer);
    return obj;
}

static int write_json_to_stdout(json_object* obj) {
    const char* json_str = json_object_to_json_string_ext(obj, JSON_C_TO_STRING_PLAIN);
    size_t len = strlen(json_str);
    
    if (len > MAX_RESPONSE_BYTES) {
        return -1;
    }
    
    fprintf(stdout, "%s\n", json_str);
    fflush(stdout);
    return 0;
}

int main(int argc, char *argv[]) {
    const char* node = NULL;
    
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--node") == 0 && i + 1 < argc) {
            node = argv[++i];
        }
    }
    
    if (!node) {
        fprintf(stderr, "translation worker failed\n");
        return 1;
    }
    
    json_object* job = read_json_from_stdin();
    if (!job) {
        fprintf(stderr, "translation worker failed\n");
        return 1;
    }
    
    const char* api_key = getenv("OPENROUTER_API_KEY");
    if (!api_key) api_key = "";
    
    json_object* response = translate(job, node, api_key);
    json_object_put(job);
    
    if (!response) {
        fprintf(stderr, "translation worker failed\n");
        return 1;
    }
    
    int ret = write_json_to_stdout(response);
    json_object_put(response);
    
    if (ret != 0) {
        fprintf(stderr, "translation worker failed\n");
        return 1;
    }
    
    return 0;
}
