// abstraction-provenance: {"artifact_sha256": "6134e32c9d685a489beaeea81a55d457b9f022a59240c097e40c6d322a46c0bf", "source_sha256": "44f04cb59342c4d1b0965cd87195e903f79fc80231b0f537dba10313bc29aa00", "target_language": "c"}
// source-file-scan-cache.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/source-file-scan-cache.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct {
    const char *repoRoot;
    const char *const *scanRoots;
    size_t scanRootCount;
    const char *const *scanExtensions;
    size_t scanExtensionCount;
    const char *const *ignoredDirNames;
    size_t ignoredDirNameCount;
} ScanParams;

typedef struct {
    char *filePath;
    char *relativeFile;
    char *content;
    size_t contentLength;
} SourceFileContent;

typedef struct {
    SourceFileContent *items;
    size_t count;
} SourceFileContents;

typedef struct CacheEntry {
    char *key;
    SourceFileContents *contents;
    struct CacheEntry *next;
} CacheEntry;

typedef struct {
    char **items;
    size_t count;
    size_t capacity;
} StringVector;

typedef struct {
    char *data;
    size_t length;
    size_t capacity;
} StringBuilder;

static CacheEntry *scanCache = NULL;

static char *duplicate_string(const char *value) {
    size_t length;
    char *copy;

    if (value == NULL) {
        value = "";
    }
    length = strlen(value);
    copy = (char *)malloc(length + 1);
    if (copy != NULL) {
        memcpy(copy, value, length + 1);
    }
    return copy;
}

static int string_vector_push(StringVector *vector, char *value) {
    char **items;
    size_t capacity;

    if (vector->count == vector->capacity) {
        capacity = vector->capacity == 0 ? 16 : vector->capacity * 2;
        items = (char **)realloc(vector->items, capacity * sizeof(char *));
        if (items == NULL) {
            return 0;
        }
        vector->items = items;
        vector->capacity = capacity;
    }
    vector->items[vector->count++] = value;
    return 1;
}

static void string_vector_free(StringVector *vector) {
    size_t i;
    for (i = 0; i < vector->count; ++i) {
        free(vector->items[i]);
    }
    free(vector->items);
    vector->items = NULL;
    vector->count = 0;
    vector->capacity = 0;
}

static int compare_strings(const void *left, const void *right) {
    const char *const *a = (const char *const *)left;
    const char *const *b = (const char *const *)right;
    return strcmp(*a, *b);
}

static int string_is_in_list(const char *value, const char *const *list, size_t count) {
    size_t i;
    for (i = 0; i < count; ++i) {
        if (strcmp(value, list[i] == NULL ? "" : list[i]) == 0) {
            return 1;
        }
    }
    return 0;
}

static void set_error(char **errorMessage, const char *operation, const char *path) {
    size_t needed;
    char *message;

    if (errorMessage == NULL) {
        return;
    }
    free(*errorMessage);
    *errorMessage = NULL;

    needed = strlen(operation) + strlen(path) + strlen(strerror(errno)) + 8;
    message = (char *)malloc(needed);
    if (message != NULL) {
        snprintf(message, needed, "%s '%s': %s", operation, path, strerror(errno));
        *errorMessage = message;
    }
}

static int string_builder_reserve(StringBuilder *builder, size_t extra) {
    size_t required = builder->length + extra + 1;
    size_t capacity;
    char *data;

    if (required <= builder->capacity) {
        return 1;
    }
    capacity = builder->capacity == 0 ? 128 : builder->capacity;
    while (capacity < required) {
        if (capacity > (size_t)-1 / 2) {
            return 0;
        }
        capacity *= 2;
    }
    data = (char *)realloc(builder->data, capacity);
    if (data == NULL) {
        return 0;
    }
    builder->data = data;
    builder->capacity = capacity;
    return 1;
}

static int string_builder_append_n(StringBuilder *builder, const char *text, size_t length) {
    if (!string_builder_reserve(builder, length)) {
        return 0;
    }
    memcpy(builder->data + builder->length, text, length);
    builder->length += length;
    builder->data[builder->length] = '\0';
    return 1;
}

