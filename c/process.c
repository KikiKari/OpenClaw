// abstraction-provenance: {"artifact_sha256": "99e9dc3ba0e58962a782f4a97676c8a5a922e899f3b75ddf4be9fa35db6ba90d", "source_sha256": "d00d873eeab51d166892e3bc7f2dd08b6f535b2c11988d1bb7bc0c123b76e82d", "target_language": "c"}
// process.go — portiert nach c
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/process.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <sys/stat.h>
#include <errno.h>
#include <ctype.h>

#ifndef _WIN32
#include <unistd.h>
#include <sys/utsname.h>
#else
#include <windows.h>
#endif

#define MAX_PATH_LEN 4096
#define MAX_LINE_LEN 4096
#define MAX_YAML_DEPTH 64
#define MAX_ENTRIES 1024

/* Forward declarations */
typedef struct {
    char *key;
    char *value;
} KVPair;

typedef struct {
    KVPair *pairs;
    size_t count;
    size_t capacity;
} KVMap;

typedef struct {
    char *cache_key;
    char *segment_id;
    char *source_path;
    char *text_hash;
    char *text;
    char *translated;
    char *provider;
    char *model;
    char *src_lang;
    char *tgt_lang;
    char *updated_at;
} TMEntry;

typedef struct {
    TMEntry *entries;
    size_t count;
    size_t capacity;
} TranslationMemory;

typedef struct {
    char *segment_id;
    char *text_hash;
    char *text;
    char *translated;
    char *cache_key;
} Segment;

/* Helper functions */
static char *trim_whitespace(char *str) {
    if (!str) return str;
    while (isspace((unsigned char)*str)) str++;
    if (*str == 0) return str;
    char *end = str + strlen(str) - 1;
    while (end > str && isspace((unsigned char)*end)) end--;
    *(end + 1) = '\0';
    return str;
}

static char *strdup_trim(const char *s) {
    if (!s) return NULL;
    char *t = trim_whitespace(strdup(s));
    return t;
}

static char *hash_text(const char *text) {
    /* Simple hash implementation - replace with real hash if needed */
    unsigned long h = 5381;
    int c;
    const char *p = text;
    while ((c = *p++))
        h = ((h << 5) + h) + c; /* h * 33 + c */
    char *res = malloc(17);
    snprintf(res, 17, "%016lx", h);
    return res;
}

static char *hash_bytes(const unsigned char *data, size_t len) {
    /* Simple hash for bytes */
    unsigned long h = 5381;
    for (size_t i = 0; i < len; i++)
        h = ((h << 5) + h) + data[i];
    char *res = malloc(17);
    snprintf(res, 17, "%016lx", h);
    return res;
}

static char *cache_namespace(void) {
    /* Placeholder: return a fixed namespace */
    return strdup("default");
}

static char *cache_key(const char *ns, const char *src, const char *tgt, const char *seg_id, const char *hash) {
    char *res = malloc(strlen(ns) + strlen(src) + strlen(tgt) + strlen(seg_id) + strlen(hash) + 10);
    sprintf(res, "%s:%s:%s:%s:%s", ns, src, tgt, seg_id, hash);
    return res;
}

static char *docs_pi_provider(void) {
    return strdup("docs-pi");
}

static char *docs_pi_model(void) {
    return strdup("docs-pi-v1");
}

static int docs_i18n_verbose_logs(void) {
    const char *env = getenv("OPENCLAW_DOCS_I18N_VERBOSE_LOGS");
    if (!env) return 0;
    char *val = strdup(env);
    for (char *p = val; *p; p++) *p = tolower((unsigned char)*p);
    int res = (strcmp(val, "1") == 0 || strcmp(val, "true") == 0 ||
               strcmp(val, "yes") == 0 || strcmp(val, "on") == 0 ||
               strcmp(val, "debug") == 0 || strcmp(val, "verbose") == 0);
    free(val);
    return res;
}

static void log_verbose(const char *fmt, ...) {
    if (!docs_i18n_verbose_logs()) return;
    va_list args;
    va_start(args, fmt);
    vprintf(fmt, args);
    va_end(args);
    printf("\n");
}

/* Minimal YAML parser for frontmatter */
static char *find_yaml_end(const char *content, size_t len) {
    const char *p = content;
    const char *end = content + len;
    int in_front = 0;
    int line_start = 1;
    while (p < end) {
        if (*p == '\n') {
            line_start = 1;
            p++;
            continue;
        }
        if (line_start && *p == '-' && p + 2 < end && p[1] == '-' && p[2] == '-') {
            if (!in_front) {
                in_front = 1;
                p += 3;
                continue;
            } else {
                return (char *)p + 3;
            }
        }
        line_start = 0;
        p++;
    }
    return NULL;
}

