// abstraction-provenance: {"artifact_sha256": "0399e37bdcbf97601a168dc7cb432322758abf9e76a285aaf42e5f7286c9b385", "source_sha256": "40b902ee3739509c4b2ef72ed57b4d983e5b509f6e446d20ab14d630d9773322", "target_language": "c"}
// json_batch_processor.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/json-utils/scripts/json_batch_processor.py
// auch in: OpenClaw@gateway2:skills/json-utils/scripts/json_batch_processor.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <dirent.h>
#include <errno.h>
#include <pthread.h>
#include <jansson.h>

#define MAX_PATH 4096
#define MAX_LINE 65536
#define DEFAULT_WORKERS 4

typedef struct {
    int index;
    char source[MAX_PATH];
    int success;
    json_t *data;
    char error[MAX_LINE];
} batch_result;

typedef struct {
    char **inputs;
    int count;
    int max_workers;
    void *(*processor)(void *);
    batch_result *results;
} batch_context;

// Forward declarations
char* read_file(const char *path);
batch_result* process_single_file(const char *path, int index, int repair);
batch_result* process_jsonl_line(const char *line, const char *source, int index, int repair);
void write_jsonl(batch_result *results, int count, const char *output_path, int only_successful);
int is_jsonl_file(const char *filename);

// JSON parsing helper
json_t* parse_json_string(const char *content, int repair) {
    json_error_t error;
    json_t *root = json_loads(content, 0, &error);
    
    if (!root && repair) {
        // Simple repair attempt - remove trailing commas
        char *copy = strdup(content);
        if (copy) {
            char *ptr = copy;
            while ((ptr = strstr(ptr, ",}"))) {
                memmove(ptr, ptr + 1, strlen(ptr));
            }
            ptr = copy;
            while ((ptr = strstr(ptr, ",]"))) {
                memmove(ptr, ptr + 1, strlen(ptr));
            }
            root = json_loads(copy, 0, &error);
            free(copy);
        }
    }
    
    return root;
}

// Read entire file into memory
char* read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) {
        return NULL;
    }
    
    fseek(f, 0, SEEK_END);
    long fsize = ftell(f);
    fseek(f, 0, SEEK_SET);
    
    char *content = malloc(fsize + 1);
    if (!content) {
        fclose(f);
        return NULL;
    }
    
    fread(content, 1, fsize, f);
    content[fsize] = '\0';
    fclose(f);
    
    return content;
}

// Process single JSON file
batch_result* process_single_file(const char *path, int index, int repair) {
    batch_result *result = calloc(1, sizeof(batch_result));
    if (!result) return NULL;
    
    result->index = index;
    strncpy(result->source, path, MAX_PATH - 1);
    
    char *content = read_file(path);
    if (!content) {
        result->success = 0;
        snprintf(result->error, MAX_LINE, "Could not read file: %s", strerror(errno));
        return result;
    }
    
    json_t *data = parse_json_string(content, repair);
    if (!data) {
        result->success = 0;
        snprintf(result->error, MAX_LINE, "Invalid JSON in file");
        free(content);
        return result;
    }
    
    result->success = 1;
    result->data = data;
    free(content);
    return result;
}

// Process single JSONL line
batch_result* process_jsonl_line(const char *line, const char *source, int index, int repair) {
    batch_result *result = calloc(1, sizeof(batch_result));
    if (!result) return NULL;
    
    result->index = index;
    strncpy(result->source, source, MAX_PATH - 1);
    
    json_t *data = parse_json_string(line, repair);
    if (!data) {
        result->success = 0;
        snprintf(result->error, MAX_LINE, "Invalid JSON in line");
        return result;
    }
    
    result->success = 1;
    result->data = data;
    return result;
}

