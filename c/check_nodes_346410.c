// abstraction-provenance: {"artifact_sha256": "7f7426fd85fc9a2cff37466a432f3e205a1df6ea9477ee7a202c68f9c76b73b4", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "c"}
// check_nodes.py — portiert nach c
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define NODE_COUNT 6

typedef struct {
    const char *id;
    bool always_available;
    const char *capacity;
    int priority;
    bool has_priority;
    const char *description;
    const char *device;
} NodeConfig;

typedef struct {
    const char *id;
    bool online;
    bool available;
    const char *response;
} NodeStatus;

typedef enum {
    JSON_OBJECT,
    JSON_ARRAY,
    JSON_STRING,
    JSON_OTHER
} JsonType;

typedef struct JsonToken {
    JsonType type;
    size_t start;
    size_t end;
    struct JsonToken *first_child;
    struct JsonToken *last_child;
    struct JsonToken *next;
} JsonToken;

typedef struct {
    const char *text;
    size_t length;
    size_t position;
    bool failed;
} JsonParser;

static const NodeConfig NODES[NODE_COUNT] = {
    {"node1", true,  "medium", 3, true,  "Gateway", NULL},
    {"node2", false, "high",   1, true,  "ARM Server", NULL},
    {"node3", false, "medium", 4, true,  "AMD Server", NULL},
    {"node4", false, "low",    5, true,  NULL, "Redmi Note 11S"},
    {"node5", false, "high",   2, true,  NULL, "openclaw-node5-abstractions (Lenovo)"},
    {"node6", false, NULL,     0, false, NULL, "Lenovo (Docker)"}
};

static const char *NODE2_ALIASES[] = {
    "openclaw-node2", "arm64-node", "v2202604104722449961",
    "v2202604104722449961.taild25fea.ts.net", "100.82.198.122", NULL
};
static const char *NODE3_ALIASES[] = {
    "openclaw-node3", "openclaw-node3.taild25fea.ts.net",
    "100.73.154.125", NULL
};
static const char *NODE4_ALIASES[] = {
    "openclaw-node4", "redmi-note-11s",
    "redmi-note-11s.taild25fea.ts.net", "100.94.134.39", NULL
};
static const char *NODE5_ALIASES[] = {
    "openclaw-node5-abstractions",
    "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202",
    NULL
};
static const char *NODE6_ALIASES[] = {"openclaw-node6", NULL};

static void append_child(JsonToken *parent, JsonToken *child)
{
    if (parent->last_child)
        parent->last_child->next = child;
    else
        parent->first_child = child;
    parent->last_child = child;
}

static void skip_whitespace(JsonParser *parser)
{
    while (parser->position < parser->length &&
           isspace((unsigned char)parser->text[parser->position]))
        parser->position++;
}

static JsonToken *new_token(JsonType type, size_t start)
{
    JsonToken *token = calloc(1, sizeof(*token));
    if (!token)
        return NULL;
    token->type = type;
    token->start = start;
    token->end = start;
    return token;
}

static JsonToken *parse_value(JsonParser *parser);

static JsonToken *parse_string(JsonParser *parser)
{
    if (parser->position >= parser->length ||
        parser->text[parser->position] != '"') {
        parser->failed = true;
        return NULL;
    }

    parser->position++;
    size_t start = parser->position;
    JsonToken *token = new_token(JSON_STRING, start);
    if (!token) {
        parser->failed = true;
        return NULL;
    }

    while (parser->position < parser->length) {
        char ch = parser->text[parser->position++];
        if (ch == '"') {
            token->end = parser->position - 1;
            return token;
        }
        if ((unsigned char)ch < 0x20) {
            parser->failed = true;
            free(token);
            return NULL;
        }
        if (ch == '\\') {
            if (parser->position >= parser->length) {
                parser->failed = true;
                free(token);
                return NULL;
            }
            char escaped = parser->text[parser->position++];
            if (escaped == 'u') {
                for (int i = 0; i < 4; i++) {
                    if (parser->position >= parser->length ||
                        !isxdigit((unsigned char)parser->text[parser->position])) {
                        parser->failed = true;
                        free(token);
                        return NULL;
                    }
                    parser->position++;
                }
            } else if (escaped != '"' && escaped != '\\' && escaped != '/' &&
                       escaped != 'b' && escaped != 'f' && escaped != 'n' &&
                       escaped != 'r' && escaped != 't') {
                parser->failed = true;
                free(token);
                return NULL;
            }
        }
    }

    parser->failed = true;
    free(token);
    return NULL;
}

