// abstraction-provenance: {"artifact_sha256": "776bed937db20852963b87f8ff5968e09c6a11bb0ba466759051bd36a7e290e2", "source_sha256": "269bd9480233ace481b4134c44287e5011c4a07bcee78c4bac83819fdfcd706e", "target_language": "c"}
// live-docker-auth.sh — portiert nach c
// Quelle: shell, Manager: live-docker-auth.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define MAX_TOKENS 1024
#define MAX_PATH_LEN 512

typedef struct {
    char *value;
} Token;

static int trim(char *str) {
    if (!str) return 0;
    
    while (*str && isspace((unsigned char)*str)) str++;
    if (!*str) return 0;
    
    char *end = str + strlen(str) - 1;
    while (end > str && isspace((unsigned char)*end)) end--;
    *(end + 1) = '\0';
    
    return 1;
}

static int normalize_auth_dir(const char *input, char *output) {
    if (!input || !output) return 0;
    
    char temp[MAX_PATH_LEN];
    strncpy(temp, input, MAX_PATH_LEN - 1);
    temp[MAX_PATH_LEN - 1] = '\0';
    
    if (!trim(temp)) return 0;
    
    size_t len = strlen(temp);
    if (temp[0] == '.') {
        memmove(temp, temp + 1, len - 1);
        temp[len - 1] = '\0';
    }
    
    snprintf(output, MAX_PATH_LEN, ".%s", temp);
    return 1;
}

static const char *get_auth_dir_for_provider(const char *provider) {
    if (!provider) return NULL;
    
    char trimmed[MAX_PATH_LEN];
    strncpy(trimmed, provider, MAX_PATH_LEN - 1);
    trimmed[MAX_PATH_LEN - 1] = '\0';
    
    if (trim(trimmed)) {
        if (strcmp(trimmed, "gemini") == 0 || strcmp(trimmed, "gemini-cli") == 0 || strcmp(trimmed, "google-gemini-cli") == 0) {
            return ".gemini";
        } else if (strcmp(trimmed, "minimax") == 0 || strcmp(trimmed, "minimax-portal") == 0) {
            return ".minimax";
        }
    }
    
    return NULL;
}

static const char *get_auth_files_for_provider(const char *provider) {
    if (!provider) return NULL;
    
    char trimmed[MAX_PATH_LEN];
    strncpy(trimmed, provider, MAX_PATH_LEN - 1);
    trimmed[MAX_PATH_LEN - 1] = '\0';
    
    if (trim(trimmed)) {
        if (strcmp(trimmed, "codex-cli") == 0 || strcmp(trimmed, "openai-codex") == 0) {
            return ".codex/auth.json";
        } else if (strcmp(trimmed, "anthropic") == 0 || strcmp(trimmed, "claude-cli") == 0) {
            return ".claude.json";
        }
    }
    
    return NULL;
}

static int collect_auth_dirs_from_csv(const char *raw, FILE **out) {
    if (!raw || !*out) return 0;
    
    char *tokens[MAX_TOKENS];
    int count = 0;
    
    char *saveptr;
    char *token_str = strtok_r((char *)raw, ",", &saveptr);
    
    while (token_str && count < MAX_TOKENS) {
        if (!trim(token_str)) break;
        
        tokens[count++] = strdup(token_str);
        token_str = strtok_r(NULL, ",", &saveptr);
    }
    
    for (int i = 0; i < count; i++) {
        char normalized[MAX_PATH_LEN];
        if (!normalize_auth_dir(tokens[i], normalized)) {
            free(tokens[i]);
            continue;
        }
        
        const char *result = get_auth_dir_for_provider(tokens[i]);
        if (result) {
            fprintf(*out, "%s\n", result);
        }
        
        free(tokens[i]);
    }
    
    return 1;
}

static int collect_auth_dirs_from_override(const char *env_var, FILE **out) {
    const char *raw = getenv(env_var);
    if (!raw || !*out) return 0;
    
    char trimmed[MAX_PATH_LEN];
    strncpy(trimmed, raw, MAX_PATH_LEN - 1);
    trimmed[MAX_PATH_LEN - 1] = '\0';
    
    if (!trim(trimmed)) return 0;
    
    if (strcmp(trimmed, "all") == 0) {
        fprintf(*out, ".gemini\n");
        fprintf(*out, ".minimax\n");
        return 1;
    } else if (strcmp(trimmed, "none") == 0) {
        return 0;
    }
    
    char *saveptr;
    char *token_str = strtok_r((char *)trimmed, ",", &saveptr);
    
    while (token_str) {
        char normalized[MAX_PATH_LEN];
        if (!normalize_auth_dir(token_str, normalized)) {
            token_str = strtok_r(NULL, ",", &saveptr);
            continue;
        }
        
        fprintf(*out, "%s\n", normalized);
        token_str = strtok_r(NULL, ",", &saveptr);
    }
    
    return 1;
}

