// abstraction-provenance: {"artifact_sha256": "b3de51bb3226d60805170e0c595eaa7e5cd0d48afc10a464271ac55c40bbf7b5", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "c"}
// check-plugin-sdk-subpath-exports.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <libgen.h>
#include <ctype.h>

#define MAX_PATH 4096
#define MAX_LINE 8192

typedef struct {
    char **items;
    int count;
    int capacity;
} StringSet;

typedef struct {
    char *file;
    int line;
    char *kind;
    char *specifier;
    char *subpath;
    char **missingFrom;
    int missingCount;
} Violation;

StringSet* create_string_set() {
    StringSet* set = malloc(sizeof(StringSet));
    set->items = malloc(16 * sizeof(char*));
    set->count = 0;
    set->capacity = 16;
    return set;
}

void add_to_set(StringSet* set, const char* item) {
    for (int i = 0; i < set->count; i++) {
        if (strcmp(set->items[i], item) == 0) {
            return;
        }
    }
    
    if (set->count >= set->capacity) {
        set->capacity *= 2;
        set->items = realloc(set->items, set->capacity * sizeof(char*));
    }
    
    set->items[set->count] = strdup(item);
    set->count++;
}

int contains_in_set(StringSet* set, const char* item) {
    for (int i = 0; i < set->count; i++) {
        if (strcmp(set->items[i], item) == 0) {
            return 1;
        }
    }
    return 0;
}

void free_string_set(StringSet* set) {
    if (set) {
        for (int i = 0; i < set->count; i++) {
            free(set->items[i]);
        }
        free(set->items);
        free(set);
    }
}

char* read_file(const char* filepath) {
    FILE* file = fopen(filepath, "r");
    if (!file) {
        fprintf(stderr, "Could not open file: %s\n", filepath);
        return NULL;
    }
    
    fseek(file, 0, SEEK_END);
    long size = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char* content = malloc(size + 1);
    fread(content, 1, size, file);
    content[size] = '\0';
    
    fclose(file);
    return content;
}

char* get_repo_root() {
    static char repo_root[MAX_PATH];
    if (getcwd(repo_root, sizeof(repo_root)) == NULL) {
        fprintf(stderr, "Could not get current directory\n");
        exit(1);
    }
    
    char* pos = strstr(repo_root, "/scripts");
    if (pos) {
        *pos = '\0';
    }
    
    return repo_root;
}

StringSet* read_package_exports(const char* repo_root) {
    StringSet* exports = create_string_set();
    
    char package_path[MAX_PATH];
    snprintf(package_path, sizeof(package_path), "%s/package.json", repo_root);
    
    char* content = read_file(package_path);
    if (!content) {
        return exports;
    }
    
    char* exports_start = strstr(content, "\"exports\"");
    if (!exports_start) {
        free(content);
        return exports;
    }
    
    char* obj_start = strchr(exports_start, '{');
    if (!obj_start) {
        free(content);
        return exports;
    }
    
    char* pos = obj_start;
    while (*pos && *pos != '}') {
        while (*pos && isspace(*pos)) pos++;
        if (*pos == '"') {
            pos++;
            char* key_start = pos;
            while (*pos && *pos != '"') pos++;
            if (*pos == '"') {
                *pos = '\0';
                if (strncmp(key_start, "./plugin-sdk/", 13) == 0) {
                    add_to_set(exports, key_start + 13);
                }
                pos++;
            }
        }
        while (*pos && *pos != ',' && *pos != '}') pos++;
        if (*pos == ',') pos++;
    }
    
    free(content);
    return exports;
}