// Process JSONL file
batch_result* process_jsonl_file(const char *file_path, int *count_out, int repair) {
    FILE *f = fopen(file_path, "r");
    if (!f) {
        batch_result *result = calloc(1, sizeof(batch_result));
        if (result) {
            result->index = 0;
            strncpy(result->source, file_path, MAX_PATH - 1);
            result->success = 0;
            snprintf(result->error, MAX_LINE, "Could not open file: %s", strerror(errno));
        }
        *count_out = 1;
        return result;
    }
    
    batch_result *results = NULL;
    int count = 0;
    int capacity = 16;
    results = malloc(capacity * sizeof(batch_result));
    
    char line[MAX_LINE];
    int line_num = 0;
    
    while (fgets(line, sizeof(line), f)) {
        line_num++;
        // Strip whitespace
        char *start = line;
        while (*start == ' ' || *start == '\t') start++;
        if (*start == '\0' || *start == '\n' || *start == '#') continue;
        
        char *end = start + strlen(start) - 1;
        while (end > start && (*end == '\n' || *end == '\r')) *end-- = '\0';
        
        if (*start == '\0') continue;
        
        if (count >= capacity) {
            capacity *= 2;
            batch_result *temp = realloc(results, capacity * sizeof(batch_result));
            if (!temp) {
                free(results);
                fclose(f);
                *count_out = 0;
                return NULL;
            }
            results = temp;
        }
        
        char source_info[MAX_PATH + 32];
        snprintf(source_info, sizeof(source_info), "%s:%d", file_path, line_num);
        
        batch_result *res = process_jsonl_line(start, source_info, line_num, repair);
        if (res) {
            results[count++] = *res;
            free(res);
        }
    }
    
    fclose(f);
    *count_out = count;
    return results;
}

// Write results as JSONL
void write_jsonl(batch_result *results, int count, const char *output_path, int only_successful) {
    FILE *f = fopen(output_path, "w");
    if (!f) {
        fprintf(stderr, "Could not open output file: %s\n", strerror(errno));
        return;
    }
    
    for (int i = 0; i < count; i++) {
        batch_result *r = &results[i];
        
        if (only_successful && !r->success) continue;
        
        json_t *obj = json_object();
        json_object_set_new(obj, "index", json_integer(r->index));
        json_object_set_new(obj, "source", json_string(r->source));
        json_object_set_new(obj, "success", json_boolean(r->success));
        
        if (r->success && r->data) {
            json_object_set(obj, "data", r->data);
        } else {
            json_object_set_new(obj, "data", json_null());
        }
        
        if (r->error[0]) {
            json_object_set_new(obj, "error", json_string(r->error));
        } else {
            json_object_set_new(obj, "error", json_null());
        }
        
        char *json_str = json_dumps(obj, JSON_ENSURE_ASCII);
        if (json_str) {
            fprintf(f, "%s\n", json_str);
            free(json_str);
        }
        json_decref(obj);
    }
    
    fclose(f);
}

// Check if file is JSONL
int is_jsonl_file(const char *filename) {
    const char *ext = strrchr(filename, '.');
    return ext && (strcmp(ext, ".jsonl") == 0 || strcmp(ext, ".ndjson") == 0);
}

// Print usage
void print_usage(const char *prog) {
    printf("Usage: %s [options] <files...>\n", prog);
    printf("Options:\n");
    printf("  --jsonl, -l     Treat inputs as JSON-Lines files\n");
    printf("  --repair, -r    Enable JSON repair (default)\n");
    printf("  --workers, -w N Parallel workers (default: 4)\n");
    printf("  --output, -o F  Output JSON-Lines file\n");
    printf("  --summary, -s   Show summary only\n");
}

