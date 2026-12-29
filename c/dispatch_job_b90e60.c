// abstraction-provenance: {"artifact_sha256": "2000c5fa5eceb69ddd5664d4534f2e234849f476dce10ab6d14d4acc9468868b", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "c"}
// dispatch_job.py — portiert nach c
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <poll.h>
#include <getopt.h>

typedef struct {
    char *job_id;
    char *source;
    char *target_language;
    char *selected_node;
    char *source_text;
    char *source_language;
} TranslationJob;

typedef struct {
    char *job;
    char *weight;
    char *selected_node;
    char **target_langs;
    size_t target_langs_count;
    TranslationJob *translation_jobs;
    size_t translation_jobs_count;
    char *status;
} DispatchResult;

typedef struct {
    const char *job_id;
    const char *selected_node;
    const char *target_language;
    const char *status;
    const char *code;
} TranslationResponse;

typedef const TranslationResponse *(*TranslationTransport)(const TranslationJob *, void *);

static const char *node_ids[] = {
    "node1", "node2", "node3", "node4", "node5", "node6"
};

static const char *node2_aliases[] = {
    "openclaw-node2", "arm64-node", "v2202604104722449961",
    "v2202604104722449961.taild25fea.ts.net", "100.82.198.122", NULL
};
static const char *node3_aliases[] = {
    "openclaw-node3", "openclaw-node3.taild25fea.ts.net",
    "100.73.154.125", NULL
};
static const char *node4_aliases[] = {
    "openclaw-node4", "redmi-note-11s",
    "redmi-note-11s.taild25fea.ts.net", "100.94.134.39", NULL
};
static const char *node5_aliases[] = {
    "openclaw-node5-abstractions",
    "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202", NULL
};
static const char *node6_aliases[] = {"openclaw-node6", NULL};

static char *duplicate_string(const char *s)
{
    if (!s) return NULL;
    size_t n = strlen(s) + 1;
    char *copy = malloc(n);
    if (copy) memcpy(copy, s, n);
    return copy;
}

static int node_index(const char *node)
{
    if (!node) return -1;
    for (int i = 0; i < 6; ++i)
        if (strcmp(node_ids[i], node) == 0) return i;
    return -1;
}

static const char **aliases_for_node(int index)
{
    switch (index) {
        case 1: return node2_aliases;
        case 2: return node3_aliases;
        case 3: return node4_aliases;
        case 4: return node5_aliases;
        case 5: return node6_aliases;
        default: return NULL;
    }
}

static size_t job_weight_bytes(const char *script_path, size_t target_langs_count)
{
    struct stat st;
    if (stat(script_path, &st) != 0) return 0;
    return (size_t)st.st_size * target_langs_count;
}

const char *get_job_weight(const char *script_path, size_t target_langs_count)
{
    struct stat st;
    if (stat(script_path, &st) != 0) return "medium";

    size_t total_work = job_weight_bytes(script_path, target_langs_count);
    if (total_work > 50000) return "heavy";
    if (total_work > 10000) return "medium";
    return "light";
}

/* Minimal JSON tree parser used for the OpenClaw status response. */
typedef enum {
    JSON_NULL, JSON_BOOL, JSON_NUMBER, JSON_STRING, JSON_ARRAY, JSON_OBJECT
} JsonType;

typedef struct JsonValue {
    JsonType type;
    char *text;
    char *key;
    struct JsonValue **children;
    size_t count;
} JsonValue;

typedef struct {
    const char *s;
    size_t pos;
} JsonParser;

static void json_free(JsonValue *v)
{
    if (!v) return;
    for (size_t i = 0; i < v->count; ++i) json_free(v->children[i]);
    free(v->children);
    free(v->text);
    free(v->key);
    free(v);
}

static void json_skip_ws(JsonParser *p)
{
    while (p->s[p->pos] && isspace((unsigned char)p->s[p->pos])) ++p->pos;
}

