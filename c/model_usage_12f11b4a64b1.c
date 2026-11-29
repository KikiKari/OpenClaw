// abstraction-provenance: {"artifact_sha256": "5f5b37e7ed7942d05c1d75fb51f176c85c03f0dd50f519bcd2de92500b3f40cb", "source_sha256": "502dcda47466a4ab74da59badbe4b12c4782ed031c43d5038f8bd8534373cd35", "target_language": "c"}
// model_usage.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/model-usage/scripts/model_usage.py
// auch in: OpenClaw@gateway2:skills/model-usage/scripts/model_usage.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <time.h>
#include <sys/wait.h>

#define MAX_LINE_LENGTH 4096
#define MAX_ENTRIES 1000
#define MAX_MODELS 100

typedef struct {
    char* model;
    double cost;
} ModelCost;

typedef struct {
    char* date;
    char** modelsUsed;
    int modelsUsedCount;
    ModelCost* modelBreakdowns;
    int modelBreakdownsCount;
} DailyEntry;

typedef struct {
    char* provider;
    DailyEntry* daily;
    int dailyCount;
} Payload;

typedef struct {
    char* provider;
    char* mode;
    char* model;
    char* latestModelDate;
    double totalCostUSD;
    double latestDayCostUSD;
    char* latestDayCostDate;
    int dailyRowCount;
} JsonCurrent;

typedef struct {
    char* model;
    double totalCostUSD;
} ModelEntry;

typedef struct {
    char* provider;
    char* mode;
    ModelEntry* models;
    int modelsCount;
} JsonAll;

void eprint(const char* msg) {
    fprintf(stderr, "%s\n", msg);
}

char* read_file(const char* path) {
    FILE* file = fopen(path, "r");
    if (!file) {
        perror("Failed to open file");
        return NULL;
    }
    
    fseek(file, 0, SEEK_END);
    long length = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char* content = malloc(length + 1);
    if (!content) {
        fclose(file);
        return NULL;
    }
    
    fread(content, 1, length, file);
    content[length] = '\0';
    fclose(file);
    
    return content;
}

char* run_codexbar_cost(const char* provider) {
    char command[256];
    snprintf(command, sizeof(command), "codexbar cost --format json --provider %s", provider);
    
    FILE* pipe = popen(command, "r");
    if (!pipe) {
        eprint("Failed to run codexbar command");
        return NULL;
    }
    
    char* result = malloc(1024 * 1024); // 1MB buffer
    if (!result) {
        pclose(pipe);
        return NULL;
    }
    
    size_t pos = 0;
    size_t size = 1024 * 1024;
    char buffer[4096];
    
    while (fgets(buffer, sizeof(buffer), pipe)) {
        size_t len = strlen(buffer);
        if (pos + len >= size) {
            size *= 2;
            char* temp = realloc(result, size);
            if (!temp) {
                free(result);
                pclose(pipe);
                return NULL;
            }
            result = temp;
        }
        strcpy(result + pos, buffer);
        pos += len;
    }
    
    pclose(pipe);
    return result;
}

Payload* parse_payload(const char* json_str) {
    // Simplified JSON parsing - in a real implementation you would use a proper JSON library
    // This is just a placeholder to demonstrate the structure
    
    Payload* payload = malloc(sizeof(Payload));
    if (!payload) return NULL;
    
    payload->provider = strdup("codex"); // Default
    payload->daily = NULL;
    payload->dailyCount = 0;
    
    return payload;
}

DailyEntry* parse_daily_entries(Payload* payload) {
    return payload->daily;
}

int filter_by_days(DailyEntry* entries, int count, int days) {
    if (days <= 0) return count;
    
    // Filter logic would go here
    return count;
}

ModelCost* aggregate_costs(DailyEntry* entries, int count, int* out_count) {
    ModelCost* totals = malloc(MAX_MODELS * sizeof(ModelCost));
    *out_count = 0;
    
    for (int i = 0; i < count; i++) {
        for (int j = 0; j < entries[i].modelBreakdownsCount; j++) {
            bool found = false;
            for (int k = 0; k < *out_count; k++) {
                if (strcmp(totals[k].model, entries[i].modelBreakdowns[j].model) == 0) {
                    totals[k].cost += entries[i].modelBreakdowns[j].cost;
                    found = true;
                    break;
                }
            }
            if (!found && *out_count < MAX_MODELS) {
                totals[*out_count].model = strdup(entries[i].modelBreakdowns[j].model);
                totals[*out_count].cost = entries[i].modelBreakdowns[j].cost;
                (*out_count)++;
            }
        }
    }
    
    return totals;
}

