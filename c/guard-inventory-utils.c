// abstraction-provenance: {"artifact_sha256": "9275aa47d873769aee66a7f8fa31a2bd30585881b1f2fda05a86dd93146d121d", "source_sha256": "f01a1a7ac46054c631b27d8f3e127238ed7417a0fe38ecb59857573bd355603f", "target_language": "c"}
// guard-inventory-utils.mjs — portiert nach c
// Quelle: javascript, Manager: guard-inventory-utils.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <errno.h>
#include <dirent.h>
#include <unistd.h>
#include <limits.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

// Hilfsfunktionen fuer String-Management
typedef struct {
    char *data;
    size_t len;
    size_t cap;
} String;

static String make_string(size_t cap) {
    String s;
    s.data = (char *)malloc(cap + 1);
    s.len = 0;
    s.cap = cap;
    if (s.data) s.data[0] = '\0';
    return s;
}

static void free_string(String *s) {
    free(s->data);
    s->data = NULL;
    s->len = s->cap = 0;
}

static int string_append(String *s, const char *str) {
    size_t l = strlen(str);
    if (s->len + l > s->cap) {
        size_t new_cap = s->cap ? s->cap * 2 : 64;
        while (new_cap < s->len + l) new_cap *= 2;
        char *new_data = (char *)realloc(s->data, new_cap + 1);
        if (!new_data) return -1;
        s->data = new_data;
        s->cap = new_cap;
    }
    memcpy(s->data + s->len, str, l + 1);
    s->len += l;
    return 0;
}

static int string_append_char(String *s, char c) {
    if (s->len + 1 > s->cap) {
        size_t new_cap = s->cap ? s->cap * 2 : 64;
        char *new_data = (char *)realloc(s->data, new_cap + 1);
        if (!new_data) return -1;
        s->data = new_data;
        s->cap = new_cap;
    }
    s->data[s->len++] = c;
    s->data[s->len] = '\0';
    return 0;
}

// Einfache Path-Operationen
static void normalize_path(const char *repo_root, const char *file_path, String *out) {
    // Einfache Implementierung: relativen Pfad berechnen und '/' als Separator nutzen
    // Hinweis: Dies ist eine vereinfachte Version ohne vollstaendige Pfadnormalisierung
    // fuer den Zweck der Uebersetzung. In einer echten Anwendung sollte realpath() oder
    // eine vergleichbare Bibliothek verwendet werden.
    size_t repo_len = strlen(repo_root);
    size_t file_len = strlen(file_path);

    // Pruefen, ob file_path mit repo_root beginnt
    if (strncmp(repo_root, file_path, repo_len) == 0) {
        const char *rel = file_path + repo_len;
        // Ueberspringe fuehrenden Pfadseparator
        while (*rel == '/' || *rel == '\\') rel++;
        // Ersetze Backslashes durch Forward slashes
        for (size_t i = 0; rel[i]; i++) {
            if (rel[i] == '\\') string_append_char(out, '/');
            else string_append_char(out, rel[i]);
        }
    } else {
        // Fallback: einfach den Dateinamen kopieren
        string_append(out, file_path);
    }
}

// Einfache JSON-Serialisierung fuer Strings
static void json_escape_string(String *out, const char *str) {
    string_append_char(out, '"');
    for (size_t i = 0; str[i]; i++) {
        char c = str[i];
        switch (c) {
            case '"': string_append(out, "\\\""); break;
            case '\\': string_append(out, "\\\\"); break;
            case '\b': string_append(out, "\\b"); break;
            case '\f': string_append(out, "\\f"); break;
            case '\n': string_append(out, "\\n"); break;
            case '\r': string_append(out, "\\r"); break;
            case '\t': string_append(out, "\\t"); break;
            default:
                if ((unsigned char)c < 0x20) {
                    char buf[8];
                    snprintf(buf, sizeof(buf), "\\u%04x", (unsigned char)c);
                    string_append(out, buf);
                } else {
                    string_append_char(out, c);
                }
        }
    }
    string_append_char(out, '"');
}

// Einfache Inventory-Entry-Struktur
typedef struct {
    char *kind;
    char *specifier;
    char *file_path;
} InventoryEntry;

