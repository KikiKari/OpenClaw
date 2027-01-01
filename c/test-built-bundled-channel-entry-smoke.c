// abstraction-provenance: {"artifact_sha256": "dbf3f443d981121affbe60c823c986dea736610794bc8f3f855474c70fbfc332", "source_sha256": "cd0bfcd0719418f4f0877e7488a8136ca9e8ba296aaaf669b43c7da1dca0f581", "target_language": "c"}
// test-built-bundled-channel-entry-smoke.mjs — portiert nach c
// Quelle: javascript, Manager: test-built-bundled-channel-entry-smoke.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

typedef enum {
    JSON_OBJECT,
    JSON_ARRAY,
    JSON_STRING,
    JSON_PRIMITIVE
} JsonType;

typedef struct JsonNode {
    JsonType type;
    char *key;
    char *value;
    struct JsonNode *first;
    struct JsonNode *last;
    struct JsonNode *next;
} JsonNode;

typedef struct {
    const char *text;
    size_t position;
    const char *error;
} JsonParser;

typedef struct {
    char *id;
    char *kind;
    char *path;
} Entry;

static void fail(const char *message)
{
    fprintf(stderr, "%s\n", message);
    exit(EXIT_FAILURE);
}

static void *checked_malloc(size_t size)
{
    void *memory = malloc(size ? size : 1);
    if (!memory) {
        fail("out of memory");
    }
    return memory;
}

static char *duplicate_string(const char *text)
{
    char *copy = strdup(text ? text : "");
    if (!copy) {
        fail("out of memory");
    }
    return copy;
}

static char *slice_string(const char *start, size_t length)
{
    char *result = checked_malloc(length + 1);
    memcpy(result, start, length);
    result[length] = '\0';
    return result;
}

static void append_utf8(char **buffer, size_t *length, size_t *capacity,
                        unsigned int codepoint)
{
    unsigned char bytes[4];
    size_t count;

    if (codepoint <= 0x7f) {
        bytes[0] = (unsigned char)codepoint;
        count = 1;
    } else if (codepoint <= 0x7ff) {
        bytes[0] = (unsigned char)(0xc0 | (codepoint >> 6));
        bytes[1] = (unsigned char)(0x80 | (codepoint & 0x3f));
        count = 2;
    } else if (codepoint <= 0xffff) {
        bytes[0] = (unsigned char)(0xe0 | (codepoint >> 12));
        bytes[1] = (unsigned char)(0x80 | ((codepoint >> 6) & 0x3f));
        bytes[2] = (unsigned char)(0x80 | (codepoint & 0x3f));
        count = 3;
    } else {
        bytes[0] = (unsigned char)(0xf0 | (codepoint >> 18));
        bytes[1] = (unsigned char)(0x80 | ((codepoint >> 12) & 0x3f));
        bytes[2] = (unsigned char)(0x80 | ((codepoint >> 6) & 0x3f));
        bytes[3] = (unsigned char)(0x80 | (codepoint & 0x3f));
        count = 4;
    }

    if (*length + count + 1 > *capacity) {
        size_t new_capacity = *capacity ? *capacity * 2 : 32;
        while (new_capacity < *length + count + 1) {
            new_capacity *= 2;
        }
        char *new_buffer = realloc(*buffer, new_capacity);
        if (!new_buffer) {
            fail("out of memory");
        }
        *buffer = new_buffer;
        *capacity = new_capacity;
    }
    memcpy(*buffer + *length, bytes, count);
    *length += count;
}

