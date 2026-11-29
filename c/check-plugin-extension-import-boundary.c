// abstraction-provenance: {"artifact_sha256": "6326d95fdf7a88a7fff555079bdeea53e8aaab05ba89c405d10f57e9fbcf5bc3", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "c"}
// check-plugin-extension-import-boundary.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <libgen.h>
#include <fnmatch.h>

#define MAX_PATH 4096
#define MAX_LINE_LENGTH 1024

const char* bundled_plugin_path_prefix = "src/plugins/";

const char* bundled_web_search_providers[] = {
    "brave", "firecrawl", "gemini", "grok", "kimi", "perplexity", NULL
};

const char* bundled_web_search_plugin_ids[] = {
    "brave", "firecrawl", "google", "moonshot", "perplexity", "xai", NULL
};

typedef struct {
    char file[MAX_PATH];
    int line;
    char kind[50];
    char specifier[MAX_PATH];
    char resolved_path[MAX_PATH];
    char reason[MAX_LINE_LENGTH];
} InventoryEntry;

int is_bundled_web_search_provider(const char* id) {
    for (int i = 0; bundled_web_search_providers[i]; i++) {
        if (strcmp(bundled_web_search_providers[i], id) == 0) {
            return 1;
        }
    }
    return 0;
}

int is_bundled_web_search_plugin_id(const char* id) {
    for (int i = 0; bundled_web_search_plugin_ids[i]; i++) {
        if (strcmp(bundled_web_search_plugin_ids[i], id) == 0) {
            return 1;
        }
    }
    return 0;
}

void get_repo_root(char* repo_root) {
    char current_dir[MAX_PATH];
    getcwd(current_dir, sizeof(current_dir));
    
    strcpy(repo_root, current_dir);
    char* last_slash = strrchr(repo_root, '/');
    if (last_slash) {
        *last_slash = '\0';
    }
}

void normalize_repo_path(const char* repo_root, const char* file_path, char* normalized_path) {
    if (strncmp(file_path, repo_root, strlen(repo_root)) == 0) {
        strcpy(normalized_path, file_path + strlen(repo_root) + 1);
    } else {
        strcpy(normalized_path, file_path);
    }
}

int should_skip_file(const char* file_path, const char* repo_root) {
    char relative_file[MAX_PATH];
    normalize_repo_path(repo_root, file_path, relative_file);
    
    if (strcmp(relative_file, "src/plugins/web-search-providers.ts") == 0) {
        return 0;
    }
    
    if (strcmp(relative_file, "src/plugins/bundled-web-search-registry.ts") == 0) {
        return 1;
    }
    
    if (strncmp(relative_file, "src/plugins/contracts/", 23) == 0) {
        return 1;
    }
    
    if (strstr(relative_file, "src/plugins/runtime/runtime-") != NULL) {
        char* ext_start = strrchr(relative_file, '.');
        if (ext_start && (strcmp(ext_start, ".ts") == 0 || strcmp(ext_start, ".mts") == 0 || 
                          strcmp(ext_start, ".cts") == 0 || strcmp(ext_start, ".js") == 0 ||
                          strcmp(ext_start, ".mjs") == 0 || strcmp(ext_start, ".cjs") == 0)) {
            return 1;
        }
    }
    
    return 0;
}

void classify_resolved_extension_reason(const char* kind, const char* resolved_path, char* reason) {
    const char* verb;
    if (strcmp(kind, "export") == 0) {
        verb = "re-exports";
    } else if (strcmp(kind, "dynamic-import") == 0) {
        verb = "dynamically imports";
    } else {
        verb = "imports";
    }
    
    if (strncmp(resolved_path, "extensions/", 11) == 0) {
        char temp_path[MAX_PATH];
        strcpy(temp_path, resolved_path + 11);
        char* slash = strchr(temp_path, '/');
        if (slash) {
            *slash = '\0';
            if (strncmp(slash + 1, "src/", 4) == 0) {
                sprintf(reason, "%s extension implementation from src/plugins", verb);
                return;
            } else if (strncmp(slash + 1, "index.", 6) == 0) {
                sprintf(reason, "%s extension entrypoint from src/plugins", verb);
                return;
            }
        }
    }
    
    sprintf(reason, "%s extension-owned file from src/plugins", verb);
}

