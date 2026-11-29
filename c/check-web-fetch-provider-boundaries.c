// abstraction-provenance: {"artifact_sha256": "bbda426d6ade1720273fc6d35250ad68a09cdcedc369a7a28c6d5a37cd26a639", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "c"}
// check-web-fetch-provider-boundaries.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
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
#define MAX_LINE_LENGTH 8192

const char* scan_extensions[] = {".ts", ".js", ".mjs", ".cjs"};
const int scan_extensions_count = 4;

const char* ignored_dir_names[] = {
    ".artifacts", ".git", ".turbo", "build", 
    "coverage", "dist", "extensions", "node_modules"
};
const int ignored_dir_names_count = 8;

const char* allowed_files[] = {
    "src/agents/tools/web-fetch.test-harness.ts",
    "src/config/legacy-web-fetch.ts",
    "src/config/zod-schema.agent-runtime.ts",
    "src/secrets/target-registry-data.ts"
};
const int allowed_files_count = 4;

const char* suspicious_patterns[] = {
    "fetchFirecrawlContent",
    "firecrawl-fetch-provider.js",
    "createFirecrawlWebFetchProvider",
    "providerId: *\"firecrawl\"",
    "provider: *\"firecrawl\"",
    "id: *\"firecrawl\""
};
const int suspicious_patterns_count = 6;

typedef struct {
    char file[MAX_PATH];
    int line;
    char reason[256];
} violation_t;

int violations_count = 0;
violation_t* violations = NULL;

char repo_root[MAX_PATH];

int ends_with(const char* str, const char* suffix) {
    size_t str_len = strlen(str);
    size_t suffix_len = strlen(suffix);
    if (suffix_len > str_len) {
        return 0;
    }
    return strncmp(str + str_len - suffix_len, suffix, suffix_len) == 0;
}

int starts_with(const char* str, const char* prefix) {
    return strncmp(str, prefix, strlen(prefix)) == 0;
}

int is_scan_extension(const char* filename) {
    for (int i = 0; i < scan_extensions_count; i++) {
        if (ends_with(filename, scan_extensions[i])) {
            return 1;
        }
    }
    return 0;
}

int is_ignored_dir(const char* dirname) {
    for (int i = 0; i < ignored_dir_names_count; i++) {
        if (strcmp(dirname, ignored_dir_names[i]) == 0) {
            return 1;
        }
    }
    return 0;
}

int is_allowed_file(const char* filepath) {
    for (int i = 0; i < allowed_files_count; i++) {
        if (strcmp(filepath, allowed_files[i]) == 0) {
            return 1;
        }
    }
    return 0;
}

int contains_firecrawl(const char* line) {
    return strstr(line, "firecrawl") != NULL || strstr(line, "Firecrawl") != NULL;
}

int matches_suspicious_pattern(const char* line) {
    for (int i = 0; i < suspicious_patterns_count; i++) {
        if (strstr(line, suspicious_patterns[i]) != NULL) {
            return 1;
        }
    }
    return 0;
}

void add_violation(const char* file, int line_num, const char* reason) {
    violations = realloc(violations, (violations_count + 1) * sizeof(violation_t));
    strcpy(violations[violations_count].file, file);
    violations[violations_count].line = line_num;
    strcpy(violations[violations_count].reason, reason);
    violations_count++;
}

int compare_violations(const void* a, const void* b) {
    violation_t* va = (violation_t*)a;
    violation_t* vb = (violation_t*)b;
    int file_cmp = strcmp(va->file, vb->file);
    if (file_cmp != 0) {
        return file_cmp;
    }
    return va->line - vb->line;
}

void scan_file(const char* filepath) {
    FILE* file = fopen(filepath, "r");
    if (!file) {
        return;
    }

    char relative_path[MAX_PATH];
    if (strlen(filepath) > strlen(repo_root) && starts_with(filepath, repo_root)) {
        strcpy(relative_path, filepath + strlen(repo_root) + 1);
    } else {
        strcpy(relative_path, filepath);
    }

    if (is_allowed_file(relative_path) || strstr(relative_path, ".test.") != NULL) {
        fclose(file);
        return;
    }

    char line[MAX_LINE_LENGTH];
    int line_num = 0;
    while (fgets(line, sizeof(line), file)) {
        line_num++;
        
        if (!contains_firecrawl(line)) {
            continue;
        }
        
        if (!matches_suspicious_pattern(line)) {
            continue;
        }
        
        add_violation(relative_path, line_num, 
                     "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic");
    }
    
    fclose(file);
}

void scan_directory(const char* dirpath) {
    DIR* dir = opendir(dirpath);
    if (!dir) {
        return;
    }

    struct dirent* entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }

        char full_path[MAX_PATH];
        snprintf(full_path, sizeof(full_path), "%s/%s", dirpath, entry->d_name);

        struct stat statbuf;
        if (stat(full_path, &statbuf) == -1) {
            continue;
        }

        if (S_ISDIR(statbuf.st_mode)) {
            if (!is_ignored_dir(entry->d_name)) {
                scan_directory(full_path);
            }
        } else if (S_ISREG(statbuf.st_mode) && is_scan_extension(entry->d_name)) {
            scan_file(full_path);
        }
    }

    closedir(dir);
}

int collect_web_fetch_provider_boundary_violations() {
    violations_count = 0;
    if (violations) {
        free(violations);
        violations = NULL;
    }

    scan_directory("src");
    
    qsort(violations, violations_count, sizeof(violation_t), compare_violations);
    
    return violations_count;
}

int main(int argc, char* argv[]) {
    int json_output = 0;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--json") == 0) {
            json_output = 1;
            break;
        }
    }

    getcwd(repo_root, sizeof(repo_root));

    collect_web_fetch_provider_boundary_violations();

    if (json_output) {
        printf("[\n");
        for (int i = 0; i < violations_count; i++) {
            printf("  {\n");
            printf("    \"file\": \"%s\",\n", violations[i].file);
            printf("    \"line\": %d,\n", violations[i].line);
            printf("    \"reason\": \"%s\"\n", violations[i].reason);
            printf("  }%s\n", (i == violations_count - 1) ? "" : ",");
        }
        printf("]\n");
    } else if (violations_count > 0) {
        for (int i = 0; i < violations_count; i++) {
            fprintf(stderr, "%s:%d %s\n", violations[i].file, violations[i].line, violations[i].reason);
        }
    }

    if (violations) {
        free(violations);
    }

    return violations_count == 0 ? 0 : 1;
}