static JsonToken *parse_object(JsonParser *parser)
{
    size_t start = parser->position++;
    JsonToken *object = new_token(JSON_OBJECT, start);
    if (!object) {
        parser->failed = true;
        return NULL;
    }

    skip_whitespace(parser);
    if (parser->position < parser->length &&
        parser->text[parser->position] == '}') {
        parser->position++;
        object->end = parser->position;
        return object;
    }

    for (;;) {
        skip_whitespace(parser);
        JsonToken *key = parse_string(parser);
        if (!key) {
            parser->failed = true;
            free(object);
            return NULL;
        }
        append_child(object, key);

        skip_whitespace(parser);
        if (parser->position >= parser->length ||
            parser->text[parser->position++] != ':') {
            parser->failed = true;
            free(object);
            return NULL;
        }

        skip_whitespace(parser);
        JsonToken *value = parse_value(parser);
        if (!value) {
            parser->failed = true;
            free(object);
            return NULL;
        }
        append_child(object, value);

        skip_whitespace(parser);
        if (parser->position >= parser->length) {
            parser->failed = true;
            free(object);
            return NULL;
        }
        char separator = parser->text[parser->position++];
        if (separator == '}') {
            object->end = parser->position;
            return object;
        }
        if (separator != ',') {
            parser->failed = true;
            free(object);
            return NULL;
        }
    }
}

static JsonToken *parse_array(JsonParser *parser)
{
    size_t start = parser->position++;
    JsonToken *array = new_token(JSON_ARRAY, start);
    if (!array) {
        parser->failed = true;
        return NULL;
    }

    skip_whitespace(parser);
    if (parser->position < parser->length &&
        parser->text[parser->position] == ']') {
        parser->position++;
        array->end = parser->position;
        return array;
    }

    for (;;) {
        skip_whitespace(parser);
        JsonToken *value = parse_value(parser);
        if (!value) {
            parser->failed = true;
            free(array);
            return NULL;
        }
        append_child(array, value);

        skip_whitespace(parser);
        if (parser->position >= parser->length) {
            parser->failed = true;
            free(array);
            return NULL;
        }
        char separator = parser->text[parser->position++];
        if (separator == ']') {
            array->end = parser->position;
            return array;
        }
        if (separator != ',') {
            parser->failed = true;
            free(array);
            return NULL;
        }
    }
}

static JsonToken *parse_value(JsonParser *parser)
{
    skip_whitespace(parser);
    if (parser->position >= parser->length) {
        parser->failed = true;
        return NULL;
    }

    char ch = parser->text[parser->position];
    if (ch == '{')
        return parse_object(parser);
    if (ch == '[')
        return parse_array(parser);
    if (ch == '"')
        return parse_string(parser);

    size_t start = parser->position;
    while (parser->position < parser->length &&
           !isspace((unsigned char)parser->text[parser->position]) &&
           parser->text[parser->position] != ',' &&
           parser->text[parser->position] != ']' &&
           parser->text[parser->position] != '}')
        parser->position++;

    if (parser->position == start) {
        parser->failed = true;
        return NULL;
    }

    JsonToken *token = new_token(JSON_OTHER, start);
    if (!token) {
        parser->failed = true;
        return NULL;
    }
    token->end = parser->position;
    return token;
}

static void free_tokens(JsonToken *token)
{
    while (token) {
        JsonToken *next = token->next;
        free_tokens(token->first_child);
        free(token);
        token = next;
    }
}

static int hex_value(char ch)
{
    if (ch >= '0' && ch <= '9')
        return ch - '0';
    if (ch >= 'a' && ch <= 'f')
        return ch - 'a' + 10;
    if (ch >= 'A' && ch <= 'F')
        return ch - 'A' + 10;
    return 0;
}