static char *json_parse_string(JsonParser *p)
{
    if (p->s[p->pos] != '"') return NULL;
    ++p->pos;
    size_t cap = 32, len = 0;
    char *out = malloc(cap);
    if (!out) return NULL;

    while (p->s[p->pos] && p->s[p->pos] != '"') {
        unsigned char c = (unsigned char)p->s[p->pos++];
        if (c == '\\') {
            c = (unsigned char)p->s[p->pos++];
            if (!c) break;
            switch (c) {
                case '"': case '\\': case '/': break;
                case 'b': c = '\b'; break;
                case 'f': c = '\f'; break;
                case 'n': c = '\n'; break;
                case 'r': c = '\r'; break;
                case 't': c = '\t'; break;
                case 'u': {
                    unsigned int code = 0;
                    for (int i = 0; i < 4 && p->s[p->pos]; ++i) {
                        char h = p->s[p->pos++];
                        code <<= 4;
                        if (h >= '0' && h <= '9') code |= (unsigned)(h - '0');
                        else if (h >= 'a' && h <= 'f') code |= (unsigned)(h - 'a' + 10);
                        else if (h >= 'A' && h <= 'F') code |= (unsigned)(h - 'A' + 10);
                    }
                    if (code < 0x80) c = (unsigned char)code;
                    else c = '?';
                    break;
                }
                default: break;
            }
        }
        if (len + 2 > cap) {
            cap *= 2;
            char *next = realloc(out, cap);
            if (!next) { free(out); return NULL; }
            out = next;
        }
        out[len++] = (char)c;
    }

    if (p->s[p->pos] != '"') { free(out); return NULL; }
    ++p->pos;
    out[len] = '\0';
    return out;
}

static JsonValue *json_new(JsonType type)
{
    JsonValue *v = calloc(1, sizeof(*v));
    if (v) v->type = type;
    return v;
}

static int json_add_child(JsonValue *parent, JsonValue *child)
{
    JsonValue **next = realloc(parent->children, (parent->count + 1) * sizeof(*next));
    if (!next) return 0;
    parent->children = next;
    parent->children[parent->count++] = child;
    return 1;
}

static JsonValue *json_parse_value(JsonParser *p);

static JsonValue *json_parse_array(JsonParser *p)
{
    JsonValue *v = json_new(JSON_ARRAY);
    if (!v) return NULL;
    ++p->pos;
    json_skip_ws(p);
    if (p->s[p->pos] == ']') { ++p->pos; return v; }

    for (;;) {
        json_skip_ws(p);
        JsonValue *child = json_parse_value(p);
        if (!child || !json_add_child(v, child)) {
            json_free(child); json_free(v); return NULL;
        }
        json_skip_ws(p);
        if (p->s[p->pos] == ']') { ++p->pos; return v; }
        if (p->s[p->pos] != ',') { json_free(v); return NULL; }
        ++p->pos;
    }
}

static JsonValue *json_parse_object(JsonParser *p)
{
    JsonValue *v = json_new(JSON_OBJECT);
    if (!v) return NULL;
    ++p->pos;
    json_skip_ws(p);
    if (p->s[p->pos] == '}') { ++p->pos; return v; }

    for (;;) {
        json_skip_ws(p);
        char *key = json_parse_string(p);
        if (!key) { json_free(v); return NULL; }
        json_skip_ws(p);
        if (p->s[p->pos] != ':') { free(key); json_free(v); return NULL; }
        ++p->pos;
        json_skip_ws(p);
        JsonValue *child = json_parse_value(p);
        if (!child) { free(key); json_free(v); return NULL; }
        child->key = key;
        if (!json_add_child(v, child)) { json_free(child); json_free(v); return NULL; }
        json_skip_ws(p);
        if (p->s[p->pos] == '}') { ++p->pos; return v; }
        if (p->s[p->pos] != ',') { json_free(v); return NULL; }
        ++p->pos;
    }
}