static int parse_yaml_value(const char *line, char **key, char **value) {
    char *colon = strchr(line, ':');
    if (!colon) return 0;
    *key = strndup(line, colon - line);
    *key = strdup_trim(*key);
    char *val_start = colon + 1;
    while (isspace((unsigned char)*val_start)) val_start++;
    if (*val_start == '"' || *val_start == '\'') {
        char quote = *val_start;
        val_start++;
        char *end_quote = strchr(val_start, quote);
        if (end_quote) {
            *value = strndup(val_start, end_quote - val_start);
        } else {
            *value = strdup(val_start);
        }
    } else {
        char *end = val_start;
        while (*end && *end != '\n' && *end != '#') end++;
        *value = strndup(val_start, end - val_start);
        *value = strdup_trim(*value);
    }
    return 1;
}

static int parse_front_matter(const char *content, size_t len, KVMap *map) {
    char *end = find_yaml_end(content, len);
    if (!end) return 0;
    size_t yaml_len = end - content;
    char *yaml = strndup(content, yaml_len);
    char *line = strtok(yaml, "\n");
    while (line) {
        char *trimmed = trim_whitespace(line);
        if (*trimmed == '#' || *trimmed == '\0') {
            line = strtok(NULL, "\n");
            continue;
        }
        char *key = NULL, *value = NULL;
        if (parse_yaml_value(trimmed, &key, &value)) {
            if (map->count >= map->capacity) {
                size_t new_cap = map->capacity ? map->capacity * 2 : 16;
                map->pairs = realloc(map->pairs, new_cap * sizeof(KVPair));
                map->capacity = new_cap;
            }
            map->pairs[map->count].key = key;
            map->pairs[map->count].value = value;
            map->count++;
        }
        line = strtok(NULL, "\n");
    }
    free(yaml);
    return 1;
}

static char *encode_front_matter(KVMap *map, const char *rel_path, const unsigned char *source, size_t source_len) {
    char *ns = cache_namespace();
    char *hash = hash_bytes(source, source_len);
    char *now = malloc(20);
    time_t t = time(NULL);
    struct tm *tm = gmtime(&t);
    strftime(now, 20, "%Y-%m-%dT%H:%M:%SZ", tm);

    char *res = malloc(1024);
    strcpy(res, "---\n");
    for (size_t i = 0; i < map->count; i++) {
        char *line = malloc(strlen(map->pairs[i].key) + strlen(map->pairs[i].value) + 4);
        sprintf(line, "%s: %s\n", map->pairs[i].key, map->pairs[i].value);
        res = realloc(res, strlen(res) + strlen(line) + 1);
        strcat(res, line);
        free(line);
    }
    char *x_i18n = malloc(1024);
    sprintf(x_i18n,
            "x-i18n:\n"
            "  source_path: %s\n"
            "  source_hash: %s\n"
            "  provider: %s\n"
            "  model: %s\n"
            "  workflow: 1\n"
            "  generated_at: %s\n",
            rel_path, hash, docs_pi_provider(), docs_pi_model(), now);
    res = realloc(res, strlen(res) + strlen(x_i18n) + 1);
    strcat(res, x_i18n);
    strcat(res, "---\n\n");
    free(ns);
    free(hash);
    free(now);
    free(x_i18n);
    return res;
}

/* Placeholder for translation functions */
static char *translate_text(void *ctx, const char *text, const char *src_lang, const char *tgt_lang) {
    /* In real implementation, this would call a translation API */
    return strdup(text);
}