static int string_builder_append(StringBuilder *builder, const char *text) {
    return string_builder_append_n(builder, text, strlen(text));
}

static int string_builder_append_field(StringBuilder *builder, const char *text) {
    char number[64];
    size_t length = strlen(text == NULL ? "" : text);
    int count = snprintf(number, sizeof(number), "%zu:", length);

    return count > 0 &&
           string_builder_append_n(builder, number, (size_t)count) &&
           string_builder_append_n(builder, text == NULL ? "" : text, length);
}

static char *make_cache_key(const ScanParams *params) {
    StringBuilder builder = {0};
    char number[64];
    char **extensions = NULL;
    char **ignored = NULL;
    size_t i;
    size_t uniqueCount;

    if (!string_builder_append_field(&builder, params->repoRoot == NULL ? "" : params->repoRoot)) {
        goto fail;
    }

    snprintf(number, sizeof(number), "%zu:", params->scanRootCount);
    if (!string_builder_append(&builder, number)) {
        goto fail;
    }
    for (i = 0; i < params->scanRootCount; ++i) {
        if (!string_builder_append_field(&builder, params->scanRoots[i])) {
            goto fail;
        }
    }

    if (params->scanExtensionCount > 0) {
        extensions = (char **)malloc(params->scanExtensionCount * sizeof(char *));
        if (extensions == NULL) {
            goto fail;
        }
        for (i = 0; i < params->scanExtensionCount; ++i) {
            extensions[i] = (char *)(params->scanExtensions[i] == NULL ? "" : params->scanExtensions[i]);
        }
        qsort(extensions, params->scanExtensionCount, sizeof(char *), compare_strings);
    }

    uniqueCount = 0;
    for (i = 0; i < params->scanExtensionCount; ++i) {
        if (i == 0 || strcmp(extensions[i], extensions[i - 1]) != 0) {
            ++uniqueCount;
        }
    }
    snprintf(number, sizeof(number), "%zu:", uniqueCount);
    if (!string_builder_append(&builder, number)) {
        goto fail;
    }
    for (i = 0; i < params->scanExtensionCount; ++i) {
        if (i == 0 || strcmp(extensions[i], extensions[i - 1]) != 0) {
            if (!string_builder_append_field(&builder, extensions[i])) {
                goto fail;
            }
        }
    }

    if (params->ignoredDirNameCount > 0) {
        ignored = (char **)malloc(params->ignoredDirNameCount * sizeof(char *));
        if (ignored == NULL) {
            goto fail;
        }
        for (i = 0; i < params->ignoredDirNameCount; ++i) {
            ignored[i] = (char *)(params->ignoredDirNames[i] == NULL ? "" : params->ignoredDirNames[i]);
        }
        qsort(ignored, params->ignoredDirNameCount, sizeof(char *), compare_strings);
    }

    uniqueCount = 0;
    for (i = 0; i < params->ignoredDirNameCount; ++i) {
        if (i == 0 || strcmp(ignored[i], ignored[i - 1]) != 0) {
            ++uniqueCount;
        }
    }
    snprintf(number, sizeof(number), "%zu:", uniqueCount);
    if (!string_builder_append(&builder, number)) {
        goto fail;
    }
    for (i = 0; i < params->ignoredDirNameCount; ++i) {
        if (i == 0 || strcmp(ignored[i], ignored[i - 1]) != 0) {
            if (!string_builder_append_field(&builder, ignored[i])) {
                goto fail;
            }
        }
    }

    free(extensions);
    free(ignored);
    return builder.data;

fail:
    free(extensions);
    free(ignored);
    free(builder.data);
    return NULL;
}