static JsonValue *json_parse_value(JsonParser *p)
{
    json_skip_ws(p);
    char c = p->s[p->pos];
    if (c == '{') return json_parse_object(p);
    if (c == '[') return json_parse_array(p);
    if (c == '"') {
        JsonValue *v = json_new(JSON_STRING);
        if (!v) return NULL;
        v->text = json_parse_string(p);
        if (!v->text) { json_free(v); return NULL; }
        return v;
    }

    const char *start = p->s + p->pos;
    JsonType type;
    if (strncmp(start, "true", 4) == 0) { type = JSON_BOOL; p->pos += 4; }
    else if (strncmp(start, "false", 5) == 0) { type = JSON_BOOL; p->pos += 5; }
    else if (strncmp(start, "null", 4) == 0) { type = JSON_NULL; p->pos += 4; }
    else {
        type = JSON_NUMBER;
        while (p->s[p->pos] &&
               (isdigit((unsigned char)p->s[p->pos]) ||
                strchr("-+.eE", p->s[p->pos]) != NULL))
            ++p->pos;
        if (p->s + p->pos == start) return NULL;
    }

    JsonValue *v = json_new(type);
    if (!v) return NULL;
    size_t n = (size_t)((p->s + p->pos) - start);
    v->text = malloc(n + 1);
    if (!v->text) { json_free(v); return NULL; }
    memcpy(v->text, start, n);
    v->text[n] = '\0';
    return v;
}

static JsonValue *json_object_get(const JsonValue *object, const char *key)
{
    if (!object || object->type != JSON_OBJECT) return NULL;
    for (size_t i = 0; i < object->count; ++i)
        if (object->children[i]->key && strcmp(object->children[i]->key, key) == 0)
            return object->children[i];
    return NULL;
}

static bool alias_matches(int index, const char *name)
{
    const char **aliases = aliases_for_node(index);
    if (!aliases || !name) return false;

    char *lower = duplicate_string(name);
    if (!lower) return false;
    for (char *p = lower; *p; ++p) *p = (char)tolower((unsigned char)*p);

    bool matched = false;
    for (size_t i = 0; aliases[i]; ++i) {
        if (strcmp(lower, aliases[i]) == 0) { matched = true; break; }
    }
    free(lower);
    return matched;
}

static bool *fetch_node_status(void)
{
    int pipefd[2];
    if (pipe(pipefd) != 0) return NULL;

    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]); close(pipefd[1]);
        return NULL;
    }
    if (pid == 0) {
        close(pipefd[0]);
        dup2(pipefd[1], STDOUT_FILENO);
        close(pipefd[1]);
        execlp("openclaw", "openclaw", "nodes", "status", "--json", (char *)NULL);
        _exit(127);
    }

    close(pipefd[1]);
    int flags = fcntl(pipefd[0], F_GETFL, 0);
    if (flags >= 0) fcntl(pipefd[0], F_SETFL, flags | O_NONBLOCK);

    size_t cap = 4096, len = 0;
    char *output = malloc(cap);
    if (!output) {
        close(pipefd[0]); kill(pid, SIGKILL); waitpid(pid, NULL, 0); return NULL;
    }

    struct pollfd pfd = { .fd = pipefd[0], .events = POLLIN | POLLHUP };
    int elapsed = 0;
    bool failed = false;
    for (;;) {
        int pr = poll(&pfd, 1, 100);
        elapsed += 100;
        if (pr < 0 && errno != EINTR) { failed = true; break; }

        for (;;) {
            if (len + 2048 + 1 > cap) {
                cap *= 2;
                char *next = realloc(output, cap);
                if (!next) { failed = true; break; }
                output = next;
            }
            ssize_t n = read(pipefd[0], output + len, cap - len - 1);
            if (n > 0) len += (size_t)n;
            else if (n == 0) goto output_done;
            else if (errno == EAGAIN || errno == EWOULDBLOCK) break;
            else if (errno == EINTR) continue;
            else goto output_done;
        }
        if (failed || elapsed >= 10000) break;
        if (pr == 0) {
            int status;
            pid_t r = waitpid(pid, &status, WNOHANG);
            if (r == pid) {
                while (read(pipefd[0], output + len, cap - len - 1) > 0)
                    len = strlen(output);
                goto output_done;
            }
        }
    }

    if (elapsed >= 10000) failed = true;
    if (failed) kill(pid, SIGKILL);

