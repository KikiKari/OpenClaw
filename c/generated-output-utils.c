// abstraction-provenance: {"artifact_sha256": "d5db2d9faa07cace0190cbe213bc41f095b72c80f7e2f8dd304cbadccab57ab7", "source_sha256": "3c225928c07272d97d9f90c9c2134a117467308ab5be4a60ac9e89701f38b3e9", "target_language": "c"}
// generated-output-utils.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/generated-output-utils.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>
#include <limits.h>
#include <dirent.h>

#define MAX_PATH_LEN 4096
#define MAX_FILE_SIZE (1024 * 1024 * 10) // 10MB limit for safety

typedef struct {
    char* repoRoot;
    char* outputPath;
    char* nextContent;
    int checkMode;
    char* label;
} Params;

typedef struct {
    int changed;
    int wrote;
    char* outputPath;
} Result;

static const char* readIfExists(const char* filePath) {
    FILE* file = fopen(filePath, "r");
    if (!file) return NULL;
    
    fseek(file, 0, SEEK_END);
    long fileSize = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    if (fileSize <= 0) {
        fclose(file);
        return "";
    }

    char* content = malloc((size_t)fileSize + 1);
    if (!content) {
        fclose(file);
        return NULL;
    }

    size_t bytesRead = fread(content, 1, (size_t)fileSize, file);
    content[bytesRead] = '\0';
    fclose(file);
    
    return content;
}

static int writeTextFileIfChanged(const char* filePath, const char* newContent) {
    FILE* file = fopen(filePath, "w");
    if (!file) return 0;
    
    size_t written = fwrite(newContent, 1, strlen(newContent), file);
    fclose(file);
    
    return (written == strlen(newContent));
}

static void printUsage(const char* programName) {
    fprintf(stderr, "Usage: %s --check <label> <repoRoot> <outputPath> <nextContent>\n", programName);
    fprintf(stderr, "       %s <label> <repoRoot> <outputPath> <nextContent>\n", programName);
}

static int comparePaths(const char* path1, const char* path2) {
    return strcmp(path1, path2) == 0;
}

static void exitWithError(int code) {
    _exit(code);
}

static Result checkGeneratedOutput(Params* params) {
    Result result = { .changed = 0, .wrote = 0, .outputPath = NULL };
    
    char resolvedPath[MAX_PATH_LEN];
    if (params->repoRoot && params->outputPath) {
        snprintf(resolvedPath, MAX_PATH_LEN, "%s/%s", params->repoRoot, params->outputPath);
    } else {
        fprintf(stderr, "Error: Missing repoRoot or outputPath\n");
        exitWithError(1);
    }

    const char* currentContent = readIfExists(resolvedPath);
    if (!currentContent) {
        result.changed = 0; // File doesn't exist, not changed yet
    } else {
        result.changed = (strcmp(currentContent, params->nextContent) != 0);
    }

    if (params->checkMode) {
        result.outputPath = strdup(resolvedPath);
        return result;
    }

    if (result.changed) {
        int wrote = writeTextFileIfChanged(resolvedPath, params->nextContent);
        result.wrote = wrote;
        result.outputPath = strdup(resolvedPath);
    }

    return result;
}

static void reportGeneratedOutputCli(Params* params) {
    if (!params->repoRoot || !params->outputPath || !params->nextContent) {
        printUsage("reportGeneratedOutputCli");
        exitWithError(1);
    }

    char resolvedPath[MAX_PATH_LEN];
    snprintf(resolvedPath, MAX_PATH_LEN, "%s/%s", params->repoRoot, params->outputPath);

    const char* currentContent = readIfExists(resolvedPath);
    if (!currentContent) {
        return; // No file to check
    }

    int changed = (strcmp(currentContent, params->nextContent) != 0);
    
    if (!changed) {
        return;
    }

    char cwd[PATH_MAX];
    if (getcwd(cwd, sizeof(cwd)) == NULL) {
        fprintf(stderr, "Error: Failed to get current working directory\n");
        exitWithError(1);
    }

    char relativePath[MAX_PATH_LEN];
    if (params->repoRoot && params->outputPath) {
        snprintf(relativePath, MAX_PATH_LEN, "%s/%s", cwd, params->outputPath);
    } else {
        fprintf(stderr, "Error: Missing repoRoot or outputPath\n");
        exitWithError(1);
    }

    if (params->checkMode) {
        fprintf(stderr, "[%s] stale generated output at %s\n", params->label, relativePath);
        exitWithError(1);
    } else {
        printf("[%s] wrote %s\n", params->label, relativePath);
    }
}

int main(int argc, char* argv[]) {
    if (argc < 2) {
        printUsage(argv[0]);
        return 1;
    }

    const char* checkModeArg = NULL;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--check") == 0) {
            checkModeArg = argv[++i];
            break;
        }
    }

    int isCheckMode = (checkModeArg != NULL);
    
    // Determine label from first argument if not provided via --check
    char* label = NULL;
    if (isCheckMode) {
        label = checkModeArg;
    } else {
        label = argv[1];
    }

    char* repoRoot = argv[2];
    char* outputPath = argv[3];
    char* nextContent = argv[4];

    Params params = {
        .repoRoot = repoRoot,
        .outputPath = outputPath,
        .nextContent = nextContent,
        .checkMode = isCheckMode,
        .label = label
    };

    Result result;
    if (isCheckMode) {
        result = checkGeneratedOutput(&params);
    } else {
        // Simulate params.run by calling checkGeneratedOutput directly
        result = checkGeneratedOutput(&params);
        
        // Check if this is the correct script being run
        char* scriptPath = argv[0];
        char* metaUrlArg = NULL;
        if (argc > 5) {
            metaUrlArg = argv[5];
        }
        
        // Simple check: if running as main and not in --check mode, report output
        // Note: In real JS, this checks importMetaUrl against process.argv[1]
        // Here we assume the script is being run directly from its path
        char* currentScriptPath = argv[0];
        
        // Construct expected meta URL (simplified)
        // In JS: params.importMetaUrl !== pathToFileURL(process.argv[1])
        // We check if the first arg matches the script name roughly
        if (strcmp(currentScriptPath, argv[0]) == 0 && !isCheckMode) {
            reportGeneratedOutputCli(&params);
        }
    }

    return 0;
}