static char *normalize_path(const char *path) {
    int absolute = path[0] == '/';
    char *copy = duplicate_string(path);
    char **parts;
    size_t partCount = 0;
    size_t capacity;
    char *token;
    char *savePointer = NULL;
    StringBuilder result = {0};
    size_t i;

    if (copy == NULL) {
        return NULL;
    }
    capacity = strlen(path) + 1;
    parts = (char **)malloc(capacity * sizeof(char *));
    if (parts == NULL) {
        free(copy);
        return NULL;
    }

    token = strtok_r(copy, "/", &savePointer);
    while (token != NULL) {
        if (strcmp(token, ".") == 0 || token[0] == '\0') {
            /* Skip the current-directory component. */
        } else if (strcmp(token, "..") == 0) {
            if (partCount > 0 && strcmp(parts[partCount - 1], "..") != 0) {
                --partCount;
            } else if (!absolute) {
                parts[partCount++] = token;
            }
        } else {
            parts[partCount++] = token;
        }
        token = strtok_r(NULL, "/", &savePointer);
    }

    if (absolute && !string_builder_append(&result, "/")) {
        goto fail;
    }
    for (i = 0; i < partCount; ++i) {
        if (result.length > 0 && result.data[result.length - 1] != '/') {
            if (!string_builder_append(&result, "/")) {
                goto fail;
            }
        }
        if (!string_builder_append(&result, parts[i])) {
            goto fail;
        }
    }
    if (result.data == NULL) {
        result.data = duplicate_string(absolute ? "/" : ".");
    }
    free(parts);
    free(copy);
    return result.data;

fail:
    free(result.data);
    free(parts);
    free(copy);
    return NULL;
}

static char *join_path(const char *left, const char *right) {
    StringBuilder builder = {0};
    char *joined;
    char *normalized;

    if (left != NULL && left[0] != '\0') {
        if (!string_builder_append(&builder, left)) {
            return NULL;
        }
    }
    if (builder.length > 0 && builder.data[builder.length - 1] != '/') {
        if (!string_builder_append(&builder, "/")) {
            free(builder.data);
            return NULL;
        }
    }
    if (!string_builder_append(&builder, right == NULL ? "" : right)) {
        free(builder.data);
        return NULL;
    }
    joined = builder.data == NULL ? duplicate_string(".") : builder.data;
    normalized = normalize_path(joined);
    free(joined);
    return normalized;
}

static char *absolute_normalized_path(const char *path) {
    char cwd[PATH_MAX];
    char *combined;
    char *normalized;

    if (path[0] == '/') {
        return normalize_path(path);
    }
    if (getcwd(cwd, sizeof(cwd)) == NULL) {
        return NULL;
    }
    combined = join_path(cwd, path);
    if (combined == NULL) {
        return NULL;
    }
    normalized = normalize_path(combined);
    free(combined);
    return normalized;
}

static char *relative_path(const char *repoRoot, const char *filePath) {
    char *rootAbsolute = absolute_normalized_path(repoRoot == NULL ? "" : repoRoot);
    char *fileAbsolute = absolute_normalized_path(filePath);
    char *rootCopy = NULL;
    char *fileCopy = NULL;
    char **rootParts = NULL;
    char **fileParts = NULL;
    size_t rootCount = 0;
    size_t fileCount = 0;
    size_t common = 0;
    size_t capacity;
    char *token;
    char *savePointer = NULL;
    StringBuilder result = {0};
    size_t i;

    if (rootAbsolute == NULL || fileAbsolute == NULL) {
        free(rootAbsolute);
        free(fileAbsolute);
        return NULL;
    }

    rootCopy = duplicate_string(rootAbsolute);
    fileCopy = duplicate_string(fileAbsolute);
    capacity = strlen(rootAbsolute) + strlen(fileAbsolute) + 2;
    rootParts = (char **)malloc(capacity * sizeof(char *));
    fileParts = (char **)malloc(capacity * sizeof(char *));
    if (rootCopy == NULL || fileCopy == NULL || rootParts == NULL || fileParts == NULL) {
        goto fail;
    }

    token = strtok_r(rootCopy, "/", &savePointer);
    while (token != NULL) {
        rootParts[rootCount++] = token;
        token = strtok_r(NULL, "/", &savePointer);
    }
    savePointer = NULL;
    token = strtok_r(fileCopy, "/", &savePointer);
    while (token != NULL) {
        fileParts[fileCount++] = token;
        token = strtok_r(NULL, "/", &savePointer);
    }

    while (common < rootCount && common < fileCount &&
           strcmp(rootParts[common], fileParts[common]) == 0) {
        ++common;
    }
    for (i = common; i < rootCount; ++i) {
        if (result.length > 0 && !string_builder_append(&result, "/")) {
            goto fail;
        }
        if (!string_builder_append(&result, "..")) {
            goto fail;
        }
    }
    for (i = common; i < fileCount; ++i) {
        if (result.length > 0 && !string_builder_append(&result, "/")) {
            goto fail;
        }
        if (!string_builder_append(&result, fileParts[i])) {
            goto fail;
        }
    }
    if (result.data == NULL) {
        result.data = duplicate_string("");
    }

    free(rootAbsolute);
    free(fileAbsolute);
    free(rootCopy);
    free(fileCopy);
    free(rootParts);
    free(fileParts);
    return result.data;

fail:
    free(rootAbsolute);
    free(fileAbsolute);
    free(rootCopy);
    free(fileCopy);
    free(rootParts);
    free(fileParts);
    free(result.data);
    return NULL;
}