output_done:
    close(pipefd[0]);
    int status = 0;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
    output[len] = '\0';

    if (failed || !WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        free(output);
        return NULL;
    }

    JsonParser parser = { .s = output, .pos = 0 };
    JsonValue *root = json_parse_value(&parser);
    free(output);
    if (!root || root->type != JSON_OBJECT) { json_free(root); return NULL; }

    JsonValue *nodes = json_object_get(root, "nodes");
    if (!nodes || nodes->type != JSON_ARRAY) { json_free(root); return NULL; }

    bool *states = calloc(6, sizeof(bool));
    if (!states) { json_free(root); return NULL; }

    for (size_t i = 0; i < nodes->count; ++i) {
        JsonValue *item = nodes->children[i];
        if (!item || item->type != JSON_OBJECT) continue;

        JsonValue *connected = json_object_get(item, "connected");
        if (!connected || connected->type != JSON_BOOL ||
            !connected->text || strcmp(connected->text, "true") != 0)
            continue;

        const char *fields[] = {"displayName", "nodeId", "remoteIp"};
        for (size_t f = 0; f < 3; ++f) {
            JsonValue *value = json_object_get(item, fields[f]);
            if (value && value->type == JSON_STRING) {
                for (int n = 1; n < 6; ++n)
                    if (alias_matches(n, value->text)) states[n] = true;
            }
        }
    }
    states[0] = true;
    json_free(root);
    return states;
}

char *select_node(const char *job_weight)
{
    static const char *heavy[] = {"node1", "node2", "node5", "node6"};
    static const char *medium[] = {"node1", "node2", "node3", "node6"};
    static const char *light[] = {"node2", "node1", "node3", "node4"};
    const char **preferred;
    size_t count;

    if (job_weight && strcmp(job_weight, "heavy") == 0) {
        preferred = heavy; count = sizeof(heavy) / sizeof(heavy[0]);
    } else if (job_weight && strcmp(job_weight, "medium") == 0) {
        preferred = medium; count = sizeof(medium) / sizeof(medium[0]);
    } else if (job_weight && strcmp(job_weight, "light") == 0) {
        preferred = light; count = sizeof(light) / sizeof(light[0]);
    } else {
        fprintf(stderr, "ValueError: Unknown job weight: %s\n",
                job_weight ? job_weight : "");
        return NULL;
    }

    bool *states = fetch_node_status();
    if (!states) return NULL;
    char *selected = NULL;
    for (size_t i = 0; i < count; ++i) {
        int index = node_index(preferred[i]);
        if (index >= 0 && states[index]) {
            selected = duplicate_string(preferred[i]);
            break;
        }
    }
    free(states);
    return selected;
}

bool check_node_available(const char *node_id)
{
    int index = node_index(node_id);
    if (index < 0) return false;
    bool *states = fetch_node_status();
    if (!states) return false;
    bool available = states[index];
    free(states);
    return available;
}

static void make_uuid(char output[37])
{
    unsigned char bytes[16];
    int fd = open("/dev/urandom", O_RDONLY);
    ssize_t got = fd >= 0 ? read(fd, bytes, sizeof(bytes)) : -1;
    if (fd >= 0) close(fd);

    if (got != (ssize_t)sizeof(bytes)) {
        srand((unsigned int)(time(NULL) ^ getpid()));
        for (size_t i = 0; i < sizeof(bytes); ++i)
            bytes[i] = (unsigned char)(rand() & 0xff);
    }

    bytes[6] = (unsigned char)((bytes[6] & 0x0f) | 0x40);
    bytes[8] = (unsigned char)((bytes[8] & 0x3f) | 0x80);
    snprintf(output, 37,
             "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
             bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5],
             bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11],
             bytes[12], bytes[13], bytes[14], bytes[15]);
}

static char *path_to_string(const char *path)
{
    return duplicate_string(path ? path : "");
}

