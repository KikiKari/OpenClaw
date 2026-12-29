// abstraction-provenance: {"artifact_sha256": "a73d09eba103f10da96e438a29c37838c7fab44a5870b2f01bddb6d5bdc65577", "source_sha256": "dc65d4759ce1efe8d0c6f037b64d65c1aa1f73b83a3cd928ceebdaf24ed53da6", "target_language": "c"}
// stage-bundled-plugin-runtime.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/stage-bundled-plugin-runtime.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#define _POSIX_C_SOURCE 200809L

#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>
#include <fcntl.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static void fail(const char *operation, const char *path) {
    fprintf(stderr, "%s: %s: %s\n", operation, path ? path : "", strerror(errno));
    exit(EXIT_FAILURE);
}

static char *duplicate(const char *s) {
    char *copy = strdup(s);
    if (!copy) {
        fail("strdup", NULL);
    }
    return copy;
}

static char *join_path(const char *a, const char *b) {
    size_t alen = strlen(a);
    size_t blen = strlen(b);
    int add_separator = alen > 0 && a[alen - 1] != '/';
    char *result = malloc(alen + (size_t)add_separator + blen + 1);
    if (!result) {
        fail("malloc", NULL);
    }
    memcpy(result, a, alen);
    if (add_separator) {
        result[alen++] = '/';
    }
    memcpy(result + alen, b, blen + 1);
    return result;
}

static char *path_dirname(const char *path) {
    char *copy = duplicate(path);
    size_t len = strlen(copy);

    while (len > 1 && copy[len - 1] == '/') {
        copy[--len] = '\0';
    }

    char *slash = strrchr(copy, '/');
    if (!slash) {
        free(copy);
        return duplicate(".");
    }
    if (slash == copy) {
        copy[1] = '\0';
        return copy;
    }
    *slash = '\0';
    return copy;
}

static char *absolute_normalized(const char *path) {
    char cwd[PATH_MAX];
    char *absolute;

    if (path[0] == '/') {
        absolute = duplicate(path);
    } else {
        if (!getcwd(cwd, sizeof(cwd))) {
            fail("getcwd", NULL);
        }
        char *joined = join_path(cwd, path);
        absolute = joined;
    }

    size_t len = strlen(absolute);
    char **parts = calloc(len + 1, sizeof(char *));
    if (!parts) {
        fail("calloc", NULL);
    }

    size_t count = 0;
    char *cursor = absolute;
    while (*cursor) {
        while (*cursor == '/') {
            cursor++;
        }
        if (!*cursor) {
            break;
        }
        char *start = cursor;
        while (*cursor && *cursor != '/') {
            cursor++;
        }
        size_t part_len = (size_t)(cursor - start);
        if (part_len == 1 && start[0] == '.') {
            continue;
        }
        if (part_len == 2 && start[0] == '.' && start[1] == '.') {
            if (count > 0) {
                count--;
            }
            continue;
        }
        parts[count++] = start;
        if (*cursor) {
            *cursor++ = '\0';
        }
    }

    size_t out_len = 1;
    for (size_t i = 0; i < count; i++) {
        out_len += strlen(parts[i]) + 1;
    }

    char *result = malloc(out_len + 1);
    if (!result) {
        fail("malloc", NULL);
    }
    size_t offset = 0;
    result[offset++] = '/';
    for (size_t i = 0; i < count; i++) {
        size_t part_len = strlen(parts[i]);
        memcpy(result + offset, parts[i], part_len);
        offset += part_len;
        if (i + 1 < count) {
            result[offset++] = '/';
        }
    }
    result[offset] = '\0';

    free(parts);
    free(absolute);
    return result;
}