static int translate_snippet(void *ctx, void *tm, const char *segment_id, const char *text,
                             const char *src_lang, const char *tgt_lang, char **out) {
    if (!text || strlen(trim_whitespace(text)) == 0) {
        *out = text ? strdup(text) : NULL;
        return 0;
    }
    char *ns = cache_namespace();
    char *hash = hash_text(text);
    char *ck = cache_key(ns, src_lang, tgt_lang, segment_id, hash);
    free(ns);
    free(hash);

    /* Check cache (simplified) */
    TranslationMemory *mem = (TranslationMemory *)tm;
    for (size_t i = 0; i < mem->count; i++) {
        if (strcmp(mem->entries[i].cache_key, ck) == 0) {
            *out = strdup(mem->entries[i].translated);
            free(ck);
            return 0;
        }
    }

    char *translated = translate_text(ctx, text, src_lang, tgt_lang);
    int should_cache = 1;

    /* Validate translation */
    char *trimmed = trim_whitespace(translated);
    if (!trimmed || strlen(trimmed) == 0) {
        log_verbose("docs-i18n: frontmatter fallback %s reason=empty translation", segment_id);
        free(translated);
        translated = strdup(text);
        should_cache = 0;
    } else {
        char *lower = strdup(trimmed);
        for (char *p = lower; *p; p++) *p = tolower((unsigned char)*p);
        if (strstr(lower, "<frontmatter>") || strstr(lower, "</frontmatter>") ||
            strstr(lower, "<body>") || strstr(lower, "</body>")) {
            log_verbose("docs-i18n: frontmatter fallback %s reason=tagged document wrapper detected", segment_id);
            free(translated);
            translated = strdup(text);
            should_cache = 0;
        } else if (strstr(trimmed, "[[[FM_")) {
            log_verbose("docs-i18n: frontmatter fallback %s reason=frontmatter marker leaked into scalar translation", segment_id);
            free(translated);
            translated = strdup(text);
            should_cache = 0;
        } else if (strstr(trimmed, "\n---\n") || strncmp(trimmed, "---\n", 4) == 0) {
            log_verbose("docs-i18n: frontmatter fallback %s reason=yaml document boundary detected", segment_id);
            free(translated);
            translated = strdup(text);
            should_cache = 0;
        } else {
            size_t src_len = strlen(trim_whitespace(text));
            size_t tgt_len = strlen(trimmed);
            if (src_len > 0) {
                size_t limit = src_len * 8 + 256;
                if (limit < 512) limit = 512;
                if (tgt_len > limit) {
                    log_verbose("docs-i18n: frontmatter fallback %s reason=unexpected size expansion source=%zu translated=%zu", segment_id, src_len, tgt_len);
                    free(translated);
                    translated = strdup(text);
                    should_cache = 0;
                }
            }
            const char *keys[] = {"title:", "summary:", "read_when:"};
            for (int i = 0; i < 3; i++) {
                if (strstr(lower, keys[i]) == lower || strstr(lower, "\n" keys[i]) != NULL) {
                    log_verbose("docs-i18n: frontmatter fallback %s reason=frontmatter key leaked into scalar translation", segment_id);
                    free(translated);
                    translated = strdup(text);
                    should_cache = 0;
                    break;
                }
            }
        }
        free(lower);
    }

    if (should_cache) {
        TMEntry entry;
        entry.cache_key = strdup(ck);
        entry.segment_id = strdup(segment_id);
        entry.source_path = strdup(segment_id);
        entry.text_hash = strdup(hash_text(text));
        entry.text = strdup(text);
        entry.translated = strdup(translated);
        entry.provider = strdup(docs_pi_provider());
        entry.model = strdup(docs_pi_model());
        entry.src_lang = strdup(src_lang);
        entry.tgt_lang = strdup(tgt_lang);
        entry.updated_at = malloc(20);
        time_t t = time(NULL);
        struct tm *tm = gmtime(&t);
        strftime(entry.updated_at, 20, "%Y-%m-%dT%H:%M:%SZ", tm);

        if (mem->count >= mem->capacity) {
            size_t new_cap = mem->capacity ? mem->capacity * 2 : 16;
            mem->entries = realloc(mem->entries, new_cap * sizeof(TMEntry));
            mem->capacity = new_cap;
        }
        mem->entries[mem->count++] = entry;
    }

    free(ck);
    *out = translated;
    return 0;
}

static int translate_front_matter(void *ctx, void *tm, KVMap *map, const char *rel_path, const char *src_lang, const char *tgt_lang) {
    if (map->count == 0) return 0;

    for (size_t i = 0; i < map->count; i++) {
        if (strcmp(map->pairs[i].key, "summary") == 0) {
            if (docs_i18n_verbose_logs()) {
                log_verbose("docs-i18n: frontmatter start %s field=summary bytes=%zu", rel_path, strlen(map->pairs[i].value));
            }
            char *translated = NULL;
            translate_snippet(ctx, tm, (char *)rel_path ":frontmatter:summary", map->pairs[i].value, src_lang, tgt_lang, &translated);
            free(map->pairs[i].value);
            map->pairs[i].value = translated;
            if (docs_i18n_verbose_logs()) {
                log_verbose("docs-i18n: frontmatter done %s field=summary out_bytes=%zu", rel_path, translated ? strlen(translated) : 0);
            }
        } else if (strcmp(map->pairs[i].key, "title") == 0) {
            if (docs_i18n_verbose_logs()) {
                log_verbose("docs-i18n: frontmatter start %s field=title bytes=%zu", rel_path, strlen(map->pairs[i].value));
            }
            char *translated = NULL;
            translate_snippet(ctx, tm, (char *)rel_path ":frontmatter:title", map->pairs[i].value, src_lang, tgt_lang, &translated);
            free(map->pairs[i].value);
            map->pairs[i].value = translated;
            if (docs_i18n_verbose_logs()) {
                log_verbose("docs-i18n: frontmatter done %s field=title out_bytes=%zu", rel_path, translated ? strlen(translated) : 0);
            }
        } else if (strcmp(map->pairs[i].key, "read_when") == 0) {
            /* In simplified version, treat read_when as a single string list */
            /* In real implementation, parse YAML list */
            if (docs_i18n_verbose_logs()) {
                log_verbose("docs-i18n: frontmatter start %s field=read_when bytes=%zu", rel_path, strlen(map->pairs[i].value));
            }
            char *translated = NULL;
            translate_snippet(ctx, tm, (char *)rel_path ":frontmatter:read_when", map->pairs[i].value, src_lang, tgt_lang, &translated);
            free(map->pairs[i].value);
            map->pairs[i].value = translated;
            if (docs_i18n_verbose_logs()) {
                log_verbose("docs-i18n: frontmatter done %s field=read_when out_bytes=%zu", rel_path, translated ? strlen(translated) : 0);
            }
        }
    }
    return 0;
}

