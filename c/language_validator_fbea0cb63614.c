// abstraction-provenance: {"artifact_sha256": "67eda7618eea2dae4b2d2ca26d17956e05f2e395db755d489a9d080633076844", "source_sha256": "eb21431dabeaafc82a1e3ccf24278616e46ed082eca1de4d328c758ee82ee2c7", "target_language": "c"}
// language_validator.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/language_validator.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/language_validator.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <errno.h>
#include <signal.h>

#define MAX_LANGUAGES 10
#define MAX_ERRORS 100
#define MAX_WARNINGS 100
#define MAX_OUTPUT 4096
#define TIMEOUT_SECONDS 30

typedef struct {
    char language[32];
    char cmd[32];
    char args[32][32];
    int arg_count;
    char linter[32];
    char doc_url[256];
} LanguageConfig;

typedef struct {
    char* errors[MAX_ERRORS];
    char* warnings[MAX_WARNINGS];
    int error_count;
    int warning_count;
    int valid;
    char doc_url[256];
} ValidationResult;

LanguageConfig languages[] = {
    {"bash", "bash", {"-n"}, 1, "shellcheck", ""},
    {"sh", "sh", {"-n"}, 1, "shellcheck", ""},
    {"python", "python3", {"-m", "py_compile"}, 2, "pylint", ""},
    {"perl", "perl", {"-c"}, 1, "perlcritic", ""},
    {"raku", "raku", {"-c"}, 1, "", ""},
    {"powershell", "pwsh", {"-Command", "Get-Command"}, 2, "", "https://docs.microsoft.com/powershell/"},
    {"javascript", "node", {"--check"}, 1, "eslint", ""},
    {"tcl", "tclsh", {}, 0, "", "https://www.tcl.tk/"},
};

int num_languages = 8;

void init_validation_result(ValidationResult* result) {
    result->error_count = 0;
    result->warning_count = 0;
    result->valid = 1;
    result->doc_url[0] = '\0';
    for (int i = 0; i < MAX_ERRORS; i++) {
        result->errors[i] = NULL;
    }
    for (int i = 0; i < MAX_WARNINGS; i++) {
        result->warnings[i] = NULL;
    }
}

void add_error(ValidationResult* result, const char* error) {
    if (result->error_count < MAX_ERRORS - 1) {
        result->errors[result->error_count] = malloc(strlen(error) + 1);
        strcpy(result->errors[result->error_count], error);
        result->error_count++;
        result->valid = 0;
    }
}

void add_warning(ValidationResult* result, const char* warning) {
    if (result->warning_count < MAX_WARNINGS - 1) {
        result->warnings[result->warning_count] = malloc(strlen(warning) + 1);
        strcpy(result->warnings[result->warning_count], warning);
        result->warning_count++;
    }
}

void free_validation_result(ValidationResult* result) {
    for (int i = 0; i < result->error_count; i++) {
        free(result->errors[i]);
    }
    for (int i = 0; i < result->warning_count; i++) {
        free(result->warnings[i]);
    }
}

int file_exists(const char* path) {
    struct stat buffer;
    return (stat(path, &buffer) == 0);
}

char* read_command_output(const char* command, int* status) {
    FILE* fp;
    char* output = malloc(MAX_OUTPUT);
    output[0] = '\0';
    
    fp = popen(command, "r");
    if (fp == NULL) {
        *status = -1;
        return output;
    }
    
    char buffer[1024];
    size_t total_len = 0;
    while (fgets(buffer, sizeof(buffer), fp) != NULL) {
        size_t len = strlen(buffer);
        if (total_len + len < MAX_OUTPUT - 1) {
            strcat(output, buffer);
            total_len += len;
        } else {
            break;
        }
    }
    
    *status = pclose(fp);
    return output;
}

void run_syntax_check(const LanguageConfig* config, const char* script_path, ValidationResult* result) {
    char command[1024];
    command[0] = '\0';
    
    strcat(command, config->cmd);
    for (int i = 0; i < config->arg_count; i++) {
        strcat(command, " ");
        strcat(command, config->args[i]);
    }
    strcat(command, " ");
    strcat(command, script_path);
    
    int status;
    char* output = read_command_output(command, &status);
    
    if (status == -1) {
        add_error(result, "Failed to execute syntax check");
    } else if (WIFEXITED(status) && WEXITSTATUS(status) != 0) {
        if (strlen(output) > 0) {
            add_error(result, output);
        } else {
            add_error(result, "Syntax check failed");
        }
    }
    
    free(output);
}