static char *relative_target(const char *source, const char *target) {
    char *normalized_source = absolute_normalized(source);
    char *target_parent = path_dirname(target);
    char *normalized_parent = absolute_normalized(target_parent);
    free(target_parent);

    char *source_copy = duplicate(normalized_source);
    char *parent_copy = duplicate(normalized_parent);
    char **source_parts = calloc(strlen(source_copy) + 1, sizeof(char *));
    char **parent_parts = calloc(strlen(parent_copy) + 1, sizeof(char *));
    if (!source_parts || !parent_parts) {
        fail("calloc", NULL);
    }

    size_t source_count = 0;
    size_t parent_count = 0;
    char *saveptr = NULL;
    for (char *part = strtok_r(source_copy, "/", &saveptr); part; part = strtok_r(NULL, "/", &saveptr)) {
        source_parts[source_count++] = part;
    }
    saveptr = NULL;
    for (char *part = strtok_r(parent_copy, "/", &saveptr); part; part = strtok_r(NULL, "/", &saveptr)) {
        parent_parts[parent_count++] = part;
    }

    size_t common = 0;
    while (common < source_count && common < parent_count &&
           strcmp(source_parts[common], parent_parts[common]) == 0) {
        common++;
    }

    size_t out_len = 1;
    for (size_t i = common; i < parent_count; i++) {
        out_len += 3;
    }
    for (size_t i = common; i < source_count; i++) {
        out_len += strlen(source_parts[i]) + 1;
    }

    char *result = malloc(out_len + 1);
    if (!result) {
        fail("malloc", NULL);
    }
    size_t offset = 0;
    for (size_t i = common; i < parent_count; i++) {
        if (offset) {
            result[offset++] = '/';
        }
        result[offset++] = '.';
        result[offset++] = '.';
    }
    for (size_t i = common; i < source_count; i++) {
        if (offset) {
            result[offset++] = '/';
        }
        size_t part_len = strlen(source_parts[i]);
        memcpy(result + offset, source_parts[i], part_len);
        offset += part_len;
    }
    if (!offset) {
        result[offset++] = '.';
    }
    result[offset] = '\0';

    free(source_parts);
    free(parent_parts);
    free(source_copy);
    free(parent_copy);
    free(normalized_source);
    free(normalized_parent);
    return result;
}

static void remove_path_if_exists(const char *path) {
    struct stat st;
    if (lstat(path, &st) < 0) {
        if (errno == ENOENT || errno == ENOTDIR) {
            return;
        }
        fail("lstat", path);
    }

    if (S_ISDIR(st.st_mode)) {
        DIR *dir = opendir(path);
        if (!dir) {
            fail("opendir", path);
        }
        struct dirent *entry;
        while ((entry = readdir(dir)) != NULL) {
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
                continue;
            }
            char *child = join_path(path, entry->d_name);
            remove_path_if_exists(child);
            free(child);
        }
        if (closedir(dir) < 0) {
            fail("closedir", path);
        }
        if (rmdir(path) < 0) {
            fail("rmdir", path);
        }
    } else if (unlink(path) < 0) {
        fail("unlink", path);
    }
}

static void mkdir_recursive(const char *path) {
    char *copy = duplicate(path);
    size_t len = strlen(copy);

    for (size_t i = 1; i <= len; i++) {
        if (copy[i] == '/' || copy[i] == '\0') {
            char saved = copy[i];
            copy[i] = '\0';
            if (copy[0] && mkdir(copy, 0777) < 0 && errno != EEXIST) {
                fail("mkdir", copy);
            }
            if (saved == '\0') {
                break;
            }
            copy[i] = saved;
        }
    }

    free(copy);
}

static void copy_file(const char *source, const char *target) {
    int input = open(source, O_RDONLY);
    if (input < 0) {
        fail("open", source);
    }
    int output = open(target, O_WRONLY | O_CREAT | O_TRUNC, 0666);
    if (output < 0) {
        close(input);
        fail("open", target);
    }

    char buffer[65536];
    for (;;) {
        ssize_t count = read(input, buffer, sizeof(buffer));
        if (count < 0) {
            close(input);
            close(output);
            fail("read", source);
        }
        if (count == 0) {
            break;
        }
        ssize_t written = 0;
        while (written < count) {
            ssize_t n = write(output, buffer + written, (size_t)(count - written));
            if (n < 0) {
                close(input);
                close(output);
                fail("write", target);
            }
            written += n;
        }
    }

    if (close(input) < 0) {
        fail("close", source);
    }
    if (close(output) < 0) {
        fail("close", target);
    }
}

static void copy_path_recursive(const char *source, const char *target) {
    struct stat st;
    if (stat(source, &st) < 0) {
        fail("stat", source);
    }

    if (S_ISDIR(st.st_mode)) {
        mkdir_recursive(target);
        DIR *dir = opendir(source);
        if (!dir) {
            fail("opendir", source);
        }
        struct dirent *entry;
        while ((entry = readdir(dir)) != NULL) {
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
                continue;
            }
            char *source_child = join_path(source, entry->d_name);
            char *target_child = join_path(target, entry->d_name);
            copy_path_recursive(source_child, target_child);
            free(source_child);
            free(target_child);
        }
        if (closedir(dir) < 0) {
            fail("closedir", source);
        }
    } else {
        char *parent = path_dirname(target);
        mkdir_recursive(parent);
        free(parent);
        copy_file(source, target);
    }
}