int collect_files_recursive(const char* dir_path, char*** files, int* count) {
    DIR* dir = opendir(dir_path);
    if (!dir) {
        return 0;
    }
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        
        char full_path[MAX_PATH];
        snprintf(full_path, sizeof(full_path), "%s/%s", dir_path, entry->d_name);
        
        struct stat statbuf;
        if (stat(full_path, &statbuf) == 0) {
            if (S_ISDIR(statbuf.st_mode)) {
                collect_files_recursive(full_path, files, count);
            } else if (strstr(entry->d_name, ".ts") || strstr(entry->d_name, ".tsx")) {
                *files = realloc(*files, (*count + 1) * sizeof(char*));
                (*files)[*count] = malloc(strlen(full_path) + 1);
                strcpy((*files)[*count], full_path);
                (*count)++;
            }
        }
    }
    
    closedir(dir);
    return 1;
}

int compare_entries(const void* a, const void* b) {
    const InventoryEntry* entry_a = (const InventoryEntry*)a;
    const InventoryEntry* entry_b = (const InventoryEntry*)b;
    
    int file_cmp = strcmp(entry_a->file, entry_b->file);
    if (file_cmp != 0) return file_cmp;
    
    int line_cmp = entry_a->line - entry_b->line;
    if (line_cmp != 0) return line_cmp;
    
    int kind_cmp = strcmp(entry_a->kind, entry_b->kind);
    if (kind_cmp != 0) return kind_cmp;
    
    int spec_cmp = strcmp(entry_a->specifier, entry_b->specifier);
    if (spec_cmp != 0) return spec_cmp;
    
    return strcmp(entry_a->reason, entry_b->reason);
}

void scan_import_boundary_violations(const char* file_path, const char* repo_root, InventoryEntry** entries, int* count) {
    FILE* file = fopen(file_path, "r");
    if (!file) return;
    
    char line[MAX_LINE_LENGTH];
    int line_number = 0;
    
    while (fgets(line, sizeof(line), file)) {
        line_number++;
        
        // Simple pattern matching for import statements
        if (strstr(line, "from \"") || strstr(line, "from '") || 
            strstr(line, "import(") || strstr(line, "require(")) {
            
            char* import_start = strstr(line, "\"");
            if (!import_start) import_start = strstr(line, "'");
            
            if (import_start) {
                import_start++;
                char* import_end = strchr(import_start, '"');
                if (!import_end) import_end = strchr(import_start, '\'');
                
                if (import_end) {
                    char specifier[MAX_PATH];
                    strncpy(specifier, import_start, import_end - import_start);
                    specifier[import_end - import_start] = '\0';
                    
                    if (strncmp(specifier, bundled_plugin_path_prefix, strlen(bundled_plugin_path_prefix)) == 0) {
                        *entries = realloc(*entries, (*count + 1) * sizeof(InventoryEntry));
                        
                        InventoryEntry* entry = &(*entries)[*count];
                        normalize_repo_path(repo_root, file_path, entry->file);
                        entry->line = line_number;
                        
                        if (strstr(line, "export")) {
                            strcpy(entry->kind, "export");
                        } else if (strstr(line, "import(")) {
                            strcpy(entry->kind, "dynamic-import");
                        } else {
                            strcpy(entry->kind, "import");
                        }
                        
                        strcpy(entry->specifier, specifier);
                        strcpy(entry->resolved_path, specifier);
                        classify_resolved_extension_reason(entry->kind, specifier, entry->reason);
                        
                        (*count)++;
                    }
                }
            }
        }
    }
    
    fclose(file);
}

