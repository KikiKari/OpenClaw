// abstraction-provenance: {"artifact_sha256": "9d2864b015d7a1cf7964849ff837b6972added85199ba4fa27f06f7c8a4d8679", "source_sha256": "1a35563a9ac05c7ac01f2cfa1445d02430af7a23fe4a7a87030918f69298febe", "target_language": "c"}
// process-warning-filter.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/process-warning-filter.mjs
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <stdbool.h>
#include <stdio.h>
#include <string.h>

typedef struct {
    const char *name;
    const char *message;
    const char *code;
} Warning;

typedef void (*WarningEmitter)(const Warning *warning, void *userdata);

static bool g_warning_filter_installed = false;
static WarningEmitter g_original_emit_warning = NULL;
static void *g_original_emit_warning_userdata = NULL;
static WarningEmitter g_current_emit_warning = NULL;
static void *g_current_emit_warning_userdata = NULL;

static void default_emit_warning(const Warning *warning, void *userdata) {
    (void)userdata;
    if (warning == NULL) {
        return;
    }
    if (warning->name != NULL && warning->code != NULL) {
        fprintf(stderr, "(%s) [%s] %s\n",
                warning->name,
                warning->code,
                warning->message != NULL ? warning->message : "");
    } else if (warning->name != NULL) {
        fprintf(stderr, "(%s) %s\n",
                warning->name,
                warning->message != NULL ? warning->message : "");
    } else {
        fprintf(stderr, "%s\n", warning->message != NULL ? warning->message : "");
    }
}

static void filtered_emit_warning(const Warning *warning, void *userdata) {
    (void)userdata;
    if (warning != NULL &&
        warning->code != NULL &&
        strcmp(warning->code, "DEP0040") == 0 &&
        warning->message != NULL &&
        strstr(warning->message, "punycode") != NULL) {
        return;
    }
    if (g_original_emit_warning != NULL) {
        g_original_emit_warning(warning, g_original_emit_warning_userdata);
    }
}

void install_process_warning_filter(void) {
    if (g_warning_filter_installed) {
        return;
    }
    if (g_current_emit_warning == NULL) {
        g_current_emit_warning = default_emit_warning;
        g_current_emit_warning_userdata = NULL;
    }
    g_original_emit_warning = g_current_emit_warning;
    g_original_emit_warning_userdata = g_current_emit_warning_userdata;
    g_current_emit_warning = filtered_emit_warning;
    g_current_emit_warning_userdata = NULL;
    g_warning_filter_installed = true;
}

void process_emit_warning(const Warning *warning) {
    if (g_current_emit_warning != NULL) {
        g_current_emit_warning(warning, g_current_emit_warning_userdata);
    } else {
        default_emit_warning(warning, NULL);
    }
}