static char *decode_json_string(const char *raw)
{
    size_t raw_length = strlen(raw);
    char *output = NULL;
    size_t length = 0;
    size_t capacity = 0;

    for (size_t i = 0; i < raw_length; ++i) {
        unsigned char c = (unsigned char)raw[i];
        if (c != '\\') {
            append_utf8(&output, &length, &capacity, c);
            continue;
        }

        if (++i >= raw_length) {
            break;
        }
        c = (unsigned char)raw[i];
        switch (c) {
        case '"': append_utf8(&output, &length, &capacity, '"'); break;
        case '\\': append_utf8(&output, &length, &capacity, '\\'); break;
        case '/': append_utf8(&output, &length, &capacity, '/'); break;
        case 'b': append_utf8(&output, &length, &capacity, '\b'); break;
        case 'f': append_utf8(&output, &length, &capacity, '\f'); break;
        case 'n': append_utf8(&output, &length, &capacity, '\n'); break;
        case 'r': append_utf8(&output, &length, &capacity, '\r'); break;
        case 't': append_utf8(&output, &length, &capacity, '\t'); break;
        case 'u': {
            unsigned int codepoint = 0;
            if (i + 4 < raw_length) {
                for (int j = 0; j < 4; ++j) {
                    unsigned char h = (unsigned char)raw[++i];
                    codepoint <<= 4;
                    if (h >= '0' && h <= '9') codepoint |= h - '0';
                    else if (h >= 'a' && h <= 'f') codepoint |= h - 'a' + 10;
                    else if (h >= 'A' && h <= 'F') codepoint |= h - 'A' + 10;
                }
            }
            append_utf8(&output, &length, &capacity, codepoint);
            break;
        }
        default:
            append_utf8(&output, &length, &capacity, c);
            break;
        }
    }

    if (!output) {
        output = checked_malloc(1);
    }
    output[length] = '\0';
    return output;
}

static void skip_whitespace(JsonParser *parser)
{
    while (parser->text[parser->position] &&
           isspace((unsigned char)parser->text[parser->position])) {
        parser->position++;
    }
}

static JsonNode *new_json_node(JsonType type, char *key)
{
    JsonNode *node = calloc(1, sizeof(*node));
    if (!node) {
        fail("out of memory");
    }
    node->type = type;
    node->key = key;
    return node;
}

static void add_child(JsonNode *parent, JsonNode *child)
{
    if (parent->last) {
        parent->last->next = child;
    } else {
        parent->first = child;
    }
    parent->last = child;
}

static JsonNode *parse_json_value(JsonParser *parser, char *key);

static char *parse_json_string_raw(JsonParser *parser)
{
    if (parser->text[parser->position] != '"') {
        parser->error = "invalid JSON string";
        return NULL;
    }
    size_t start = ++parser->position;
    while (parser->text[parser->position]) {
        char c = parser->text[parser->position++];
        if (c == '"') {
            return slice_string(parser->text + start,
                                parser->position - start - 1);
        }
        if (c == '\\') {
            if (!parser->text[parser->position]) {
                parser->error = "invalid JSON escape";
                return NULL;
            }
            parser->position++;
        } else if ((unsigned char)c < 0x20) {
            parser->error = "invalid control character in JSON string";
            return NULL;
        }
    }
    parser->error = "unterminated JSON string";
    return NULL;
}

static JsonNode *parse_json_value(JsonParser *parser, char *key)
{
    skip_whitespace(parser);
    char c = parser->text[parser->position];

    if (c == '{' || c == '[') {
        JsonType type = c == '{' ? JSON_OBJECT : JSON_ARRAY;
        JsonNode *node = new_json_node(type, key);
        parser->position++;
        skip_whitespace(parser);

        char closing = c == '{' ? '}' : ']';
        if (parser->text[parser->position] == closing) {
            parser->position++;
            return node;
        }

        while (!parser->error) {
            char *child_key = NULL;
            if (type == JSON_OBJECT) {
                char *raw_key = parse_json_string_raw(parser);
                if (!raw_key) {
                    break;
                }
                child_key = decode_json_string(raw_key);
                free(raw_key);
                skip_whitespace(parser);
                if (parser->text[parser->position++] != ':') {
                    parser->error = "expected colon in JSON object";
                    break;
                }
            }

            JsonNode *child = parse_json_value(parser, child_key);
            if (!child) {
                break;
            }
            add_child(node, child);
            skip_whitespace(parser);

            char delimiter = parser->text[parser->position++];
            if (delimiter == closing) {
                return node;
            }
            if (delimiter != ',') {
                parser->error = "invalid JSON delimiter";
                break;
            }
            skip_whitespace(parser);
        }
        return node;
    }

    if (c == '"') {
        char *raw = parse_json_string_raw(parser);
        if (!raw) {
            free(key);
            return NULL;
        }
        JsonNode *node = new_json_node(JSON_STRING, key);
        node->value = decode_json_string(raw);
        free(raw);
        return node;
    }

    size_t start = parser->position;
    while (parser->text[parser->position] &&
           !isspace((unsigned char)parser->text[parser->position]) &&
           parser->text[parser->position] != ',' &&
           parser->text[parser->position] != ']' &&
           parser->text[parser->position] != '}') {
        parser->position++;
    }
    if (parser->position == start) {
        parser->error = "invalid JSON value";
        free(key);
        return NULL;
    }

    JsonNode *node = new_json_node(JSON_PRIMITIVE, key);
    node->value = slice_string(parser->text + start, parser->position - start);
    return node;
}