static char *decode_string(const char *text, const JsonToken *token)
{
    size_t capacity = token->end - token->start + 1;
    char *result = malloc(capacity + 1);
    if (!result)
        return NULL;

    size_t output = 0;
    for (size_t i = token->start; i < token->end; i++) {
        unsigned char ch = (unsigned char)text[i];
        if (ch != '\\') {
            result[output++] = (char)ch;
            continue;
        }

        if (++i >= token->end)
            break;
        char escaped = text[i];
        switch (escaped) {
            case '"': result[output++] = '"'; break;
            case '\\': result[output++] = '\\'; break;
            case '/': result[output++] = '/'; break;
            case 'b': result[output++] = '\b'; break;
            case 'f': result[output++] = '\f'; break;
            case 'n': result[output++] = '\n'; break;
            case 'r': result[output++] = '\r'; break;
            case 't': result[output++] = '\t'; break;
            case 'u': {
                if (i + 4 >= token->end)
                    break;
                unsigned int codepoint = 0;
                for (int j = 1; j <= 4; j++)
                    codepoint = (codepoint << 4) | (unsigned int)hex_value(text[i + j]);
                i += 4;
                if (codepoint < 0x80)
                    result[output++] = (char)codepoint;
                else
                    result[output++] = '?';
                break;
            }
            default:
                result[output++] = escaped;
                break;
        }
    }
    result[output] = '\0';
    return result;
}

static JsonToken *object_get(const char *text, JsonToken *object,
                             const char *wanted_key)
{
    if (!object || object->type != JSON_OBJECT)
        return NULL;

    JsonToken *key = object->first_child;
    while (key) {
        JsonToken *value = key->next;
        if (!value)
            return NULL;
        char *decoded = decode_string(text, key);
        if (decoded) {
            bool matches = strcmp(decoded, wanted_key) == 0;
            free(decoded);
            if (matches)
                return value;
        }
        key = value->next;
    }
    return NULL;
}

static bool alias_matches(const char *name, const char *const *aliases)
{
    for (size_t i = 0; aliases[i]; i++)
        if (strcmp(name, aliases[i]) == 0)
            return true;
    return false;
}

static void lowercase_ascii(char *text)
{
    for (; *text; text++)
        *text = (char)tolower((unsigned char)*text);
}

static bool is_connected_node(const char *id, JsonToken *nodes,
                              const char *json_text)
{
    const char *const *aliases = NULL;
    if (strcmp(id, "node2") == 0)
        aliases = NODE2_ALIASES;
    else if (strcmp(id, "node3") == 0)
        aliases = NODE3_ALIASES;
    else if (strcmp(id, "node4") == 0)
        aliases = NODE4_ALIASES;
    else if (strcmp(id, "node5") == 0)
        aliases = NODE5_ALIASES;
    else if (strcmp(id, "node6") == 0)
        aliases = NODE6_ALIASES;

    if (!aliases || !nodes || nodes->type != JSON_ARRAY)
        return false;

    for (JsonToken *item = nodes->first_child; item; item = item->next) {
        if (item->type != JSON_OBJECT)
            continue;

        bool matches = false;
        const char *fields[] = {"displayName", "nodeId", "remoteIp"};
        for (size_t i = 0; i < sizeof(fields) / sizeof(fields[0]); i++) {
            JsonToken *field = object_get(json_text, item, fields[i]);
            if (!field || field->type != JSON_STRING)
                continue;

            char *name = decode_string(json_text, field);
            if (!name)
                continue;
            lowercase_ascii(name);
            if (alias_matches(name, aliases))
                matches = true;
            free(name);
        }

        JsonToken *connected = object_get(json_text, item, "connected");
        if (matches && connected && connected->type == JSON_OTHER &&
            connected->end - connected->start == 4 &&
            memcmp(json_text + connected->start, "true", 4) == 0)
            return true;
    }
    return false;
}

