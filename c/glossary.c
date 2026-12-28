// abstraction-provenance: {"artifact_sha256": "44adbd892f01d7a7573f766308abfbdcd5363ee9a528a6f97ff3a721f35883e0", "source_sha256": "969958657b3b071c8b5067af0ac0287ac68f3fbc6c5832a0339555e3a87d3357", "target_language": "c"}
// glossary.go — portiert nach c
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/glossary.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

typedef struct {
    char *source;
    char *target;
} GlossaryEntry;

typedef struct {
    GlossaryEntry *entries;
    size_t count;
    size_t capacity;
} GlossaryList;

static void init_glossary_list(GlossaryList *list) {
    list->count = 0;
    list->capacity = 0;
    list->entries = NULL;
}

static void free_glossary_list(GlossaryList *list) {
    if (list->entries != NULL) {
        for (size_t i = 0; i < list->count; i++) {
            free(list->entries[i].source);
            free(list->entries[i].target);
        }
        free(list->entries);
    }
}

static void expand_glossary_list(GlossaryList *list) {
    if (list->capacity == 0 || list->count >= list->capacity) {
        size_t new_capacity = list->capacity > 0 ? list->capacity * 2 : 16;
        GlossaryEntry *new_entries = realloc(list->entries, new_capacity * sizeof(GlossaryEntry));
        if (new_entries == NULL) {
            return;
        }
        list->entries = new_entries;
        list->capacity = new_capacity;
    }
}

static int parse_json_string(const char *json, const char **out_value, size_t *value_len) {
    const char *ptr = json;
    while (*ptr && *ptr != ':' && *ptr != ' ') ptr++;
    if (*ptr != '"') return -1;
    ptr++;
    const char *start = ptr;
    while (*ptr && *ptr != '"') {
        if (*ptr == '\\') ptr++;
        ptr++;
    }
    if (!*ptr) return -1;
    *value_len = (size_t)(ptr - start);
    *out_value = malloc(*value_len + 1);
    if (*out_value == NULL) return -1;
    memcpy(*out_value, start, *value_len);
    (*out_value)[*value_len] = '\0';
    ptr++;
    return 0;
}

static int parse_glossary_entry(const char *json, GlossaryEntry *entry) {
    const char *ptr = json;
    
    while (*ptr && *ptr != '{') ptr++;
    if (!*ptr) return -1;
    ptr++;
    
    while (*ptr && *ptr != '}') {
        if (*ptr == '"') {
            const char *key_start = ptr + 1;
            while (*ptr && *ptr != '"') ptr++;
            if (!*ptr) return -1;
            ptr++;
            
            while (*ptr && *ptr != ':') ptr++;
            if (!*ptr || *ptr != ':') return -1;
            ptr++;
            
            const char *value_start = ptr + 1;
            size_t value_len = 0;
            int result = parse_json_string(ptr, &entry->source, &value_len);
            if (result == 0) {
                ptr += value_len + 1;
            } else {
                return -1;
            }
            
            while (*ptr && *ptr != ',') ptr++;
            if (*ptr == ',') ptr++;
        }
    }
    
    return 0;
}

static int parse_glossary_array(const char *json, GlossaryList *list) {
    const char *ptr = json;
    
    while (*ptr && *ptr != '[') ptr++;
    if (!*ptr) return -1;
    ptr++;
    
    while (*ptr && *ptr != ']') {
        expand_glossary_list(list);
        if (list->entries == NULL) return -1;
        
        const char *entry_start = ptr;
        while (*ptr && *ptr != '}') ptr++;
        if (!*ptr || *ptr != '}') return -1;
        ptr++;
        
        int result = parse_glossary_entry(entry_start, &list->entries[list->count]);
        if (result == 0) {
            list->count++;
        } else {
            free_glossary_list(list);
            return -1;
        }
    }
    
    return 0;
}

GlossaryEntry *LoadGlossary(const char *path) {
    FILE *file = fopen(path, "r");
    if (file == NULL) {
        if (errno == ENOENT) {
            return NULL;
        }
        return NULL;
    }
    
    fseek(file, 0, SEEK_END);
    long file_size = ftell(file);
    fseek(file, 0, SEEK_SET);
    
    char *data = malloc((size_t)(file_size + 1));
    if (data == NULL) {
        fclose(file);
        return NULL;
    }
    
    size_t bytes_read = fread(data, 1, file_size, file);
    data[bytes_read] = '\0';
    fclose(file);
    
    GlossaryList list;
    init_glossary_list(&list);
    
    int result = parse_glossary_array(data, &list);
    free(data);
    
    if (result == 0) {
        return list.entries;
    } else {
        free_glossary_list(&list);
        return NULL;
    }
}

void FreeGlossary(GlossaryEntry *entries) {
    if (entries != NULL) {
        for (size_t i = 0; entries[i].source != NULL; i++) {
            free(entries[i].source);
            free(entries[i].target);
        }
        free(entries);
    }
}
