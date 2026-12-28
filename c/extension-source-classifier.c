// abstraction-provenance: {"artifact_sha256": "b716ef9fcdfb5c83bcdfdaa7a3393eb69dfe5d657f2db33181b6df53706c9ff2", "source_sha256": "13d5446c5e30146c4173cad6e5ecff0482c7febec4cd8586ae04dff1eaf2417b", "target_language": "c"}
// extension-source-classifier.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/extension-source-classifier.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <stdbool.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    char *normalizedPath;
    bool isCodeFile;
    bool isRuntimeApiBarrel;
    bool isPublicApiBarrel;
    bool isTestLike;
    bool isInfraArtifact;
    bool isProductionSource;
} ExtensionSourceClassification;

static bool ends_with(const char *text, const char *suffix) {
    size_t textLength = strlen(text);
    size_t suffixLength = strlen(suffix);
    return textLength >= suffixLength &&
           memcmp(text + textLength - suffixLength, suffix, suffixLength) == 0;
}

static bool has_code_extension(const char *path) {
    static const char *const extensions[] = {
        ".ts", ".cts", ".mts", ".js", ".cjs", ".mjs", ".tsx", ".jsx"
    };

    for (size_t i = 0; i < sizeof extensions / sizeof extensions[0]; ++i) {
        if (ends_with(path, extensions[i])) {
            return true;
        }
    }
    return false;
}

static bool has_path_extension(const char *path, const char *basename) {
    static const char *const extensions[] = {
        ".ts", ".cts", ".mts", ".js", ".cjs", ".mjs", ".tsx", ".jsx"
    };

    size_t basenameLength = strlen(basename);
    for (size_t i = 0; i < sizeof extensions / sizeof extensions[0]; ++i) {
        size_t extensionLength = strlen(extensions[i]);
        if (ends_with(path, extensions[i]) &&
            strlen(path) >= basenameLength + extensionLength) {
            const char *name = path + strlen(path) - basenameLength - extensionLength;
            if ((name == path || name[-1] == '/') &&
                memcmp(name, basename, basenameLength) == 0) {
                return true;
            }
        }
    }
    return false;
}

static bool has_directory_segment(const char *path, const char *segment) {
    size_t segmentLength = strlen(segment);
    const char *part = path;

    while (*part != '\0') {
        const char *end = strchr(part, '/');
        size_t length = end != NULL ? (size_t)(end - part) : strlen(part);
        if (length == segmentLength && memcmp(part, segment, length) == 0) {
            return true;
        }
        if (end == NULL) {
            break;
        }
        part = end + 1;
    }
    return false;
}

static bool has_any_directory_segment(const char *path,
                                     const char *const *segments,
                                     size_t count) {
    for (size_t i = 0; i < count; ++i) {
        if (has_directory_segment(path, segments[i])) {
            return true;
        }
    }
    return false;
}

static bool has_test_like_filename(const char *path) {
    static const char *const extensions[] = {
        ".ts", ".cts", ".mts", ".js", ".cjs", ".mjs", ".tsx", ".jsx"
    };
    static const char *const endings[] = {
        "test-support", "test-helpers", "test-fixtures", "test-harness"
    };

    const char *basename = strrchr(path, '/');
    basename = basename != NULL ? basename + 1 : path;
    size_t basenameLength = strlen(basename);

    for (size_t i = 0; i < sizeof extensions / sizeof extensions[0]; ++i) {
        size_t extensionLength = strlen(extensions[i]);
        if (basenameLength < extensionLength ||
            !ends_with(basename, extensions[i])) {
            continue;
        }

        size_t stemLength = basenameLength - extensionLength;
        for (size_t j = 0; j < sizeof endings / sizeof endings[0]; ++j) {
            size_t endingLength = strlen(endings[j]);
            if (stemLength >= endingLength &&
                memcmp(basename + stemLength - endingLength,
                       endings[j], endingLength) == 0) {
                return true;
            }
        }
    }
    return false;
}