static int split_front_matter(const char *content, char **front, char **body) {
    if (strncmp(content, "---", 3) != 0) {
        *front = NULL;
        *body = strdup(content);
        return 0;
    }
    char *end = find_yaml_end(content, strlen(content));
    if (!end) {
        *front = NULL;
        *body = strdup(content);
        return 0;
    }
    size_t yaml_len = end - content;
    *front = strndup(content, yaml_len);
    *body = strdup(end);
    if (**body == '\n') {
        (*body)++;
    }
    return 1;
}

static int resolve_docs_path(const char *docs_root, const char *file_path, char **abs_path, char **rel_path) {
    char *full = malloc(strlen(docs_root) + strlen(file_path) + 2);
    sprintf(full, "%s/%s", docs_root, file_path);
    *abs_path = full;
    *rel_path = strdup(file_path);
    return 0;
}

static int process_file(void *ctx, void *tm, const char *docs_root, const char *file_path,
                        const char *src_lang, const char *tgt_lang, int *success, char **out_path, char **err_msg) {
    char *abs_path = NULL, *rel_path = NULL;
    resolve_docs_path(docs_root, file_path, &abs_path, &rel_path);

    FILE *f = fopen(abs_path, "rb");
    if (!f) {
        *err_msg = malloc(256);
        snprintf(*err_msg, 256, "Failed to open file %s: %s", abs_path, strerror(errno));
        *success = 0;
        free(abs_path);
        free(rel_path);
        return -1;
    }

    fseek(f, 0, SEEK_END);
    long size = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *content = malloc(size + 1);
    fread(content, 1, size, f);
    fclose(f);
    content[size] = '\0';

    char *front_matter = NULL, *body = NULL;
    split_front_matter(content, &front_matter, &body);
    free(content);

    KVMap front_data = {NULL, 0, 0};
    if (front_matter && strlen(front_matter) > 0) {
        parse_front_matter(front_matter, strlen(front_matter), &front_data);
    }

    translate_front_matter(ctx, tm, &front_data, rel_path, src_lang, tgt_lang);

    /* Placeholder for HTML block translation */
    char *translated_body = strdup(body ? body : "");

    /* Placeholder for segment extraction and translation */
    /* In real implementation, extract segments, translate, and apply */

    char *output = encode_front_matter(&front_data, rel_path, (const unsigned char *)body, body ? strlen(body) : 0);
    output = realloc(output, strlen(output) + strlen(translated_body) + 1);
    strcat(output, translated_body);

    /* Create output directory */
    char *tgt_dir = malloc(strlen(docs_root) + strlen(tgt_lang) + strlen(rel_path) + 3);
    sprintf(tgt_dir, "%s/%s/%s", docs_root, tgt_lang, rel_path);
    char *last_slash = strrchr(tgt_dir, '/');
    if (last_slash) {
        *last_slash = '\0';
        mkdir(tgt_dir, 0755);
    }

    char *output_path = malloc(strlen(docs_root) + strlen(tgt_lang) + strlen(rel_path) + 3);
    sprintf(output_path, "%s/%s/%s", docs_root, tgt_lang, rel_path);

    FILE *out = fopen(output_path, "wb");
    if (!out) {
        *err_msg = malloc(256);
        snprintf(*err_msg, 256, "Failed to write file %s: %s", output_path, strerror(errno));
        *success = 0;
        free(output);
        free(output_path);
        free(front_matter);
        free(body);
        free(translated_body);
        free(abs_path);
        free(rel_path);
        return -1;
    }
    fwrite(output, 1, strlen(output), out);
    fclose(out);

    free(output);
    free(output_path);
    free(front_matter);
    free(body);
    free(translated_body);
    free(abs_path);
    free(rel_path);

    *success = 1;
    return 0;
}