void scan_web_search_registry_smells(const char* file_path, const char* repo_root, InventoryEntry** entries, int* count) {
    char relative_file[MAX_PATH];
    normalize_repo_path(repo_root, file_path, relative_file);
    
    if (strcmp(relative_file, "src/plugins/web-search-providers.ts") != 0) {
        return;
    }
    
    FILE* file = fopen(file_path, "r");
    if (!file) return;
    
    char line[MAX_LINE_LENGTH];
    int line_number = 0;
    
    while (fgets(line, sizeof(line), file)) {
        line_number++;
        
        if (strstr(line, "web-search-plugin-factory.js")) {
            *entries = realloc(*entries, (*count + 1) * sizeof(InventoryEntry));
            
            InventoryEntry* entry = &(*entries)[*count];
            strcpy(entry->file, relative_file);
            entry->line = line_number;
            strcpy(entry->kind, "registry-smell");
            strcpy(entry->specifier, "../agents/tools/web-search-plugin-factory.js");
            strcpy(entry->resolved_path, "src/agents/tools/web-search-plugin-factory.js");
            strcpy(entry->reason, "imports core-owned web search provider factory into plugin registry");
            
            (*count)++;
        }
        
        char* plugin_match = strstr(line, "pluginId:");
        if (plugin_match) {
            char* quote_start = strchr(plugin_match, '"');
            if (quote_start) {
                char* quote_end = strchr(quote_start + 1, '"');
                if (quote_end) {
                    char plugin_id[100];
                    strncpy(plugin_id, quote_start + 1, quote_end - quote_start - 1);
                    plugin_id[quote_end - quote_start - 1] = '\0';
                    
                    if (is_bundled_web_search_plugin_id(plugin_id)) {
                        *entries = realloc(*entries, (*count + 1) * sizeof(InventoryEntry));
                        
                        InventoryEntry* entry = &(*entries)[*count];
                        strcpy(entry->file, relative_file);
                        entry->line = line_number;
                        strcpy(entry->kind, "registry-smell");
                        strcpy(entry->specifier, plugin_id);
                        strcpy(entry->resolved_path, relative_file);
                        strcpy(entry->reason, "hardcodes bundled web search plugin ownership in core registry");
                        
                        (*count)++;
                    }
                }
            }
        }
        
        char* provider_match = strstr(line, "id:");
        if (provider_match) {
            char* quote_start = strchr(provider_match, '"');
            if (quote_start) {
                char* quote_end = strchr(quote_start + 1, '"');
                if (quote_end) {
                    char provider_id[100];
                    strncpy(provider_id, quote_start + 1, quote_end - quote_start - 1);
                    provider_id[quote_end - quote_start - 1] = '\0';
                    
                    if (is_bundled_web_search_provider(provider_id)) {
                        *entries = realloc(*entries, (*count + 1) * sizeof(InventoryEntry));
                        
                        InventoryEntry* entry = &(*entries)[*count];
                        strcpy(entry->file, relative_file);
                        entry->line = line_number;
                        strcpy(entry->kind, "registry-smell");
                        strcpy(entry->specifier, provider_id);
                        strcpy(entry->resolved_path, relative_file);
                        strcpy(entry->reason, "hardcodes bundled web search provider metadata in core registry");
                        
                        (*count)++;
                    }
                }
            }
        }
    }
    
    fclose(file);
}

void collect_plugin_extension_import_boundary_inventory(const char* repo_root, InventoryEntry** entries, int* count) {
    char scan_roots[MAX_PATH];
    snprintf(scan_roots, sizeof(scan_roots), "%s/src/plugins", repo_root);
    
    char** files = NULL;
    int file_count = 0;
    
    collect_files_recursive(scan_roots, &files, &file_count);
    
    for (int i = 0; i < file_count; i++) {
        if (!should_skip_file(files[i], repo_root)) {
            scan_import_boundary_violations(files[i], repo_root, entries, count);
            scan_web_search_registry_smells(files[i], repo_root, entries, count);
        }
        free(files[i]);
    }
    free(files);
    
    qsort(*entries, *count, sizeof(InventoryEntry), compare_entries);
}

void format_inventory_human(InventoryEntry* entries, int count) {
    if (count == 0) {
        printf("Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found.\n");
        return;
    }
    
    printf("Rule: src/plugins/** must not import bundled plugin files\nPlugin extension import boundary inventory:\n");
    
    char active_file[MAX_PATH] = "";
    for (int i = 0; i < count; i++) {
        if (strcmp(entries[i].file, active_file) != 0) {
            strcpy(active_file, entries[i].file);
            printf("%s\n", active_file);
        }
        printf("  - line %d [%s] %s\n", entries[i].line, entries[i].kind, entries[i].reason);
        printf("    specifier: %s\n", entries[i].specifier);
        printf("    resolved: %s\n", entries[i].resolved_path);
    }
}

int main(int argc, char* argv[]) {
    char repo_root[MAX_PATH];
    get_repo_root(repo_root);
    
    InventoryEntry* entries = NULL;
    int count = 0;
    
    collect_plugin_extension_import_boundary_inventory(repo_root, &entries, &count);
    
    format_inventory_human(entries, count);
    
    for (int i = 0; i < count; i++) {
        // Entries are freed with the array
    }
    free(entries);
    
    return count > 0 ? 1 : 0;
}