void run_shellcheck(const char* script_path, ValidationResult* result) {
    char command[1024];
    snprintf(command, sizeof(command), "shellcheck -f gcc %s", script_path);
    
    int status;
    char* output = read_command_output(command, &status);
    
    if (status == -1) {
        add_warning(result, "shellcheck not found");
    } else if (strlen(output) > 0) {
        // Split by newlines and add each as a warning
        char* line = strtok(output, "\n");
        while (line != NULL && result->warning_count < MAX_WARNINGS - 1) {
            add_warning(result, line);
            line = strtok(NULL, "\n");
        }
    }
    
    free(output);
}

void run_pylint(const char* script_path, ValidationResult* result) {
    char command[1024];
    snprintf(command, sizeof(command), "pylint --output-format=parseable %s", script_path);
    
    int status;
    char* output = read_command_output(command, &status);
    
    if (status == -1) {
        add_warning(result, "pylint not found");
    } else if (strlen(output) > 0) {
        // Split by newlines and add each as a warning
        char* line = strtok(output, "\n");
        while (line != NULL && result->warning_count < MAX_WARNINGS - 1) {
            add_warning(result, line);
            line = strtok(NULL, "\n");
        }
    }
    
    free(output);
}

void validate_script(const LanguageConfig* config, const char* script_path, ValidationResult* result, int use_websearch) {
    // Check if file exists
    if (!file_exists(script_path)) {
        add_error(result, "File not found");
        return;
    }
    
    // Run syntax check
    run_syntax_check(config, script_path, result);
    
    // Run linter if available
    if (strcmp(config->linter, "shellcheck") == 0) {
        run_shellcheck(script_path, result);
    } else if (strcmp(config->linter, "pylint") == 0) {
        run_pylint(script_path, result);
    } else if (strlen(config->linter) > 0) {
        char warning[256];
        snprintf(warning, sizeof(warning), "Linter not installed: %s", config->linter);
        add_warning(result, warning);
    }
    
    // Set documentation URL if available and websearch is enabled
    if (use_websearch && strlen(config->doc_url) > 0) {
        strncpy(result->doc_url, config->doc_url, sizeof(result->doc_url) - 1);
        result->doc_url[sizeof(result->doc_url) - 1] = '\0';
    }
}

LanguageConfig* find_language_config(const char* language) {
    for (int i = 0; i < num_languages; i++) {
        if (strcmp(languages[i].language, language) == 0) {
            return &languages[i];
        }
    }
    return NULL;
}

void print_results(const char* language, const ValidationResult* result) {
    printf("Language: %s\n", language);
    printf("Valid: %s\n", result->valid ? "True" : "False");
    
    if (result->error_count > 0) {
        printf("Errors: %d\n", result->error_count);
        int print_count = result->error_count > 5 ? 5 : result->error_count;
        for (int i = 0; i < print_count; i++) {
            printf("  - %s\n", result->errors[i]);
        }
    }
    
    if (result->warning_count > 0) {
        printf("Warnings: %d\n", result->warning_count);
        int print_count = result->warning_count > 5 ? 5 : result->warning_count;
        for (int i = 0; i < print_count; i++) {
            printf("  - %s\n", result->warnings[i]);
        }
    }
    
    if (strlen(result->doc_url) > 0) {
        printf("Docs: %s\n", result->doc_url);
    }
}

int main(int argc, char* argv[]) {
    if (argc < 3) {
        fprintf(stderr, "Usage: %s <script> --lang <language> [--no-websearch]\n", argv[0]);
        return 1;
    }
    
    char* script_path = NULL;
    char* language = NULL;
    int use_websearch = 1;
    
    // Parse arguments
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--lang") == 0 && i + 1 < argc) {
            language = argv[++i];
        } else if (strcmp(argv[i], "--no-websearch") == 0) {
            use_websearch = 0;
        } else if (script_path == NULL) {
            script_path = argv[i];
        }
    }
    
    if (script_path == NULL || language == NULL) {
        fprintf(stderr, "Missing required arguments\n");
        return 1;
    }
    
    LanguageConfig* config = find_language_config(language);
    if (config == NULL) {
        fprintf(stderr, "Unsupported language: %s\n", language);
        return 1;
    }
    
    ValidationResult result;
    init_validation_result(&result);
    
    validate_script(config, script_path, &result, use_websearch);
    
    print_results(language, &result);
    
    int exit_code = result.valid ? 0 : 1;
    free_validation_result(&result);
    
    return exit_code;
}