static char *file_extension(const char *name) {
    const char *base = strrchr(name, '/');
    const char *dot;
    if (base != NULL) {
        ++base;
    } else {
        base = name;
    }
    dot = strrchr(base, '.');
    if (dot == NULL || dot == base) {
        return duplicate_string("");
    }
    return duplicate_string(dot);
}

static int has_scan_extension(const ScanParams *params, const char *name) {
    char *extension = file_extension(name);
    int found;
    if (extension == NULL) {
        return 0;
    }
    found = string_is_in_list(extension, params->scanExtensions, params->scanExtensionCount);
    free(extension);
    return found;
}

static int compare_content_relative(const void *left, const void *right) {
    const SourceFileContent *a = (const SourceFileContent *)left;
    const SourceFileContent *b = (const SourceFileContent *)right;
    return strcmp(a->relativeFile, b->relativeFile);
}

static int collect_file_path(StringVector *files, const char *path) {
    char *copy = duplicate_string(path);
    if (copy == NULL || !string_vector_push(files, copy)) {
        free(copy);
        return 0;
    }
    return 1;
}

static int walk_files(const ScanParams *params, const char *rootDir,
                      StringVector *files, char **errorMessage) {
    DIR *directory;
    struct dirent *entry;
    StringVector names = {0};
    size_t i;
    int savedError;

    directory = opendir(rootDir);
    if (directory == NULL) {
        if (errno == ENOENT) {
            return 1;
        }
        set_error(errorMessage, "readdir", rootDir);
        return 0;
    }

    errno = 0;
    while ((entry = readdir(directory)) != NULL) {
        char *name;
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }
        name = duplicate_string(entry->d_name);
        if (name == NULL || !string_vector_push(&names, name)) {
            free(name);
            closedir(directory);
            string_vector_free(&names);
            errno = ENOMEM;
            set_error(errorMessage, "readdir", rootDir);
            return 0;
        }
    }
    savedError = errno;
    closedir(directory);
    if (savedError != 0) {
        errno = savedError;
        string_vector_free(&names);
        set_error(errorMessage, "readdir", rootDir);
        return 0;
    }

    qsort(names.items, names.count, sizeof(char *), compare_strings);
    for (i = 0; i < names.count; ++i) {
        char *entryPath = join_path(rootDir, names.items[i]);
        struct stat info;

        if (entryPath == NULL) {
            string_vector_free(&names);
            errno = ENOMEM;
            set_error(errorMessage, "path allocation failed for", rootDir);
            return 0;
        }
        if (lstat(entryPath, &info) != 0) {
            set_error(errorMessage, "stat", entryPath);
            free(entryPath);
            string_vector_free(&names);
            return 0;
        }

        if (S_ISDIR(info.st_mode)) {
            if (!string_is_in_list(names.items[i], params->ignoredDirNames,
                                   params->ignoredDirNameCount)) {
                if (!walk_files(params, entryPath, files, errorMessage)) {
                    free(entryPath);
                    string_vector_free(&names);
                    return 0;
                }
            }
        } else if (S_ISREG(info.st_mode) && has_scan_extension(params, names.items[i])) {
            if (!collect_file_path(files, entryPath)) {
                free(entryPath);
                string_vector_free(&names);
                errno = ENOMEM;
                set_error(errorMessage, "file list allocation failed for", rootDir);
                return 0;
            }
        }
        free(entryPath);
    }

    string_vector_free(&names);
    return 1;
}