DispatchResult *dispatch(const char *job_script,
                         const char **target_langs,
                         size_t target_langs_count,
                         const char *source_text,
                         const char *source_language)
{
    if (!target_langs) {
        static const char *defaults[] = {"perl5"};
        target_langs = defaults;
        target_langs_count = 1;
    }

    const char *weight = get_job_weight(job_script, target_langs_count);
    char *selected_node = select_node(weight);
    DispatchResult *result = calloc(1, sizeof(*result));
    if (!result) { free(selected_node); return NULL; }

    result->job = path_to_string(job_script);
    result->weight = duplicate_string(weight);
    result->selected_node = selected_node;
    result->status = duplicate_string(selected_node ? "selected" : "unavailable");
    result->target_langs_count = target_langs_count;
    result->translation_jobs_count = target_langs_count;
    result->target_langs = calloc(target_langs_count, sizeof(char *));
    result->translation_jobs = calloc(target_langs_count, sizeof(TranslationJob));

    if (!result->job || !result->weight || !result->status ||
        (target_langs_count && (!result->target_langs || !result->translation_jobs))) {
        free_dispatch_result(result);
        return NULL;
    }

    for (size_t i = 0; i < target_langs_count; ++i) {
        result->target_langs[i] = duplicate_string(target_langs[i]);
        TranslationJob *job = &result->translation_jobs[i];
        char uuid[37];
        make_uuid(uuid);
        job->job_id = duplicate_string(uuid);
        job->source = path_to_string(job_script);
        job->target_language = duplicate_string(target_langs[i]);
        job->selected_node = duplicate_string(selected_node);
        job->source_text = duplicate_string(source_text);
        job->source_language = duplicate_string(source_language);
        if (!result->target_langs[i] || !job->job_id || !job->source ||
            !job->target_language || (selected_node && !job->selected_node)) {
            free_dispatch_result(result);
            return NULL;
        }
    }
    return result;
}

void free_dispatch_result(DispatchResult *result)
{
    if (!result) return;
    free(result->job);
    free(result->weight);
    free(result->selected_node);
    free(result->status);
    for (size_t i = 0; i < result->target_langs_count; ++i)
        free(result->target_langs ? result->target_langs[i] : NULL);
    free(result->target_langs);
    for (size_t i = 0; i < result->translation_jobs_count; ++i) {
        TranslationJob *job = &result->translation_jobs[i];
        free(job->job_id);
        free(job->source);
        free(job->target_language);
        free(job->selected_node);
        free(job->source_text);
        free(job->source_language);
    }
    free(result->translation_jobs);
    free(result);
}

const char *execute_translation(const TranslationJob *job,
                                TranslationTransport transport,
                                void *context,
                                char *error,
                                size_t error_size)
{
    if (!job || !job->selected_node || !transport) {
        snprintf(error, error_size,
                 "no verified node or authorized translation transport");
        return NULL;
    }

    const TranslationResponse *response = transport(job, context);
    if (!response) {
        snprintf(error, error_size, "invalid transport response");
        return NULL;
    }
    if (!response->job_id || !response->selected_node || !response->target_language ||
        strcmp(response->job_id, job->job_id ? job->job_id : "") != 0 ||
        strcmp(response->selected_node, job->selected_node) != 0 ||
        strcmp(response->target_language, job->target_language ? job->target_language : "") != 0) {
        snprintf(error, error_size, "transport response does not match job");
        return NULL;
    }
    if (!response->status || strcmp(response->status, "ok") != 0 ||
        !response->code || strspn(response->code, " \t\r\n") == strlen(response->code)) {
        snprintf(error, error_size, "translation did not complete with code");
        return NULL;
    }
    return response->code;
}

int gateway_pass_limit(const char *node,
                       bool available,
                       const char *device,
                       const char *current,
                       bool busy_is_integer,
                       int busy)
{
    if (node_index(node) < 0 || !available) return 0;
    if (!device || !*device || !current || strcmp(device, current) != 0 ||
        !busy_is_integer || busy < 0)
        return 0;
    int limit = 4 - busy;
    return limit > 0 ? limit : 0;
}