static JsonNode *json_object_get(JsonNode *object, const char *key)
{
    if (!object || object->type != JSON_OBJECT) {
        return NULL;
    }
    for (JsonNode *child = object->first; child; child = child->next) {
        if (child->key && strcmp(child->key, key) == 0) {
            return child;
        }
    }
    return NULL;
}

static bool json_truthy(JsonNode *node)
{
    if (!node || node->type == JSON_PRIMITIVE) {
        return node && strcmp(node->value, "false") != 0 &&
               strcmp(node->value, "null") != 0;
    }
    if (node->type == JSON_STRING) {
        return node->value[0] != '\0';
    }
    return true;
}

static char *read_file(const char *path)
{
    FILE *file = fopen(path, "rb");
    if (!file) {
        return NULL;
    }
    if (fseek(file, 0, SEEK_END) != 0) {
        fclose(file);
        return NULL;
    }
    long size = ftell(file);
    if (size < 0 || fseek(file, 0, SEEK_SET) != 0) {
        fclose(file);
        return NULL;
    }
    char *contents = checked_malloc((size_t)size + 1);
    size_t read_size = fread(contents, 1, (size_t)size, file);
    fclose(file);
    contents[read_size] = '\0';
    return contents;
}

static char *join_path(const char *left, const char *right)
{
    size_t left_length = strlen(left);
    size_t right_length = strlen(right);
    bool slash = left_length > 0 && left[left_length - 1] != '/';
    char *result = checked_malloc(left_length + right_length + (slash ? 2 : 1));
    snprintf(result, left_length + right_length + (slash ? 2 : 1),
             "%s%s%s", left, slash ? "/" : "", right);
    return result;
}

static char *normalize_absolute_path(const char *path)
{
    char absolute[PATH_MAX];
    if (path[0] == '/') {
        snprintf(absolute, sizeof(absolute), "%s", path);
    } else {
        char cwd[PATH_MAX];
        if (!getcwd(cwd, sizeof(cwd))) {
            fail("unable to determine current directory");
        }
        snprintf(absolute, sizeof(absolute), "%s/%s", cwd, path);
    }

    char *copy = duplicate_string(absolute);
    char **parts = checked_malloc((strlen(copy) + 1) * sizeof(char *));
    size_t count = 0;
    char *save = NULL;
    for (char *part = strtok_r(copy, "/", &save); part;
         part = strtok_r(NULL, "/", &save)) {
        if (strcmp(part, ".") == 0 || part[0] == '\0') {
            continue;
        }
        if (strcmp(part, "..") == 0) {
            if (count > 0) count--;
            continue;
        }
        parts[count++] = part;
    }

    size_t needed = 2;
    for (size_t i = 0; i < count; ++i) {
        needed += strlen(parts[i]) + 1;
    }
    char *result = checked_malloc(needed);
    strcpy(result, "/");
    for (size_t i = 0; i < count; ++i) {
        if (i) strcat(result, "/");
        strcat(result, parts[i]);
    }

    free(parts);
    free(copy);
    return result;
}