static bool fetch_node_status(const char *node_id, bool *online)
{
    int pipe_fds[2];
    if (pipe(pipe_fds) != 0)
        return false;

    pid_t child = fork();
    if (child < 0) {
        close(pipe_fds[0]);
        close(pipe_fds[1]);
        return false;
    }

    if (child == 0) {
        close(pipe_fds[0]);
        dup2(pipe_fds[1], STDOUT_FILENO);
        close(pipe_fds[1]);

        int null_fd = open("/dev/null", O_WRONLY);
        if (null_fd >= 0) {
            dup2(null_fd, STDERR_FILENO);
            close(null_fd);
        }

        char *const arguments[] = {
            (char *)"openclaw", (char *)"nodes", (char *)"status",
            (char *)"--json", NULL
        };
        execvp(arguments[0], arguments);
        _exit(127);
    }

    close(pipe_fds[1]);
    int flags = fcntl(pipe_fds[0], F_GETFL, 0);
    if (flags >= 0)
        fcntl(pipe_fds[0], F_SETFL, flags | O_NONBLOCK);

    size_t capacity = 4096;
    size_t length = 0;
    char *output = malloc(capacity);
    if (!output) {
        close(pipe_fds[0]);
        kill(child, SIGKILL);
        waitpid(child, NULL, 0);
        return false;
    }

    bool eof = false;
    bool child_done = false;
    int child_status = 0;
    struct timespec start_time, now;
    clock_gettime(CLOCK_MONOTONIC, &start_time);

    while (!eof || !child_done) {
        for (;;) {
            if (length + 2048 + 1 > capacity) {
                size_t new_capacity = capacity * 2;
                char *grown = realloc(output, new_capacity);
                if (!grown) {
                    free(output);
                    close(pipe_fds[0]);
                    kill(child, SIGKILL);
                    waitpid(child, NULL, 0);
                    return false;
                }
                output = grown;
                capacity = new_capacity;
            }

            ssize_t received = read(pipe_fds[0], output + length,
                                    capacity - length - 1);
            if (received > 0) {
                length += (size_t)received;
                continue;
            }
            if (received == 0)
                eof = true;
            else if (errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR)
                eof = true;
            break;
        }

        if (!child_done) {
            pid_t result = waitpid(child, &child_status, WNOHANG);
            if (result == child)
                child_done = true;
        }

        clock_gettime(CLOCK_MONOTONIC, &now);
        double elapsed = (double)(now.tv_sec - start_time.tv_sec) +
                         (double)(now.tv_nsec - start_time.tv_nsec) / 1000000000.0;
        if (elapsed >= 10.0) {
            if (!child_done) {
                kill(child, SIGKILL);
                waitpid(child, &child_status, 0);
            }
            free(output);
            close(pipe_fds[0]);
            return false;
        }

        if (!eof || !child_done) {
            struct timespec pause_time = {0, 20000000};
            nanosleep(&pause_time, NULL);
        }
    }

    close(pipe_fds[0]);
    if (!WIFEXITED(child_status) || WEXITSTATUS(child_status) != 0) {
        free(output);
        return false;
    }

    output[length] = '\0';
    JsonParser parser = {output, length, 0, false};
    JsonToken *root = parse_value(&parser);
    skip_whitespace(&parser);
    if (!root || parser.failed || parser.position != parser.length ||
        root->type != JSON_OBJECT) {
        free_tokens(root);
        free(output);
        return false;
    }

    JsonToken *nodes = object_get(output, root, "nodes");
    if (!nodes || nodes->type != JSON_ARRAY) {
        free_tokens(root);
        free(output);
        return false;
    }

    *online = strcmp(node_id, "node1") == 0
                  ? true
                  : is_connected_node(node_id, nodes, output);

    free_tokens(root);
    free(output);
    return true;
}

static NodeStatus check_node_status(const char *node_id)
{
    bool online = false;
    if (!fetch_node_status(node_id, &online)) {
        NodeStatus status = {node_id, false, false, "Status unbekannt"};
        return status;
    }

    NodeStatus status = {
        node_id,
        online,
        online,
        online ? "Verbunden" : "Nicht verbunden"
    };
    return status;
}