static char **split_languages(const char *text, size_t *count)
{
    *count = 0;
    if (!text) return NULL;
    char *copy = duplicate_string(text);
    if (!copy) return NULL;

    size_t capacity = 4;
    char **items = malloc(capacity * sizeof(char *));
    if (!items) { free(copy); return NULL; }

    char *start = copy;
    for (char *p = copy;; ++p) {
        if (*p == ',' || *p == '\0') {
            char saved = *p;
            *p = '\0';
            if (*count == capacity) {
                capacity *= 2;
                char **next = realloc(items, capacity * sizeof(char *));
                if (!next) {
                    for (size_t i = 0; i < *count; ++i) free(items[i]);
                    free(items); free(copy); return NULL;
                }
                items = next;
            }
            items[(*count)++] = duplicate_string(start);
            if (!items[*count - 1]) {
                for (size_t i = 0; i + 1 < *count; ++i) free(items[i]);
                free(items); free(copy); return NULL;
            }
            if (!saved) break;
            start = p + 1;
        }
    }

    free(copy);
    return items;
}

static void free_languages(char **languages, size_t count)
{
    if (!languages) return;
    for (size_t i = 0; i < count; ++i) free(languages[i]);
    free(languages);
}

static void print_usage(const char *program)
{
    fprintf(stderr,
            "usage: %s --job JOB [--langs LANGS] [--weight {light,medium,heavy}] [--execute]\n",
            program);
}

int main(int argc, char **argv)
{
    const char *job_argument = NULL;
    const char *langs_argument = "perl5";
    const char *forced_weight = NULL;
    bool execute = false;

    static const struct option options[] = {
        {"job", required_argument, NULL, 'j'},
        {"langs", required_argument, NULL, 'l'},
        {"weight", required_argument, NULL, 'w'},
        {"execute", no_argument, NULL, 'x'},
        {NULL, 0, NULL, 0}
    };

    int option;
    while ((option = getopt_long(argc, argv, "j:l:w:x", options, NULL)) != -1) {
        switch (option) {
            case 'j': job_argument = optarg; break;
            case 'l': langs_argument = optarg; break;
            case 'w': forced_weight = optarg; break;
            case 'x': execute = true; break;
            default: print_usage(argv[0]); return 2;
        }
    }

    if (!job_argument) {
        print_usage(argv[0]);
        return 2;
    }
    if (forced_weight &&
        strcmp(forced_weight, "light") != 0 &&
        strcmp(forced_weight, "medium") != 0 &&
        strcmp(forced_weight, "heavy") != 0) {
        fprintf(stderr, "invalid choice: '%s' (choose from light, medium, heavy)\n",
                forced_weight);
        return 2;
    }

    struct stat st;
    if (stat(job_argument, &st) != 0) {
        printf("❌ Job not found: %s\n", job_argument);
        return 1;
    }

    size_t language_count = 0;
    char **languages = split_languages(langs_argument, &language_count);
    if (!languages) {
        fprintf(stderr, "failed to allocate target languages\n");
        return 1;
    }

    const char *weight = forced_weight ? forced_weight :
                         get_job_weight(job_argument, language_count);
    char *selected_node = select_node(weight);

    printf("📦 Job Dispatch Information\n");
    for (int i = 0; i < 50; ++i) putchar('=');
    putchar('\n');
    printf("Job: %s\n", job_argument);
    printf("Size: %lld bytes\n", (long long)st.st_size);
    printf("Target langs: ");
    for (size_t i = 0; i < language_count; ++i) {
        if (i) printf(", ");
        printf("%s", languages[i]);
    }
    printf("\nJob weight: %s\n", weight);
    printf("Selected node: %s\n", selected_node ? selected_node : "None");
    for (int i = 0; i < 50; ++i) putchar('=');
    putchar('\n');

    int return_code = 0;
    if (execute) {
        printf("\nTranslation dispatch on %s is not implemented.\n",
               selected_node ? selected_node : "None");
        return_code = 1;
    } else {
        printf("\n💡 To execute: %s --job %s --execute\n", argv[0], job_argument);
    }

    free(selected_node);
    free_languages(languages, language_count);
    return return_code;
}