static char *extension_entry_to_dist_filename(const char *entry)
{
    const char *start = entry;
    if (strncmp(start, "./", 2) == 0) {
        start += 2;
    }
    char *result = duplicate_string(start);
    char *last_slash = strrchr(result, '/');
    char *last_dot = strrchr(result, '.');
    if (last_dot && (!last_slash || last_dot > last_slash)) {
        strcpy(last_dot, ".js");
    } else {
        char *extended = checked_malloc(strlen(result) + 4);
        sprintf(extended, "%s.js", result);
        free(result);
        result = extended;
    }
    return result;
}

static void add_entry(Entry **entries, size_t *count, const char *id,
                      const char *kind, const char *path)
{
    Entry *resized = realloc(*entries, (*count + 1) * sizeof(Entry));
    if (!resized) {
        fail("out of memory");
    }
    *entries = resized;
    (*entries)[*count].id = duplicate_string(id);
    (*entries)[*count].kind = duplicate_string(kind);
    (*entries)[*count].path = duplicate_string(path);
    (*count)++;
}

static int compare_entries(const void *left_pointer, const void *right_pointer)
{
    const Entry *left = left_pointer;
    const Entry *right = right_pointer;
    size_t left_size = strlen(left->id) + strlen(left->kind) +
                       strlen(left->path) + 3;
    size_t right_size = strlen(right->id) + strlen(right->kind) +
                        strlen(right->path) + 3;
    char *left_key = checked_malloc(left_size);
    char *right_key = checked_malloc(right_size);
    snprintf(left_key, left_size, "%s:%s:%s", left->id, left->kind, left->path);
    snprintf(right_key, right_size, "%s:%s:%s", right->id, right->kind, right->path);
    int comparison = strcmp(left_key, right_key);
    free(left_key);
    free(right_key);
    return comparison;
}

static bool is_directory(const char *path)
{
    struct stat info;
    return stat(path, &info) == 0 && S_ISDIR(info.st_mode);
}