static int should_fallback_to_copy(int error_number) {
#ifdef _WIN32
    return error_number == EPERM || error_number == EINVAL;
#else
    (void)error_number;
    return 0;
#endif
}

static void copy_path_fallback(const char *source, const char *target) {
    remove_path_if_exists(target);
    char *parent = path_dirname(target);
    mkdir_recursive(parent);
    free(parent);
    copy_path_recursive(source, target);
}

static char *read_link_value(const char *path) {
    size_t size = 256;
    for (;;) {
        char *buffer = malloc(size + 1);
        if (!buffer) {
            fail("malloc", NULL);
        }
        ssize_t count = readlink(path, buffer, size);
        if (count < 0) {
            free(buffer);
            fail("readlink", path);
        }
        if ((size_t)count < size) {
            buffer[count] = '\0';
            return buffer;
        }
        free(buffer);
        size *= 2;
    }
}

static void ensure_symlink(const char *target_value, const char *target_path,
                           const char *fallback_source_path) {
    if (symlink(target_value, target_path) == 0) {
        return;
    }

    int first_error = errno;
    if (fallback_source_path && should_fallback_to_copy(first_error)) {
        copy_path_fallback(fallback_source_path, target_path);
        return;
    }
    if (first_error != EEXIST) {
        errno = first_error;
        fail("symlink", target_path);
    }

    struct stat st;
    if (lstat(target_path, &st) == 0 && S_ISLNK(st.st_mode)) {
        char *existing = read_link_value(target_path);
        int matches = strcmp(existing, target_value) == 0;
        free(existing);
        if (matches) {
            return;
        }
    }

    remove_path_if_exists(target_path);
    if (symlink(target_value, target_path) == 0) {
        return;
    }

    int second_error = errno;
    if (fallback_source_path && should_fallback_to_copy(second_error)) {
        copy_path_fallback(fallback_source_path, target_path);
        return;
    }
    errno = second_error;
    fail("symlink", target_path);
}

static int has_suffix(const char *text, const char *suffix) {
    size_t text_len = strlen(text);
    size_t suffix_len = strlen(suffix);
    return text_len >= suffix_len &&
           strcmp(text + text_len - suffix_len, suffix) == 0;
}

static int should_copy_runtime_file(const char *source_path) {
    char *normalized = duplicate(source_path);
    for (char *p = normalized; *p; p++) {
        if (*p == '\\') {
            *p = '/';
        }
    }

    int result =
        has_suffix(normalized, "/package.json") ||
        has_suffix(normalized, "/openclaw.plugin.json") ||
        has_suffix(normalized, "/.codex-plugin/plugin.json") ||
        has_suffix(normalized, "/.claude-plugin/plugin.json") ||
        has_suffix(normalized, "/.cursor-plugin/plugin.json") ||
        has_suffix(normalized, "/SKILL.md");

    free(normalized);
    return result;
}

static void write_json_string(FILE *file, const char *value) {
    fputc('"', file);
    for (const unsigned char *p = (const unsigned char *)value; *p; p++) {
        switch (*p) {
            case '"':
                fputs("\\\"", file);
                break;
            case '\\':
                fputs("\\\\", file);
                break;
            case '\b':
                fputs("\\b", file);
                break;
            case '\f':
                fputs("\\f", file);
                break;
            case '\n':
                fputs("\\n", file);
                break;
            case '\r':
                fputs("\\r", file);
                break;
            case '\t':
                fputs("\\t", file);
                break;
            default:
                if (*p < 0x20) {
                    fprintf(file, "\\u%04x", (unsigned int)*p);
                } else {
                    fputc(*p, file);
                }
                break;
        }
    }
    fputc('"', file);
}

static void write_runtime_module_wrapper(const char *source_path, const char *target_path) {
    char *specifier = relative_target(source_path, target_path);
    for (char *p = specifier; *p; p++) {
        if (*p == '\\') {
            *p = '/';
        }
    }

    char *normalized;
    if (specifier[0] == '.') {
        normalized = duplicate(specifier);
    } else {
        normalized = join_path(".", specifier);
    }

    FILE *file = fopen(target_path, "wb");
    if (!file) {
        fail("fopen", target_path);
    }

    fputs("export * from ", file);
    write_json_string(file, normalized);
    fputs(";\nimport * as module from ", file);
    write_json_string(file, normalized);
    fputs(";\nexport default module.default;\n\n", file);

    if (fclose(file) != 0) {
        fail("fclose", target_path);
    }

    free(specifier);
    free(normalized);
}