static char *read_utf8_file(const char *path, size_t *outputLength, char **errorMessage) {
    FILE *file = fopen(path, "rb");
    unsigned char *bytes = NULL;
    char *output = NULL;
    size_t length = 0;
    size_t capacity = 0;
    size_t readCount;
    int c;

    if (file == NULL) {
        set_error(errorMessage, "read", path);
        return NULL;
    }
    while ((c = fgetc(file)) != EOF) {
        if (length == capacity) {
            size_t newCapacity = capacity == 0 ? 4096 : capacity * 2;
            unsigned char *newBytes = (unsigned char *)realloc(bytes, newCapacity);
            if (newBytes == NULL) {
                free(bytes);
                fclose(file);
                errno = ENOMEM;
                set_error(errorMessage, "read", path);
                return NULL;
            }
            bytes = newBytes;
            capacity = newCapacity;
        }
        bytes[length++] = (unsigned char)c;
    }
    if (ferror(file)) {
        set_error(errorMessage, "read", path);
        free(bytes);
        fclose(file);
        return NULL;
    }
    fclose(file);

    output = (char *)malloc(length * 3 + 1);
    if (output == NULL) {
        free(bytes);
        errno = ENOMEM;
        set_error(errorMessage, "read", path);
        return NULL;
    }

    readCount = 0;
    *outputLength = 0;
    while (readCount < length) {
        unsigned char first = bytes[readCount];
        size_t sequenceLength = 0;
        size_t j;
        int valid = 1;

        if (first < 0x80) {
            sequenceLength = 1;
        } else if (first >= 0xC2 && first <= 0xDF) {
            sequenceLength = 2;
        } else if (first >= 0xE0 && first <= 0xEF) {
            sequenceLength = 3;
        } else if (first >= 0xF0 && first <= 0xF4) {
            sequenceLength = 4;
        }

        if (sequenceLength == 0 || readCount + sequenceLength > length) {
            valid = 0;
        } else if (sequenceLength > 1) {
            for (j = 1; j < sequenceLength; ++j) {
                if ((bytes[readCount + j] & 0xC0) != 0x80) {
                    valid = 0;
                    break;
                }
            }
            if (valid && sequenceLength == 3 &&
                ((first == 0xE0 && bytes[readCount + 1] < 0xA0) ||
                 (first == 0xED && bytes[readCount + 1] >= 0xA0))) {
                valid = 0;
            }
            if (valid && sequenceLength == 4 &&
                ((first == 0xF0 && bytes[readCount + 1] < 0x90) ||
                 (first == 0xF4 && bytes[readCount + 1] >= 0x90))) {
                valid = 0;
            }
        }

        if (valid) {
            memcpy(output + *outputLength, bytes + readCount, sequenceLength);
            *outputLength += sequenceLength;
            readCount += sequenceLength;
        } else {
            output[(*outputLength)++] = (char)0xEF;
            output[(*outputLength)++] = (char)0xBF;
            output[(*outputLength)++] = (char)0xBD;
            ++readCount;
        }
    }
    output[*outputLength] = '\0';
    free(bytes);
    return output;
}