static Entry *collect_entries(const char *extensions_root, size_t *entry_count)
{
    Entry *entries = NULL;
    *entry_count = 0;
    DIR *directory = opendir(extensions_root);
    if (!directory) {
        char message[PATH_MAX + 80];
        snprintf(message, sizeof(message), "unable to read extensions directory: %s",
                 extensions_root);
        fail(message);
    }

    struct dirent *item;
    while ((item = readdir(directory)) != NULL) {
        if (strcmp(item->d_name, ".") == 0 || strcmp(item->d_name, "..") == 0) {
            continue;
        }

        char *extension_root = join_path(extensions_root, item->d_name);
        if (!is_directory(extension_root)) {
            free(extension_root);
            continue;
        }

        char *package_json_path = join_path(extension_root, "package.json");
        if (access(package_json_path, F_OK) != 0) {
            free(package_json_path);
            free(extension_root);
            continue;
        }

        char *contents = read_file(package_json_path);
        if (!contents) {
            free(package_json_path);
            free(extension_root);
            continue;
        }

        JsonParser parser = { .text = contents, .position = 0, .error = NULL };
        JsonNode *package_json = parse_json_value(&parser, NULL);
        skip_whitespace(&parser);
        if (!package_json || parser.error ||
            contents[parser.position] != '\0') {
            fprintf(stderr, "invalid JSON in %s\n", package_json_path);
            exit(EXIT_FAILURE);
        }

        JsonNode *openclaw = json_object_get(package_json, "openclaw");
        if (!json_truthy(json_object_get(openclaw, "channel"))) {
            free(contents);
            free(package_json_path);
            free(extension_root);
            continue;
        }

        JsonNode *extension_array = json_object_get(openclaw, "extensions");
        bool has_extensions = extension_array &&
                              extension_array->type == JSON_ARRAY &&
                              extension_array->first != NULL;

        if (has_extensions) {
            for (JsonNode *item_node = extension_array->first; item_node;
                 item_node = item_node->next) {
                if (item_node->type != JSON_STRING) {
                    continue;
                }
                const char *entry = item_node->value;
                const char *trimmed = entry;
                while (isspace((unsigned char)*trimmed)) trimmed++;
                size_t length = strlen(trimmed);
                while (length > 0 && isspace((unsigned char)trimmed[length - 1])) {
                    length--;
                }
                if (length == 0) {
                    continue;
                }
                char *entry_copy = slice_string(trimmed, length);
                char *filename = extension_entry_to_dist_filename(entry_copy);
                char *path = join_path(extension_root, filename);
                add_entry(&entries, entry_count, item->d_name, "channel", path);
                free(path);
                free(filename);
                free(entry_copy);
            }
        } else {
            char *filename = extension_entry_to_dist_filename("./index.ts");
            char *path = join_path(extension_root, filename);
            add_entry(&entries, entry_count, item->d_name, "channel", path);
            free(path);
            free(filename);
        }

        JsonNode *setup_entry = json_object_get(openclaw, "setupEntry");
        if (setup_entry && setup_entry->type == JSON_STRING) {
            const char *entry = setup_entry->value;
            const char *trimmed = entry;
            while (isspace((unsigned char)*trimmed)) trimmed++;
            size_t length = strlen(trimmed);
            while (length > 0 && isspace((unsigned char)trimmed[length - 1])) {
                length--;
            }
            if (length > 0) {
                char *entry_copy = slice_string(trimmed, length);
                char *filename = extension_entry_to_dist_filename(entry_copy);
                char *path = join_path(extension_root, filename);
                add_entry(&entries, entry_count, item->d_name, "setup", path);
                free(path);
                free(filename);
                free(entry_copy);
            }
        }

        char *channel_entry_path = join_path(extension_root, "channel-entry.js");
        if (access(channel_entry_path, F_OK) == 0) {
            add_entry(&entries, entry_count, item->d_name, "channel",
                      channel_entry_path);
        }

        free(channel_entry_path);
        free(contents);
        free(package_json_path);
        free(extension_root);
    }

    closedir(directory);
    qsort(entries, *entry_count, sizeof(Entry), compare_entries);
    return entries;
}

static const char *node_smoke_script =
    "import assert from 'node:assert/strict';"
    "import { pathToFileURL } from 'node:url';"
    "const file=process.argv[1], id=process.argv[2], kind=process.argv[3];"
    "const entry=(await import(pathToFileURL(file).href)).default;"
    "if(kind==='setup'){"
    " if(entry?.kind!=='bundled-channel-setup-entry') process.exit(10);"
    " assert.equal(entry.kind,'bundled-channel-setup-entry',"
    " `${id} setup entry kind mismatch`);"
    " assert.equal(typeof entry.loadSetupPlugin,'function',"
    " `${id} setup entry missing loadSetupPlugin`);"
    " const plugin=entry.loadSetupPlugin();"
    " assert.equal(plugin?.id,id,`${id} setup plugin failed to load`);"
    " if(entry.loadSetupSecrets) checkSecrets(entry.loadSetupSecrets(),"
    " `${id} setup entry packaged secrets`);"
    "}else{"
    " assert.equal(entry.kind,'bundled-channel-entry',"
    " `${id} channel entry kind mismatch`);"
    " assert.equal(typeof entry.loadChannelPlugin,'function',"
    " `${id} channel entry missing loadChannelPlugin`);"
    " const plugin=entry.loadChannelPlugin();"
    " assert.equal(plugin?.id,id,`${id} channel plugin failed to load`);"
    " if(entry.loadChannelSecrets) checkSecrets(entry.loadChannelSecrets(),"
    " `${id} channel entry packaged secrets`);"
    "}"
    "function checkSecrets(secrets,context){"
    " assert.ok(secrets&&typeof secrets==='object',`${context}: missing secrets contract`);"
    " assert.equal(typeof secrets.collectRuntimeConfigAssignments,'function',"
    " `${context}: collectRuntimeConfigAssignments must be a function`);"
    " assert.ok(Array.isArray(secrets.secretTargetRegistryEntries),"
    " `${context}: secretTargetRegistryEntries must be an array`);"
    "}";