static int collect_auth_dirs(const char *env_var) {
    FILE *out = stdout;
    
    if (collect_auth_dirs_from_override(env_var, &out)) {
        return 0;
    }
    
    fprintf(out, ".gemini\n");
    fprintf(out, ".minimax\n");
    
    return 1;
}

static int collect_auth_files_from_csv(const char *raw, FILE **out) {
    if (!raw || !*out) return 0;
    
    char *tokens[MAX_TOKENS];
    int count = 0;
    
    char *saveptr;
    char *token_str = strtok_r((char *)raw, ",", &saveptr);
    
    while (token_str && count < MAX_TOKENS) {
        if (!trim(token_str)) break;
        
        tokens[count++] = strdup(token_str);
        token_str = strtok_r(NULL, ",", &saveptr);
    }
    
    for (int i = 0; i < count; i++) {
        char normalized[MAX_PATH_LEN];
        if (!normalize_auth_dir(tokens[i], normalized)) {
            free(tokens[i]);
            continue;
        }
        
        const char *result = get_auth_files_for_provider(tokens[i]);
        if (result) {
            fprintf(*out, "%s\n", result);
        }
        
        free(tokens[i]);
    }
    
    return 1;
}

static int collect_auth_files_from_override(const char *env_var, FILE **out) {
    const char *raw = getenv(env_var);
    if (!raw || !*out) return 0;
    
    char trimmed[MAX_PATH_LEN];
    strncpy(trimmed, raw, MAX_PATH_LEN - 1);
    trimmed[MAX_PATH_LEN - 1] = '\0';
    
    if (!trim(trimmed)) return 0;
    
    if (strcmp(trimmed, "all") == 0) {
        fprintf(*out, ".codex/auth.json\n");
        fprintf(*out, ".codex/config.toml\n");
        fprintf(*out, ".claude.json\n");
        fprintf(*out, ".claude/.credentials.json\n");
        fprintf(*out, ".claude/settings.json\n");
        fprintf(*out, ".claude/settings.local.json\n");
        return 1;
    } else if (strcmp(trimmed, "none") == 0) {
        return 0;
    }
    
    // Implementation for comma-separated override similar to dirs but simplified based on original logic
    char *saveptr;
    char *token_str = strtok_r((char *)trimmed, ",", &saveptr);
    
    while (token_str) {
        char normalized[MAX_PATH_LEN];
        if (!normalize_auth_dir(token_str, normalized)) {
            token_str = strtok_r(NULL, ",", &saveptr);
            continue;
        }
        
        const char *result = get_auth_files_for_provider(token_str);
        if (result) {
            fprintf(*out, "%s\n", result);
        }
        token_str = strtok_r(NULL, ",", &saveptr);
    }
    
    return 1;
}

static int collect_auth_files(const char *env_var) {
    FILE *out = stdout;
    
    if (collect_auth_files_from_override(env_var, &out)) {
        return 0;
    }
    
    fprintf(out, ".codex/auth.json\n");
    fprintf(out, ".codex/config.toml\n");
    fprintf(out, ".claude.json\n");
    fprintf(out, ".claude/.credentials.json\n");
    fprintf(out, ".claude/settings.json\n");
    fprintf(out, ".claude/settings.local.json\n");
    
    return 1;
}

static int join_csv(const char **args) {
    if (!args || !*args) return 0;
    
    int first = 1;
    for (int i = 0; args[i]; i++) {
        if (!trim(args[i])) continue;
        
        if (first) {
            printf("%s", args[i]);
            first = 0;
        } else {
            printf(",%s", args[i]);
        }
    }
    
    return 1;
}

int main(int argc, char *argv[]) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <command> [args...]\n", argv[0]);
        fprintf(stderr, "Commands:\n");
        fprintf(stderr, "  collect_dirs <env_var>\n");
        fprintf(stderr, "  collect_files <env_var>\n");
        return 1;
    }
    
    const char *cmd = argv[1];
    
    if (strcmp(cmd, "collect_dirs") == 0) {
        if (argc < 2) {
            fprintf(stderr, "Error: collect_dirs requires an environment variable name\n");
            return 1;
        }
        return collect_auth_dirs(argv[2]);
    } else if (strcmp(cmd, "collect_files") == 0) {
        if (argc < 2) {
            fprintf(stderr, "Error: collect_files requires an environment variable name\n");
            return 1;
        }
        return collect_auth_files(argv[2]);
    } else if (strcmp(cmd, "join") == 0) {
        return join_csv(&argv[2]);
    } else {
        fprintf(stderr, "Unknown command: %s\n", cmd);
        return 1;
    }
    
    return 0;
}