static void print_timestamp_iso(void)
{
    struct timespec now;
    struct tm local;
    clock_gettime(CLOCK_REALTIME, &now);
    localtime_r(&now.tv_sec, &local);

    if (now.tv_nsec == 0) {
        printf("%04d-%02d-%02dT%02d:%02d:%02d",
               local.tm_year + 1900, local.tm_mon + 1, local.tm_mday,
               local.tm_hour, local.tm_min, local.tm_sec);
    } else {
        printf("%04d-%02d-%02dT%02d:%02d:%02d.%06ld",
               local.tm_year + 1900, local.tm_mon + 1, local.tm_mday,
               local.tm_hour, local.tm_min, local.tm_sec,
               now.tv_nsec / 1000);
    }
}

static void print_timestamp_table(void)
{
    time_t now = time(NULL);
    struct tm local;
    localtime_r(&now, &local);
    printf("%04d-%02d-%02d %02d:%02d:%02d",
           local.tm_year + 1900, local.tm_mon + 1, local.tm_mday,
           local.tm_hour, local.tm_min, local.tm_sec);
}

static void print_config_json(const NodeConfig *config)
{
    printf("{\n");
    printf("        \"always_available\": %s", config->always_available ? "true" : "false");

    if (config->capacity)
        printf(",\n        \"capacity\": \"%s\"", config->capacity);
    if (config->has_priority)
        printf(",\n        \"priority\": %d", config->priority);
    if (config->description)
        printf(",\n        \"description\": \"%s\"", config->description);
    if (config->device)
        printf(",\n        \"device\": \"%s\"", config->device);
    printf("\n      }");
}

static void print_status_json(const NodeStatus *status, const char *indent)
{
    printf("{\n");
    printf("%s  \"id\": \"%s\",\n", indent, status->id);
    printf("%s  \"online\": %s,\n", indent, status->online ? "true" : "false");
    printf("%s  \"available\": %s,\n", indent, status->available ? "true" : "false");
    printf("%s  \"response\": \"%s\"\n", indent, status->response);
    printf("%s}", indent);
}

static void print_json(const NodeStatus *statuses, size_t count)
{
    printf("{\n  \"timestamp\": \"");
    print_timestamp_iso();
    printf("\",\n  \"nodes\": {\n");

    for (size_t i = 0; i < count; i++) {
        printf("    \"%s\": {\n      \"status\": ", statuses[i].id);
        print_status_json(&statuses[i], "      ");
        printf(",\n      \"config\": ");
        print_config_json(&NODES[i]);
        printf("\n    }%s\n", i + 1 < count ? "," : "");
    }

    printf("  }\n}\n");
}

static void print_table(const NodeStatus *statuses, size_t count)
{
    printf("\n==========================================================================================\n");
    printf("%-8s %-12s %-12s %-10s %-10s %s\n",
           "Node", "Status", "Verfügbar", "Kapazität", "Priorität",
           "Gerät/Beschreibung");
    printf("==========================================================================================\n");

    for (size_t i = 0; i < count; i++) {
        const NodeConfig *config = &NODES[i];
        const char *status_icon = statuses[i].online ? "🟢 Online" : "🔴 Offline";
        const char *avail_icon = statuses[i].available ? "✅ Ja" : "❌ Nein";
        const char *capacity = config->capacity ? config->capacity : "unknown";
        char priority[32];
        const char *device = config->device ? config->device :
                             (config->description ? config->description : "");

        if (config->has_priority)
            snprintf(priority, sizeof(priority), "%d", config->priority);
        else
            snprintf(priority, sizeof(priority), "-");

        printf("%-8s %-12s %-12s %-10s %-10s %s\n",
               statuses[i].id, status_icon, avail_icon, capacity, priority, device);
    }

    printf("==========================================================================================\n");
    printf("\nGeprüft am: ");
    print_timestamp_table();
    printf("\n");
}