StringSet* read_entrypoints(const char* repo_root) {
    StringSet* entrypoints = create_string_set();
    
    char entrypoints_path[MAX_PATH];
    snprintf(entrypoints_path, sizeof(entrypoints_path), "%s/scripts/lib/plugin-sdk-entrypoints.json", repo_root);
    
    char* content = read_file(entrypoints_path);
    if (!content) {
        return entrypoints;
    }
    
    char* pos = content;
    while ((pos = strstr(pos, "\""))) {
        pos++;
        char* entry_start = pos;
        while (*pos && *pos != '"') pos++;
        if (*pos == '"') {
            *pos = '\0';
            if (strcmp(entry_start, "index") != 0) {
                add_to_set(entrypoints, entry_start);
            }
            pos++;
        }
    }
    
    free(content);
    return entrypoints;
}

char* parse_plugin_sdk_subpath(const char* specifier) {
    if (strncmp(specifier, "openclaw/plugin-sdk/", 20) != 0) {
        return NULL;
    }
    
    const char* subpath = specifier + 20;
    if (strlen(subpath) == 0) {
        return NULL;
    }
    
    return strdup(subpath);
}

int is_typescript_file(const char* filename) {
    const char* ext = strrchr(filename, '.');
    return ext && (strcmp(ext, ".ts") == 0 || strcmp(ext, ".tsx") == 0);
}

void collect_ts_files_recursive(const char* dirpath, StringSet* files) {
    DIR* dir = opendir(dirpath);
    if (!dir) return;
    
    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        
        char full_path[MAX_PATH];
        snprintf(full_path, sizeof(full_path), "%s/%s", dirpath, entry->d_name);
        
        struct stat statbuf;
        if (stat(full_path, &statbuf) == 0) {
            if (S_ISDIR(statbuf.st_mode)) {
                collect_ts_files_recursive(full_path, files);
            } else if (is_typescript_file(entry->d_name)) {
                add_to_set(files, full_path);
            }
        }
    }
    
    closedir(dir);
}

StringSet* collect_typescript_files(const char* repo_root) {
    StringSet* files = create_string_set();
    
    const char* roots[] = {"src", "extensions", "scripts", "test"};
    int num_roots = 4;
    
    for (int i = 0; i < num_roots; i++) {
        char root_path[MAX_PATH];
        snprintf(root_path, sizeof(root_path), "%s/%s", repo_root, roots[i]);
        collect_ts_files_recursive(root_path, files);
    }
    
    return files;
}

int find_line_number(const char* content, const char* target) {
    int line = 1;
    const char* pos = content;
    
    while (pos && pos < target) {
        if (*pos == '\n') {
            line++;
        }
        pos++;
    }
    
    return line;
}

void check_import_specifier(const char* content, const char* specifier, const char* filepath, 
                           const char* repo_root, StringSet* entrypoints, StringSet* exports, 
                           Violation** violations, int* violation_count, int* violation_capacity) {
    
    char* subpath = parse_plugin_sdk_subpath(specifier);
    if (!subpath) {
        return;
    }
    
    int missing_from_count = 0;
    char* missing_from[2];
    
    if (!contains_in_set(entrypoints, subpath)) {
        missing_from[missing_from_count++] = "scripts/lib/plugin-sdk-entrypoints.json";
    }
    
    if (!contains_in_set(exports, subpath)) {
        missing_from[missing_from_count++] = "package.json exports";
    }
    
    if (missing_from_count == 0) {
        free(subpath);
        return;
    }
    
    if (*violation_count >= *violation_capacity) {
        *violation_capacity *= 2;
        *violations = realloc(*violations, *violation_capacity * sizeof(Violation));
    }
    
    Violation* v = &(*violations)[*violation_count];
    v->file = strdup(strstr(filepath, repo_root) ? strstr(filepath, repo_root) + strlen(repo_root) + 1 : filepath);
    v->line = find_line_number(content, specifier);
    v->kind = strdup("import");
    v->specifier = strdup(specifier);
    v->subpath = subpath;
    v->missingCount = missing_from_count;
    v->missingFrom = malloc(missing_from_count * sizeof(char*));
    
    for (int i = 0; i < missing_from_count; i++) {
        v->missingFrom[i] = strdup(missing_from[i]);
    }
    
    (*violation_count)++;
}