static bool has_test_shared_filename(const char *path) {
    static const char *const extensions[] = {
        ".ts", ".cts", ".mts", ".js", ".cjs", ".mjs", ".tsx", ".jsx"
    };

    const char *basename = strrchr(path, '/');
    basename = basename != NULL ? basename + 1 : path;
    size_t basenameLength = strlen(basename);

    for (size_t i = 0; i < sizeof extensions / sizeof extensions[0]; ++i) {
        size_t extensionLength = strlen(extensions[i]);
        if (basenameLength < extensionLength ||
            !ends_with(basename, extensions[i])) {
            continue;
        }

        size_t stemLength = basenameLength - extensionLength;
        for (size_t j = 0; j + 6 <= stemLength; ++j) {
            if (memcmp(basename + j, ".test-", 6) == 0) {
                return true;
            }
        }
    }
    return false;
}

static bool has_test_canary_filename(const char *path) {
    static const char *const extensions[] = {
        ".ts", ".cts", ".mts", ".js", ".cjs", ".mjs", ".tsx", ".jsx"
    };

    const char *basename = strrchr(path, '/');
    basename = basename != NULL ? basename + 1 : path;
    const char *canary = "__rootdir_boundary_canary__";
    size_t canaryLength = strlen(canary);
    size_t basenameLength = strlen(basename);

    for (size_t i = 0; i < sizeof extensions / sizeof extensions[0]; ++i) {
        size_t extensionLength = strlen(extensions[i]);
        if (basenameLength == canaryLength + extensionLength &&
            memcmp(basename, canary, canaryLength) == 0 &&
            memcmp(basename + canaryLength, extensions[i], extensionLength) == 0) {
            return true;
        }
    }
    return false;
}

static bool contains_any(const char *text, const char *const *needles,
                         size_t count) {
    for (size_t i = 0; i < count; ++i) {
        if (strstr(text, needles[i]) != NULL) {
            return true;
        }
    }
    return false;
}

char *normalizeExtensionSourcePath(const char *filePath) {
    if (filePath == NULL) {
        return NULL;
    }

    size_t length = strlen(filePath);
    char *normalized = (char *)malloc(length + 1);
    if (normalized == NULL) {
        return NULL;
    }

    for (size_t i = 0; i < length; ++i) {
        normalized[i] = filePath[i] == '\\' ? '/' : filePath[i];
    }
    normalized[length] = '\0';
    return normalized;
}

ExtensionSourceClassification classifyBundledExtensionSourcePath(
    const char *filePath) {
    static const char *const testSegments[] = {
        "__tests__", "fixtures", "test", "tests", "test-fixtures",
        "test-support", "test-utils"
    };
    static const char *const infraSegments[] = {
        "coverage", "dist", "node_modules"
    };
    static const char *const infraNames[] = {
        "test-harness", "test-support", "test-helpers", "test-fixtures"
    };

    ExtensionSourceClassification result = {0};
    result.normalizedPath = normalizeExtensionSourcePath(filePath);
    if (result.normalizedPath == NULL) {
        return result;
    }

    const char *path = result.normalizedPath;
    result.isCodeFile = has_code_extension(path) && !ends_with(path, ".d.ts");
    result.isRuntimeApiBarrel = has_path_extension(path, "runtime-api");
    result.isPublicApiBarrel = has_path_extension(path, "api");

    result.isTestLike =
        has_any_directory_segment(path, testSegments,
                                  sizeof testSegments / sizeof testSegments[0]) ||
        has_test_like_filename(path) ||
        has_test_shared_filename(path) ||
        has_test_canary_filename(path) ||
        strstr(path, ".test.") != NULL ||
        strstr(path, ".spec.") != NULL ||
        strstr(path, ".fixture.") != NULL ||
        ends_with(path, ".snap") ||
        contains_any(path, infraNames, sizeof infraNames / sizeof infraNames[0]);

    result.isInfraArtifact =
        has_any_directory_segment(path, infraSegments,
                                  sizeof infraSegments / sizeof infraSegments[0]);

    result.isProductionSource =
        result.isCodeFile &&
        !result.isRuntimeApiBarrel &&
        !result.isTestLike &&
        !result.isInfraArtifact;

    return result;
}

void freeExtensionSourceClassification(ExtensionSourceClassification *result) {
    if (result != NULL) {
        free(result->normalizedPath);
        result->normalizedPath = NULL;
    }
}