static void free_contents(SourceFileContents *contents) {
    size_t i;
    if (contents == NULL) {
        return;
    }
    for (i = 0; i < contents->count; ++i) {
        free(contents->items[i].filePath);
        free(contents->items[i].relativeFile);
        free(contents->items[i].content);
    }
    free(contents->items);
    free(contents);
}

const SourceFileContents *collect_source_file_contents(const ScanParams *params,
                                                        char **errorMessage) {
    char *key;
    CacheEntry *cached;
    StringVector files = {0};
    SourceFileContents *contents;
    size_t i;

    if (errorMessage != NULL) {
        free(*errorMessage);
        *errorMessage = NULL;
    }
    if (params == NULL) {
        errno = EINVAL;
        set_error(errorMessage, "invalid argument", "params");
        return NULL;
    }

    key = make_cache_key(params);
    if (key == NULL) {
        errno = ENOMEM;
        set_error(errorMessage, "cache key allocation failed for", "params");
        return NULL;
    }
    for (cached = scanCache; cached != NULL; cached = cached->next) {
        if (strcmp(cached->key, key) == 0) {
            free(key);
            return cached->contents;
        }
    }

    for (i = 0; i < params->scanRootCount; ++i) {
        char *rootPath = join_path(params->repoRoot == NULL ? "" : params->repoRoot,
                                   params->scanRoots[i]);
        if (rootPath == NULL) {
            errno = ENOMEM;
            set_error(errorMessage, "path allocation failed for", "scan root");
            string_vector_free(&files);
            free(key);
            return NULL;
        }
        if (!walk_files(params, rootPath, &files, errorMessage)) {
            free(rootPath);
            string_vector_free(&files);
            free(key);
            return NULL;
        }
        free(rootPath);
    }

    contents = (SourceFileContents *)calloc(1, sizeof(SourceFileContents));
    if (contents == NULL) {
        errno = ENOMEM;
        set_error(errorMessage, "allocation failed for", "file contents");
        string_vector_free(&files);
        free(key);
        return NULL;
    }
    if (files.count > 0) {
        contents->items = (SourceFileContent *)calloc(files.count, sizeof(SourceFileContent));
        if (contents->items == NULL) {
            errno = ENOMEM;
            set_error(errorMessage, "allocation failed for", "file contents");
            free_contents(contents);
            string_vector_free(&files);
            free(key);
            return NULL;
        }
    }
    contents->count = files.count;

    for (i = 0; i < files.count; ++i) {
        contents->items[i].filePath = files.items[i];
        files.items[i] = NULL;
        contents->items[i].relativeFile =
            relative_path(params->repoRoot == NULL ? "" : params->repoRoot,
                          contents->items[i].filePath);
        if (contents->items[i].relativeFile == NULL) {
            errno = ENOMEM;
            set_error(errorMessage, "path allocation failed for",
                      contents->items[i].filePath);
            free_contents(contents);
            string_vector_free(&files);
            free(key);
            return NULL;
        }
        contents->items[i].content =
            read_utf8_file(contents->items[i].filePath,
                           &contents->items[i].contentLength, errorMessage);
        if (contents->items[i].content == NULL) {
            free_contents(contents);
            string_vector_free(&files);
            free(key);
            return NULL;
        }
    }
    string_vector_free(&files);

    qsort(contents->items, contents->count, sizeof(SourceFileContent),
          compare_content_relative);

    cached = (CacheEntry *)malloc(sizeof(CacheEntry));
    if (cached == NULL) {
        errno = ENOMEM;
        set_error(errorMessage, "cache allocation failed for", "file contents");
        free_contents(contents);
        free(key);
        return NULL;
    }
    cached->key = key;
    cached->contents = contents;
    cached->next = scanCache;
    scanCache = cached;
    return contents;
}

void clear_source_file_scan_cache(void) {
    CacheEntry *entry = scanCache;
    while (entry != NULL) {
        CacheEntry *next = entry->next;
        free(entry->key);
        free_contents(entry->contents);
        free(entry);
        entry = next;
    }
    scanCache = NULL;
}