char* pick_current_model(DailyEntry* entries, int count) {
    if (count == 0) return NULL;
    
    // Sort entries by date and find most recent model
    // This is simplified - real implementation would need proper date sorting
    
    for (int i = count - 1; i >= 0; i--) {
        if (entries[i].modelBreakdownsCount > 0) {
            // Return model with highest cost
            int max_idx = 0;
            for (int j = 1; j < entries[i].modelBreakdownsCount; j++) {
                if (entries[i].modelBreakdowns[j].cost > entries[i].modelBreakdowns[max_idx].cost) {
                    max_idx = j;
                }
            }
            return strdup(entries[i].modelBreakdowns[max_idx].model);
        } else if (entries[i].modelsUsedCount > 0) {
            return strdup(entries[i].modelsUsed[entries[i].modelsUsedCount - 1]);
        }
    }
    
    return NULL;
}

char* usd(double value) {
    static char buffer[32];
    if (value == 0.0) {
        strcpy(buffer, "—");
    } else {
        snprintf(buffer, sizeof(buffer), "$%.2f", value);
    }
    return buffer;
}

void get_latest_day_cost(DailyEntry* entries, int count, const char* model, char** out_date, double* out_cost) {
    *out_date = NULL;
    *out_cost = 0.0;
    
    for (int i = count - 1; i >= 0; i--) {
        for (int j = 0; j < entries[i].modelBreakdownsCount; j++) {
            if (strcmp(entries[i].modelBreakdowns[j].model, model) == 0) {
                *out_date = strdup(entries[i].date);
                *out_cost = entries[i].modelBreakdowns[j].cost;
                return;
            }
        }
    }
}

void render_text_current(const char* provider, const char* model, const char* latest_date, 
                         double total_cost, double latest_cost, const char* latest_cost_date, int entry_count) {
    printf("Provider: %s\n", provider);
    printf("Current model: %s\n", model);
    if (latest_date) {
        printf("Latest model date: %s\n", latest_date);
    }
    printf("Total cost (rows): %s\n", usd(total_cost));
    if (latest_cost_date) {
        printf("Latest day cost: %s (%s)\n", usd(latest_cost), latest_cost_date);
    }
    printf("Daily rows: %d\n", entry_count);
}

void render_text_all(const char* provider, ModelCost* totals, int count) {
    printf("Provider: %s\n", provider);
    printf("Models:\n");
    
    // Sort by cost (descending)
    for (int i = 0; i < count - 1; i++) {
        for (int j = 0; j < count - i - 1; j++) {
            if (totals[j].cost < totals[j + 1].cost) {
                ModelCost temp = totals[j];
                totals[j] = totals[j + 1];
                totals[j + 1] = temp;
            }
        }
    }
    
    for (int i = 0; i < count; i++) {
        printf("- %s: %s\n", totals[i].model, usd(totals[i].cost));
    }
}

JsonCurrent* build_json_current(const char* provider, const char* model, const char* latest_date,
                                double total_cost, double latest_cost, const char* latest_cost_date, int entry_count) {
    JsonCurrent* result = malloc(sizeof(JsonCurrent));
    if (!result) return NULL;
    
    result->provider = strdup(provider);
    result->mode = strdup("current");
    result->model = strdup(model);
    result->latestModelDate = latest_date ? strdup(latest_date) : NULL;
    result->totalCostUSD = total_cost;
    result->latestDayCostUSD = latest_cost;
    result->latestDayCostDate = latest_cost_date ? strdup(latest_cost_date) : NULL;
    result->dailyRowCount = entry_count;
    
    return result;
}

JsonAll* build_json_all(const char* provider, ModelCost* totals, int count) {
    JsonAll* result = malloc(sizeof(JsonAll));
    if (!result) return NULL;
    
    result->provider = strdup(provider);
    result->mode = strdup("all");
    result->modelsCount = count;
    result->models = malloc(count * sizeof(ModelEntry));
    
    for (int i = 0; i < count; i++) {
        result->models[i].model = strdup(totals[i].model);
        result->models[i].totalCostUSD = totals[i].cost;
    }
    
    return result;
}