static void free_inventory_entry(InventoryEntry *e) {
    free(e->kind);
    free(e->specifier);
    free(e->file_path);
}

// Globale Cache-Struktur (sehr einfach gehalten)
typedef struct {
    char **keys;
    char **values;
    size_t count;
    size_t cap;
} StringCache;

static void init_cache(StringCache *cache) {
    cache->keys = NULL;
    cache->values = NULL;
    cache->count = 0;
    cache->cap = 0;
}

static void free_cache(StringCache *cache) {
    for (size_t i = 0; i < cache->count; i++) {
        free(cache->keys[i]);
        free(cache->values[i]);
    }
    free(cache->keys);
    free(cache->values);
    cache->keys = NULL;
    cache->values = NULL;
    cache->count = cache->cap = 0;
}

static int cache_get(StringCache *cache, const char *key, char **out) {
    for (size_t i = 0; i < cache->count; i++) {
        if (strcmp(cache->keys[i], key) == 0) {
            *out = cache->values[i];
            return 1;
        }
    }
    return 0;
}

static int cache_set(StringCache *cache, const char *key, const char *value) {
    if (cache->count >= cache->cap) {
        size_t new_cap = cache->cap ? cache->cap * 2 : 16;
        char **new_keys = (char **)realloc(cache->keys, new_cap * sizeof(char *));
        char **new_values = (char **)realloc(cache->values, new_cap * sizeof(char *));
        if (!new_keys || !new_values) return -1;
        cache->keys = new_keys;
        cache->values = new_values;
        cache->cap = new_cap;
    }
    cache->keys[cache->count] = strdup(key);
    cache->values[cache->count] = strdup(value);
    if (!cache->keys[cache->count] || !cache->values[cache->count]) return -1;
    cache->count++;
    return 0;
}

// Einfache Dateioperationen
static char *read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long size = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *buf = (char *)malloc(size + 1);
    if (!buf) { fclose(f); return NULL; }
    size_t read_size = fread(buf, 1, size, f);
    buf[read_size] = '\0';
    fclose(f);
    return buf;
}

// Einfache Sortierung fuer Inventory-Entries
static int compare_strings(const void *a, const void *b) {
    return strcmp(*(const char **)a, *(const char **)b);
}

// Einfache Diff-Funktion
typedef struct {
    char **expected;
    size_t expected_count;
    char **actual;
    size_t actual_count;
    char **missing;
    size_t missing_count;
    char **unexpected;
    size_t unexpected_count;
} DiffResult;

static void free_diff_result(DiffResult *d) {
    for (size_t i = 0; i < d->missing_count; i++) free(d->missing[i]);
    for (size_t i = 0; i < d->unexpected_count; i++) free(d->unexpected[i]);
    free(d->missing);
    free(d->unexpected);
}

// Einfache Implementierung: Erstelle JSON-String fuer einen Eintrag
static void format_entry(String *out, const char *entry) {
    string_append(out, "- ");
    json_escape_string(out, entry);
}

// Hauptfunktionen
static void normalize_repo_path(const char *repo_root, const char *file_path, String *out) {
    normalize_path(repo_root, file_path, out);
}

static int resolve_repo_specifier(const char *repo_root, const char *specifier, const char *importer_file, String *out) {
    if (specifier[0] == '.') {
        // Einfache Implementierung: importer_file + specifier
        String tmp = make_string(256);
        string_append(&tmp, importer_file);
        // Entferne Dateinamen
        char *last_slash = strrchr(tmp.data, '/');
        if (!last_slash) last_slash = strrchr(tmp.data, '\\');
        if (last_slash) *last_slash = '\0';
        string_append(&tmp, "/");
        string_append(&tmp, specifier);
        normalize_repo_path(repo_root, tmp.data, out);
        free_string(&tmp);
        return 0;
    } else if (specifier[0] == '/') {
        normalize_repo_path(repo_root, specifier, out);
        return 0;
    }
    return -1; // nicht aufloesbar
}

// Einfache TypeScript-Inventory-Sammlung (simuliert)
// Hinweis: Ohne echte TypeScript-Parser-Bibliothek koennen wir hier nur simulieren.
// In einer echten Implementierung wuerde man hier einen echten Parser integrieren.
static int collect_type_script_inventory(const char **files, size_t file_count,
                                         StringCache *cache, char ***out_inventory, size_t *out_count) {
    // Simuliere leere Inventory fuer den Moment
    *out_inventory = NULL;
    *out_count = 0;
    return 0;
}