void find_imports_in_file(const char* filepath, const char* repo_root, StringSet* entrypoints, 
                          StringSet* exports, Violation** violations, int* violation_count, 
                          int* violation_capacity) {
    
    char* content = read_file(filepath);
    if (!content) return;
    
    char* pos = content;
    while ((pos = strstr(pos, "openclaw/plugin-sdk/"))) {
        char* specifier_start = pos;
        
        // Find the start of the string literal
        char* quote_pos = pos;
        while (quote_pos > content && *(quote_pos - 1) != '"' && *(quote_pos - 1) != '\'') {
            quote_pos--;
        }
        
        if (quote_pos <= content || (*(quote_pos - 1) != '"' && *(quote_pos - 1) != '\'')) {
            pos++;
            continue;
        }
        
        char quote_char = *(quote_pos - 1);
        char* end_quote = strchr(pos, quote_char);
        if (!end_quote) {
            pos++;
            continue;
        }
        
        *end_quote = '\0';
        check_import_specifier(content, specifier_start, filepath, repo_root, entrypoints, 
                               exports, violations, violation_count, violation_capacity);
        *end_quote = quote_char;
        
        pos = end_quote + 1;
    }
    
    free(content);
}

int compare_violations(const void* a, const void* b) {
    const Violation* va = (const Violation*)a;
    const Violation* vb = (const Violation*)b;
    
    int file_cmp = strcmp(va->file, vb->file);
    if (file_cmp != 0) return file_cmp;
    
    int line_cmp = va->line - vb->line;
    if (line_cmp != 0) return line_cmp;
    
    int kind_cmp = strcmp(va->kind, vb->kind);
    if (kind_cmp != 0) return kind_cmp;
    
    int spec_cmp = strcmp(va->specifier, vb->specifier);
    if (spec_cmp != 0) return spec_cmp;
    
    return strcmp(va->subpath, vb->subpath);
}

Violation* collect_violations(int* violation_count) {
    char* repo_root = get_repo_root();
    
    StringSet* entrypoints = read_entrypoints(repo_root);
    StringSet* exports = read_package_exports(repo_root);
    StringSet* files = collect_typescript_files(repo_root);
    
    int violation_capacity = 16;
    Violation* violations = malloc(violation_capacity * sizeof(Violation));
    *violation_count = 0;
    
    for (int i = 0; i < files->count; i++) {
        find_imports_in_file(files->items[i], repo_root, entrypoints, exports, 
                            &violations, violation_count, &violation_capacity);
    }
    
    qsort(violations, *violation_count, sizeof(Violation), compare_violations);
    
    free_string_set(entrypoints);
    free_string_set(exports);
    free_string_set(files);
    
    return violations;
}

void free_violations(Violation* violations, int count) {
    for (int i = 0; i < count; i++) {
        free(violations[i].file);
        free(violations[i].kind);
        free(violations[i].specifier);
        free(violations[i].subpath);
        for (int j = 0; j < violations[i].missingCount; j++) {
            free(violations[i].missingFrom[j]);
        }
        free(violations[i].missingFrom);
    }
    free(violations);
}

int main() {
    int violation_count;
    Violation* violations = collect_violations(&violation_count);
    
    if (violation_count == 0) {
        printf("OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.\n");
        free_violations(violations, violation_count);
        return 0;
    }
    
    printf("Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.\n");
    
    for (int i = 0; i < violation_count; i++) {
        Violation* v = &violations[i];
        printf("- %s:%d [%s] %s missing from ", v->file, v->line, v->kind, v->specifier);
        
        for (int j = 0; j < v->missingCount; j++) {
            if (j > 0) printf(" and ");
            printf("%s", v->missingFrom[j]);
        }
        printf("\n");
    }
    
    free_violations(violations, violation_count);
    return 1;
}