static void print_saved_json(FILE *file, const NodeStatus *statuses, size_t count)
{
    fprintf(file, "{\n  \"timestamp\": \"");
    struct timespec now;
    struct tm local;
    clock_gettime(CLOCK_REALTIME, &now);
    localtime_r(&now.tv_sec, &local);

    if (now.tv_nsec == 0) {
        fprintf(file, "%04d-%02d-%02dT%02d:%02d:%02d",
                local.tm_year + 1900, local.tm_mon + 1, local.tm_mday,
                local.tm_hour, local.tm_min, local.tm_sec);
    } else {
        fprintf(file, "%04d-%02d-%02dT%02d:%02d:%02d.%06ld",
                local.tm_year + 1900, local.tm_mon + 1, local.tm_mday,
                local.tm_hour, local.tm_min, local.tm_sec,
                now.tv_nsec / 1000);
    }

    fprintf(file, "\",\n  \"nodes\": {\n");
    for (size_t i = 0; i < count; i++) {
        fprintf(file, "    \"%s\": ", statuses[i].id);
        fprintf(file, "{\n");
        fprintf(file, "      \"id\": \"%s\",\n", statuses[i].id);
        fprintf(file, "      \"online\": %s,\n", statuses[i].online ? "true" : "false");
        fprintf(file, "      \"available\": %s,\n", statuses[i].available ? "true" : "false");
        fprintf(file, "      \"response\": \"%s\"\n", statuses[i].response);
        fprintf(file, "    }%s\n", i + 1 < count ? "," : "");
    }
    fprintf(file, "  }\n}\n");
}

static void print_usage(const char *program)
{
    fprintf(stderr, "usage: %s [-h] [--format {table,json}] [--save SAVE]\n", program);
    fprintf(stderr, "Check all node statuses\n");
}

int main(int argc, char **argv)
{
    const char *format = "table";
    const char *save_path = NULL;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-h") == 0 || strcmp(argv[i], "--help") == 0) {
            print_usage(argv[0]);
            return 0;
        } else if (strcmp(argv[i], "-f") == 0 || strcmp(argv[i], "--format") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "%s: argument --format: expected one argument\n", argv[0]);
                return 2;
            }
            format = argv[++i];
            if (strcmp(format, "table") != 0 && strcmp(format, "json") != 0) {
                fprintf(stderr, "%s: argument --format: invalid choice: '%s' (choose from 'table', 'json')\n",
                        argv[0], format);
                return 2;
            }
        } else if (strncmp(argv[i], "--format=", 9) == 0) {
            format = argv[i] + 9;
            if (strcmp(format, "table") != 0 && strcmp(format, "json") != 0) {
                fprintf(stderr, "%s: argument --format: invalid choice: '%s' (choose from 'table', 'json')\n",
                        argv[0], format);
                return 2;
            }
        } else if (strcmp(argv[i], "-s") == 0 || strcmp(argv[i], "--save") == 0) {
            if (i + 1 >= argc) {
                fprintf(stderr, "%s: argument --save: expected one argument\n", argv[0]);
                return 2;
            }
            save_path = argv[++i];
        } else if (strncmp(argv[i], "--save=", 7) == 0) {
            save_path = argv[i] + 7;
        } else {
            fprintf(stderr, "%s: unrecognized arguments: %s\n", argv[0], argv[i]);
            return 2;
        }
    }

    printf("🔍 Prüfe Node-Status...\n");

    NodeStatus statuses[NODE_COUNT];
    for (size_t i = 0; i < NODE_COUNT; i++) {
        printf("  → %s...", NODES[i].id);
        fflush(stdout);
        statuses[i] = check_node_status(NODES[i].id);
        printf(" %s\n", statuses[i].online ? "✓" : "✗");
    }

    if (strcmp(format, "table") == 0)
        print_table(statuses, NODE_COUNT);
    else
        print_json(statuses, NODE_COUNT);

    if (save_path) {
        FILE *file = fopen(save_path, "w");
        if (!file) {
            perror(save_path);
            return 1;
        }
        print_saved_json(file, statuses, NODE_COUNT);
        if (fclose(file) != 0) {
            perror(save_path);
            return 1;
        }
        printf("\n💾 Gespeichert: %s\n", save_path);
    }

    size_t online_count = 0;
    for (size_t i = 0; i < NODE_COUNT; i++)
        if (statuses[i].online)
            online_count++;

    printf("\n📊 Zusammenfassung: %zu/%d Nodes online\n",
           online_count, NODE_COUNT);
    return 0;
}