static void stage_plugin_runtime_overlay(const char *source_dir, const char *target_dir) {
    mkdir_recursive(target_dir);

    DIR *dir = opendir(source_dir);
    if (!dir) {
        fail("opendir", source_dir);
    }

    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0 ||
            strcmp(entry->d_name, "node_modules") == 0) {
            continue;
        }

        char *source_path = join_path(source_dir, entry->d_name);
        char *target_path = join_path(target_dir, entry->d_name);
        struct stat st;

        if (lstat(source_path, &st) < 0) {
            fail("lstat", source_path);
        }

        if (S_ISDIR(st.st_mode)) {
            stage_plugin_runtime_overlay(source_path, target_path);
        } else if (S_ISLNK(st.st_mode)) {
            char *link_value = read_link_value(source_path);
            ensure_symlink(link_value, target_path, source_path);
            free(link_value);
        } else if (S_ISREG(st.st_mode)) {
            size_t len = strlen(source_path);
            if (len >= 3 && strcmp(source_path + len - 3, ".js") == 0) {
                write_runtime_module_wrapper(source_path, target_path);
            } else if (should_copy_runtime_file(source_path)) {
                copy_file(source_path, target_path);
            } else {
                char *target_value = relative_target(source_path, target_path);
                ensure_symlink(target_value, target_path, source_path);
                free(target_value);
            }
        }

        free(source_path);
        free(target_path);
    }

    if (closedir(dir) < 0) {
        fail("closedir", source_dir);
    }
}

static void link_plugin_node_modules(const char *runtime_plugin_dir,
                                     const char *source_node_modules_dir) {
    char *runtime_node_modules_dir = join_path(runtime_plugin_dir, "node_modules");
    remove_path_if_exists(runtime_node_modules_dir);

    struct stat st;
    if (lstat(source_node_modules_dir, &st) < 0) {
        if (errno == ENOENT || errno == ENOTDIR) {
            free(runtime_node_modules_dir);
            return;
        }
        fail("lstat", source_node_modules_dir);
    }

    ensure_symlink(source_node_modules_dir, runtime_node_modules_dir,
                   source_node_modules_dir);
    free(runtime_node_modules_dir);
}

static void stage_bundled_plugin_runtime(void) {
    char cwd[PATH_MAX];
    if (!getcwd(cwd, sizeof(cwd))) {
        fail("getcwd", NULL);
    }

    char *dist_root = join_path(cwd, "dist");
    char *runtime_root = join_path(cwd, "dist-runtime");
    char *dist_extensions_root = join_path(dist_root, "extensions");
    char *runtime_extensions_root = join_path(runtime_root, "extensions");

    struct stat st;
    if (lstat(dist_extensions_root, &st) < 0) {
        if (errno == ENOENT || errno == ENOTDIR) {
            remove_path_if_exists(runtime_root);
            free(dist_root);
            free(runtime_root);
            free(dist_extensions_root);
            free(runtime_extensions_root);
            return;
        }
        fail("lstat", dist_extensions_root);
    }

    remove_path_if_exists(runtime_root);
    mkdir_recursive(runtime_extensions_root);

    DIR *dir = opendir(dist_extensions_root);
    if (!dir) {
        fail("opendir", dist_extensions_root);
    }

    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }

        char *dist_plugin_dir = join_path(dist_extensions_root, entry->d_name);
        if (lstat(dist_plugin_dir, &st) < 0) {
            fail("lstat", dist_plugin_dir);
        }
        if (!S_ISDIR(st.st_mode)) {
            free(dist_plugin_dir);
            continue;
        }

        char *runtime_plugin_dir = join_path(runtime_extensions_root, entry->d_name);
        char *dist_node_modules_dir = join_path(dist_plugin_dir, "node_modules");

        stage_plugin_runtime_overlay(dist_plugin_dir, runtime_plugin_dir);
        link_plugin_node_modules(runtime_plugin_dir, dist_node_modules_dir);

        free(dist_plugin_dir);
        free(runtime_plugin_dir);
        free(dist_node_modules_dir);
    }

    if (closedir(dir) < 0) {
        fail("closedir", dist_extensions_root);
    }

    free(dist_root);
    free(runtime_root);
    free(dist_extensions_root);
    free(runtime_extensions_root);
}

int main(void) {
    stage_bundled_plugin_runtime();
    return EXIT_SUCCESS;
}