int main(int argc, char *argv[]) {
    if (argc < 2) {
        print_usage(argv[0]);
        return 1;
    }
    
    int jsonl_mode = 0;
    int repair = 1;
    int workers = DEFAULT_WORKERS;
    int summary_only = 0;
    const char *output_file = NULL;
    
    int file_count = 0;
    char **files = NULL;
    int files_capacity = 16;
    files = malloc(files_capacity * sizeof(char*));
    
    // Parse arguments
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--jsonl") == 0 || strcmp(argv[i], "-l") == 0) {
            jsonl_mode = 1;
        } else if (strcmp(argv[i], "--repair") == 0 || strcmp(argv[i], "-r") == 0) {
            repair = 1;
        } else if (strcmp(argv[i], "--workers") == 0 || strcmp(argv[i], "-w") == 0) {
            if (i + 1 < argc) {
                workers = atoi(argv[++i]);
            }
        } else if (strcmp(argv[i], "--output") == 0 || strcmp(argv[i], "-o") == 0) {
            if (i + 1 < argc) {
                output_file = argv[++i];
            }
        } else if (strcmp(argv[i], "--summary") == 0 || strcmp(argv[i], "-s") == 0) {
            summary_only = 1;
        } else if (argv[i][0] == '-') {
            fprintf(stderr, "Unknown option: %s\n", argv[i]);
            print_usage(argv[0]);
            return 1;
        } else {
            if (file_count >= files_capacity) {
                files_capacity *= 2;
                char **temp = realloc(files, files_capacity * sizeof(char*));
                if (!temp) {
                    fprintf(stderr, "Memory allocation failed\n");
                    return 1;
                }
                files = temp;
            }
            files[file_count++] = argv[i];
        }
    }
    
    if (file_count == 0) {
        fprintf(stderr, "No input files specified\n");
        print_usage(argv[0]);
        return 1;
    }
    
    batch_result *all_results = NULL;
    int total_results = 0;
    int capacity = 16;
    all_results = malloc(capacity * sizeof(batch_result));
    
    if (jsonl_mode) {
        // Process each file as JSONL
        for (int i = 0; i < file_count; i++) {
            int count;
            batch_result *results = process_jsonl_file(files[i], &count, repair);
            if (results) {
                if (total_results + count > capacity) {
                    capacity = (total_results + count) * 2;
                    batch_result *temp = realloc(all_results, capacity * sizeof(batch_result));
                    if (!temp) {
                        fprintf(stderr, "Memory allocation failed\n");
                        free(results);
                        continue;
                    }
                    all_results = temp;
                }
                
                for (int j = 0; j < count; j++) {
                    all_results[total_results++] = results[j];
                }
                free(results);
            }
        }
    } else {
        // Process as regular JSON files
        for (int i = 0; i < file_count; i++) {
            if (total_results >= capacity) {
                capacity *= 2;
                batch_result *temp = realloc(all_results, capacity * sizeof(batch_result));
                if (!temp) {
                    fprintf(stderr, "Memory allocation failed\n");
                    break;
                }
                all_results = temp;
            }
            
            batch_result *result = process_single_file(files[i], i, repair);
            if (result) {
                all_results[total_results++] = *result;
                free(result);
            }
        }
    }
    
    // Output results
    int successful = 0;
    int failed = 0;
    
    for (int i = 0; i < total_results; i++) {
        if (all_results[i].success) {
            successful++;
        } else {
            failed++;
        }
    }
    
    if (summary_only) {
        printf("Processed: %d\n", total_results);
        printf("Successful: %d\n", successful);
        printf("Failed: %d\n", failed);
    } else {
        for (int i = 0; i < total_results; i++) {
            batch_result *r = &all_results[i];
            if (r->success) {
                char *json_str = json_dumps(r->data, JSON_ENSURE_ASCII);
                if (json_str) {
                    printf("%s\n", json_str);
                    free(json_str);
                }
            } else {
                fprintf(stderr, "ERROR [%s]: %s\n", r->source, r->error);
            }
        }
    }
    
    // Write output file if requested
    if (output_file && total_results > 0) {
        write_jsonl(all_results, total_results, output_file, 0);
        fprintf(stderr, "\nResults written to: %s\n", output_file);
    }
    
    // Cleanup
    for (int i = 0; i < total_results; i++) {
        if (all_results[i].data) {
            json_decref(all_results[i].data);
        }
    }
    free(all_results);
    free(files);
    
    return (failed == 0) ? 0 : 1;
}