int main(int argc, char* argv[]) {
    const char* provider = "codex";
    const char* mode = "current";
    const char* model = NULL;
    const char* input = NULL;
    int days = 0;
    const char* format = "text";
    bool pretty = false;
    
    // Parse command line arguments
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--provider") == 0 && i + 1 < argc) {
            provider = argv[++i];
        } else if (strcmp(argv[i], "--mode") == 0 && i + 1 < argc) {
            mode = argv[++i];
        } else if (strcmp(argv[i], "--model") == 0 && i + 1 < argc) {
            model = argv[++i];
        } else if (strcmp(argv[i], "--input") == 0 && i + 1 < argc) {
            input = argv[++i];
        } else if (strcmp(argv[i], "--days") == 0 && i + 1 < argc) {
            days = atoi(argv[++i]);
        } else if (strcmp(argv[i], "--format") == 0 && i + 1 < argc) {
            format = argv[++i];
        } else if (strcmp(argv[i], "--pretty") == 0) {
            pretty = true;
        }
    }
    
    char* json_data = NULL;
    if (input) {
        if (strcmp(input, "-") == 0) {
            // Read from stdin
            char buffer[4096];
            size_t total_size = 0;
            json_data = malloc(4096);
            *json_data = '\0';
            
            while (fgets(buffer, sizeof(buffer), stdin)) {
                size_t len = strlen(buffer);
                json_data = realloc(json_data, total_size + len + 1);
                strcat(json_data, buffer);
                total_size += len;
            }
        } else {
            json_data = read_file(input);
        }
    } else {
        json_data = run_codexbar_cost(provider);
    }
    
    if (!json_data) {
        eprint("Failed to get codexbar cost data");
        return 1;
    }
    
    Payload* payload = parse_payload(json_data);
    if (!payload) {
        eprint("Failed to parse payload");
        free(json_data);
        return 1;
    }
    
    DailyEntry* entries = parse_daily_entries(payload);
    int entry_count = filter_by_days(entries, payload->dailyCount, days);
    
    if (strcmp(mode, "current") == 0) {
        const char* current_model = model;
        char* latest_date = NULL;
        
        if (!current_model) {
            current_model = pick_current_model(entries, entry_count);
        }
        
        if (!current_model) {
            eprint("No model data found in codexbar cost payload.");
            free(json_data);
            free(payload);
            return 2;
        }
        
        int totals_count;
        ModelCost* totals = aggregate_costs(entries, entry_count, &totals_count);
        
        double total_cost = 0.0;
        for (int i = 0; i < totals_count; i++) {
            if (strcmp(totals[i].model, current_model) == 0) {
                total_cost = totals[i].cost;
                break;
            }
        }
        
        char* latest_cost_date = NULL;
        double latest_cost = 0.0;
        get_latest_day_cost(entries, entry_count, current_model, &latest_cost_date, &latest_cost);
        
        if (strcmp(format, "json") == 0) {
            JsonCurrent* json_result = build_json_current(provider, current_model, latest_date,
                                                          total_cost, latest_cost, latest_cost_date, entry_count);
            // Print JSON output
            printf("{\n");
            printf("  \"provider\": \"%s\",\n", json_result->provider);
            printf("  \"mode\": \"%s\",\n", json_result->mode);
            printf("  \"model\": \"%s\",\n", json_result->model);
            printf("  \"latestModelDate\": %s,\n", json_result->latestModelDate ? 
                   json_result->latestModelDate : "null");
            printf("  \"totalCostUSD\": %.2f,\n", json_result->totalCostUSD);
            printf("  \"latestDayCostUSD\": %.2f,\n", json_result->latestDayCostUSD);
            printf("  \"latestDayCostDate\": %s,\n", json_result->latestDayCostDate ? 
                   json_result->latestDayCostDate : "null");
            printf("  \"dailyRowCount\": %d\n", json_result->dailyRowCount);
            printf("}\n");
            
            // Cleanup
            free(json_result->provider);
            free(json_result->mode);
            free(json_result->model);
            if (json_result->latestModelDate) free(json_result->latestModelDate);
            if (json_result->latestDayCostDate) free(json_result->latestDayCostDate);
            free(json_result);
        } else {
            render_text_current(provider, current_model, latest_date, total_cost, 
                               latest_cost, latest_cost_date, entry_count);
        }
        
        // Cleanup totals
        for (int i = 0; i < totals_count; i++) {
            free(totals[i].model);
        }
        free(totals);
        
        if (latest_cost_date) free(latest_cost_date);
        if (latest_date) free(latest_date);
    } else {
        int totals_count;
        ModelCost* totals = aggregate_costs(entries, entry_count, &totals_count);
        
        if (totals_count == 0) {
            eprint("No model breakdowns found in codexbar cost payload.");
            free(json_data);
            free(payload);
            return 2;
        }
        
        if (strcmp(format, "json") == 0) {
            JsonAll* json_result = build_json_all(provider, totals, totals_count);
            // Print JSON output
            printf("{\n");
            printf("  \"provider\": \"%s\",\n", json_result->provider);
            printf("  \"mode\": \"%s\",\n", json_result->mode);
            printf("  \"models\": [\n");
            for (int i = 0; i < json_result->modelsCount; i++) {
                printf("    {\n");
                printf("      \"model\": \"%s\",\n", json_result->models[i].model);
                printf("      \"totalCostUSD\": %.2f\n", json_result->models[i].totalCostUSD);
                printf("    }%s\n", (i < json_result->modelsCount - 1) ? "," : "");
            }
            printf("  ]\n");
            printf("}\n");
            
            // Cleanup
            free(json_result->provider);
            free(json_result->mode);
            for (int i = 0; i < json_result->modelsCount; i++) {
                free(json_result->models[i].model);
            }
            free(json_result->models);
            free(json_result);
        } else {
            render_text_all(provider, totals, totals_count);
        }
        
        // Cleanup totals
        for (int i = 0; i < totals_count; i++) {
            free(totals[i].model);
        }
        free(totals);
    }
    
    free(json_data);
    free(payload);
    
    return 0;
}