static int run_node_smoke(const Entry *entry)
{
    pid_t child = fork();
    if (child < 0) {
        perror("fork");
        return -1;
    }

    if (child == 0) {
        char *const arguments[] = {
            "node",
            "--input-type=module",
            "-e",
            (char *)node_smoke_script,
            entry->path,
            entry->id,
            entry->kind,
            NULL
        };
        execvp(arguments[0], arguments);
        perror("node");
        _exit(127);
    }

    int status;
    while (waitpid(child, &status, 0) < 0) {
        if (errno != EINTR) {
            perror("waitpid");
            return -1;
        }
    }
    if (!WIFEXITED(status)) {
        return -1;
    }
    return WEXITSTATUS(status);
}

int main(int argc, char **argv)
{
    const char *package_root_argument = getenv("OPENCLAW_BUNDLED_CHANNEL_SMOKE_ROOT");

    for (int index = 1; index < argc; ++index) {
        const char *argument = argv[index];
        if (strcmp(argument, "--package-root") == 0) {
            if (index + 1 >= argc) {
                fail("unknown argument: --package-root");
            }
            package_root_argument = argv[++index];
        } else if (strncmp(argument, "--package-root=", 15) == 0) {
            package_root_argument = argument + 15;
        } else {
            fprintf(stderr, "unknown argument: %s\n", argument);
            return EXIT_FAILURE;
        }
    }

    if (!getenv("OPENCLAW_DISABLE_BUNDLED_ENTRY_SOURCE_FALLBACK")) {
        setenv("OPENCLAW_DISABLE_BUNDLED_ENTRY_SOURCE_FALLBACK", "1", 0);
    }

    char default_root[PATH_MAX];
    if (!package_root_argument) {
        char executable[PATH_MAX];
        ssize_t length = readlink("/proc/self/exe", executable, sizeof(executable) - 1);
        if (length >= 0) {
            executable[length] = '\0';
        } else {
            snprintf(executable, sizeof(executable), "%s", argv[0]);
        }
        char *last_slash = strrchr(executable, '/');
        if (last_slash) {
            *last_slash = '\0';
        } else {
            snprintf(executable, sizeof(executable), ".");
        }
        snprintf(default_root, sizeof(default_root), "%s/..", executable);
        package_root_argument = default_root;
    }

    char *package_root = normalize_absolute_path(package_root_argument);
    char *dist_root = join_path(package_root, "dist");
    char *extensions_root = join_path(dist_root, "extensions");

    size_t entry_count = 0;
    Entry *entries = collect_entries(extensions_root, &entry_count);
    size_t channel_count = 0;
    size_t setup_count = 0;
    size_t legacy_setup_count = 0;

    for (size_t i = 0; i < entry_count; ++i) {
        Entry *entry = &entries[i];
        if (access(entry->path, F_OK) != 0) {
            fprintf(stderr, "%s %s entry missing from packed dist: %s\n",
                    entry->id, entry->kind, entry->path);
            return EXIT_FAILURE;
        }

        int result = run_node_smoke(entry);
        if (strcmp(entry->kind, "channel") == 0) {
            if (result != 0) {
                return EXIT_FAILURE;
            }
            channel_count++;
        } else {
            if (result == 10) {
                legacy_setup_count++;
            } else if (result == 0) {
                setup_count++;
            } else {
                return EXIT_FAILURE;
            }
        }
    }

    if (channel_count == 0) {
        fail("no bundled channel entries found");
    }

    printf("[build-smoke] bundled channel entry smoke passed packageRoot=%s "
           "channel=%zu setup=%zu legacySetup=%zu\n",
           package_root, channel_count, setup_count, legacy_setup_count);
    return EXIT_SUCCESS;
}
