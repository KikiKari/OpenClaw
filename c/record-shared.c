// abstraction-provenance: {"artifact_sha256": "319cf4c0a535a90fefaccfd99c897f04a69f9b0d59bc83045c259ce51fe895b1", "source_sha256": "93e1e350c08c71489b328814af093df5f792feb11f06aa197f388bdf9cdc333a", "target_language": "c"}
// record-shared.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/record-shared.mjs
// Erzeugt: 2026-12-11 durch ABSTRACTIONS_MANAGER.py

#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <stdbool.h>

typedef enum {
    VAL_OBJECT,
    VAL_ARRAY,
    VAL_STRING,
    VAL_OTHER
} ValueType;

typedef struct Value {
    ValueType type;
    char *string;
} Value;

bool isRecord(const Value *value) {
    return value != NULL && value->type == VAL_OBJECT;
}

char *trimString(const Value *value) {
    if (value == NULL || value->type != VAL_STRING || value->string == NULL) {
        char *empty = malloc(1);
        if (empty) empty[0] = '\0';
        return empty;
    }
    const char *s = value->string;
    const char *start = s;
    while (*start && isspace((unsigned char)*start)) start++;
    const char *end = start + strlen(start);
    while (end > start && isspace((unsigned char)end[-1])) end--;
    size_t len = (size_t)(end - start);
    char *result = malloc(len + 1);
    if (!result) return NULL;
    memcpy(result, start, len);
    result[len] = '\0';
    return result;
}
