// abstraction-provenance: {"artifact_sha256": "51e3f5a8883a6c43c49433a777303ba22ff0ddf0ba97ea7fa708b27e36b9635e", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "c"}
// check-plugin-sdk-exports.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/stat.h>

#define MAX_PATH 1024
#define MAX_CONTENT 102400
#define MAX_EXPORTS 100

const char* required_exports[] = {
    "emptyPluginConfigSchema",
    "onDiagnosticEvent",
    "registerContextEngine",
    "delegateCompactionToRuntime"
};

const char* plugin_sdk_subpaths[] = {
    "context-engine",
    "diagnostic",
    "document",
    "file",
    "lsp",
    "module",
    "project",
    "runtime",
    "test",
    "types",
    "util"
};

const char* required_runtime_shim_entries[] = {
    "compat.js",
    "root-alias.cjs"
};

int file_exists(const char* path) {
    struct stat buffer;
    return (stat(path, &buffer) == 0);
}

char* read_file(const char* path) {
    int fd = open(path, O_RDONLY);
    if (fd == -1) {
        return NULL;
    }

    char* content = malloc(MAX_CONTENT);
    if (!content) {
        close(fd);
        return NULL;
    }

    ssize_t bytes_read = read(fd, content, MAX_CONTENT - 1);
    if (bytes_read == -1) {
        free(content);
        close(fd);
        return NULL;
    }

    content[bytes_read] = '\0';
    close(fd);
    return content;
}

void get_dirname(char* result, const char* filepath) {
    char* last_slash = strrchr(filepath, '/');
    if (last_slash) {
        size_t len = last_slash - filepath;
        strncpy(result, filepath, len);
        result[len] = '\0';
    } else {
        strcpy(result, ".");
    }
}

int extract_exports(char* content, char exports[MAX_EXPORTS][MAX_PATH]) {
    // Suche das letzte Vorkommen von "export { ... }"
    char* last_export = strrchr(content, 't');
    if (!last_export) return 0;
    
    while (last_export > content && *(last_export-1) != 'r') last_export--;
    if (last_export <= content) return 0;
    
    char* start_brace = strchr(last_export, '{');
    if (!start_brace) return 0;
    
    char* end_brace = strchr(start_brace, '}');
    if (!end_brace) return 0;
    
    *end_brace = '\0';
    
    // Parse die Exporte
    int count = 0;
    char* token = strtok(start_brace + 1, ",");
    while (token && count < MAX_EXPORTS) {
        // Entferne Leerzeichen
        while (*token == ' ') token++;
        
        // Prüfe auf "as" Alias
        char* as_ptr = strstr(token, " as ");
        if (as_ptr) {
            as_ptr += 4;
            while (*as_ptr == ' ') as_ptr++;
            strncpy(exports[count], as_ptr, MAX_PATH-1);
            exports[count][MAX_PATH-1] = '\0';
        } else {
            // Entferne trailing spaces
            char* end = token + strlen(token) - 1;
            while (end > token && *end == ' ') end--;
            *(end + 1) = '\0';
            strncpy(exports[count], token, MAX_PATH-1);
            exports[count][MAX_PATH-1] = '\0';
        }
        count++;
        token = strtok(NULL, ",");
    }
    
    return count;
}

int main(int argc, char* argv[]) {
    char script_path[MAX_PATH];
    char dir_path[MAX_PATH];
    char dist_file[MAX_PATH];
    
    // Bestimme das Verzeichnis des Skripts
    ssize_t len = readlink("/proc/self/exe", script_path, sizeof(script_path)-1);
    if (len != -1) {
        script_path[len] = '\0';
        get_dirname(dir_path, script_path);
        // Gehe zwei Ebenen höher (../..)
        char* last_slash = strrchr(dir_path, '/');
        if (last_slash) {
            *last_slash = '\0';
            last_slash = strrchr(dir_path, '/');
            if (last_slash) {
                *last_slash = '\0';
            }
        }
    } else {
        strcpy(dir_path, ".."); // Fallback
    }
    
    // Erstelle Pfad zur dist/plugin-sdk/index.js
    snprintf(dist_file, sizeof(dist_file), "%s/dist/plugin-sdk/index.js", dir_path);
    
    if (!file_exists(dist_file)) {
        fprintf(stderr, "ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first.\n");
        exit(1);
    }
    
    char* content = read_file(dist_file);
    if (!content) {
        fprintf(stderr, "ERROR: Could not read dist/plugin-sdk/index.js\n");
        exit(1);
    }
    
    char exports[MAX_EXPORTS][MAX_PATH] = {{0}};
    int export_count = extract_exports(content, exports);
    
    if (export_count == 0) {
        fprintf(stderr, "ERROR: Could not find export statement in dist/plugin-sdk/index.js\n");
        free(content);
        exit(1);
    }
    
    // Erstelle Set der Exporte
    int export_found[MAX_EXPORTS] = {0};
    
    // Prüfe required exports
    int missing = 0;
    for (int i = 0; i < sizeof(required_exports)/sizeof(required_exports[0]); i++) {
        int found = 0;
        for (int j = 0; j < export_count; j++) {
            if (strcmp(exports[j], required_exports[i]) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            fprintf(stderr, "MISSING EXPORT: %s\n", required_exports[i]);
            missing++;
        }
    }
    
    // Prüfe plugin-sdk subpaths
    for (int i = 0; i < sizeof(plugin_sdk_subpaths)/sizeof(plugin_sdk_subpaths[0]); i++) {
        char js_path[MAX_PATH];
        char dts_path[MAX_PATH];
        
        snprintf(js_path, sizeof(js_path), "%s/dist/plugin-sdk/%s.js", dir_path, plugin_sdk_subpaths[i]);
        snprintf(dts_path, sizeof(dts_path), "%s/dist/plugin-sdk/%s.d.ts", dir_path, plugin_sdk_subpaths[i]);
        
        if (!file_exists(js_path)) {
            fprintf(stderr, "MISSING SUBPATH JS: dist/plugin-sdk/%s.js\n", plugin_sdk_subpaths[i]);
            missing++;
        }
        if (!file_exists(dts_path)) {
            fprintf(stderr, "MISSING SUBPATH DTS: dist/plugin-sdk/%s.d.ts\n", plugin_sdk_subpaths[i]);
            missing++;
        }
    }
    
    // Prüfe runtime shims
    for (int i = 0; i < sizeof(required_runtime_shim_entries)/sizeof(required_runtime_shim_entries[0]); i++) {
        char shim_path[MAX_PATH];
        snprintf(shim_path, sizeof(shim_path), "%s/dist/plugin-sdk/%s", dir_path, required_runtime_shim_entries[i]);
        
        if (!file_exists(shim_path)) {
            fprintf(stderr, "MISSING RUNTIME SHIM: dist/plugin-sdk/%s\n", required_runtime_shim_entries[i]);
            missing++;
        }
    }
    
    if (missing > 0) {
        fprintf(stderr, "\nERROR: %d required plugin-sdk artifact(s) missing (named exports or subpath files).\n", missing);
        fprintf(stderr, "This will break published plugin-sdk artifacts.\n");
        fprintf(stderr, "Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild.\n");
        free(content);
        exit(1);
    }
    
    printf("OK: All %zu required plugin-sdk exports verified.\n", 
           sizeof(required_exports)/sizeof(required_exports[0]));
    
    free(content);
    return 0;
}