// Einfache Baseline-Check-Funktion
static int run_baseline_inventory_check(int argc, char **argv,
                                        char *(*read_expected)(void),
                                        char **(*collect_actual)(size_t *),
                                        int (*format_inventory_human)(String *, char **, size_t),
                                        int (*format_entry)(String *, const char *)) {
    int json = 0;
    for (int i = 0; i < argc; i++) {
        if (strcmp(argv[i], "--json") == 0) {
            json = 1;
            break;
        }
    }

    size_t actual_count = 0;
    char **actual = collect_actual(&actual_count);
    char *expected_str = read_expected();
    size_t expected_count = 0;
    char **expected = NULL;

    // Einfache Zerlegung von expected_str in Eintraege (durch Newlines)
    if (expected_str) {
        char *saveptr;
        char *line = strtok_r(expected_str, "\n", &saveptr);
        while (line) {
            if (line[0]) {
                expected = (char **)realloc(expected, (expected_count + 1) * sizeof(char *));
                expected[expected_count++] = strdup(line);
            }
            line = strtok_r(NULL, "\n", &saveptr);
        }
    }

    // Einfacher Diff
    DiffResult diff = {0};
    diff.expected = expected;
    diff.expected_count = expected_count;
    diff.actual = actual;
    diff.actual_count = actual_count;

    // Einfache Berechnung von missing und unexpected
    for (size_t i = 0; i < expected_count; i++) {
        int found = 0;
        for (size_t j = 0; j < actual_count; j++) {
            if (strcmp(expected[i], actual[j]) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            diff.missing = (char **)realloc(diff.missing, (diff.missing_count + 1) * sizeof(char *));
            diff.missing[diff.missing_count++] = strdup(expected[i]);
        }
    }

    for (size_t i = 0; i < actual_count; i++) {
        int found = 0;
        for (size_t j = 0; j < expected_count; j++) {
            if (strcmp(actual[i], expected[j]) == 0) {
                found = 1;
                break;
            }
        }
        if (!found) {
            diff.unexpected = (char **)realloc(diff.unexpected, (diff.unexpected_count + 1) * sizeof(char *));
            diff.unexpected[diff.unexpected_count++] = strdup(actual[i]);
        }
    }

    int matches_baseline = (diff.missing_count == 0 && diff.unexpected_count == 0);

    if (json) {
        String out = make_string(1024);
        string_append(&out, "[\n");
        for (size_t i = 0; i < actual_count; i++) {
            string_append(&out, "  ");
            json_escape_string(&out, actual[i]);
            if (i + 1 < actual_count) string_append(&out, ",");
            string_append(&out, "\n");
        }
        string_append(&out, "]\n");
        printf("%s", out.data);
        free_string(&out);
    } else {
        String out = make_string(1024);
        format_inventory_human(&out, actual, actual_count);
        printf("%s", out.data);
        free_string(&out);

        printf("%s\n",
               matches_baseline
               ? "Baseline matches."
               : "Baseline mismatch.");
        if (!matches_baseline) {
            if (diff.unexpected_count > 0) {
                printf("Unexpected entries:\n");
                for (size_t i = 0; i < diff.unexpected_count; i++) {
                    String line = make_string(256);
                    format_entry(&line, diff.unexpected[i]);
                    printf("%s\n", line.data);
                    free_string(&line);
                }
            }
            if (diff.missing_count > 0) {
                printf("Missing baseline entries:\n");
                for (size_t i = 0; i < diff.missing_count; i++) {
                    String line = make_string(256);
                    format_entry(&line, diff.missing[i]);
                    printf("%s\n", line.data);
                    free_string(&line);
                }
            }
        }
    }

    free_diff_result(&diff);
    for (size_t i = 0; i < expected_count; i++) free(expected[i]);
    free(expected);
    for (size_t i = 0; i < actual_count; i++) free(actual[i]);
    free(actual);
    free(expected_str);

    return matches_baseline ? 0 : 1;
}
