// abstraction-provenance: {"artifact_sha256": "2a3b6a3cb8e5eecd397bb78ee5d0a4df466dfcc414389aaeacf98410aadf25d4", "source_sha256": "d621cc235822749be89b878ff4aa2281b7b365bec6ae097309a7992a2c988600", "target_language": "c"}
// test_mobile_bridge.cjs — portiert nach c
// Quelle: javascript, Projects@TikTok-Live-Companion:plugin-source/scripts/test_mobile_bridge.cjs
// Erzeugt: 2026-12-20 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>

#ifndef PATH_MAX
#define PATH_MAX 4096
#endif

static void get_dirname(const char *path, char *out, size_t out_size) {
    strncpy(out, path, out_size);
    out[out_size - 1] = '\0';
    char *last_slash = strrchr(out, '/');
#ifdef _WIN32
    char *last_backslash = strrchr(out, '\\');
    if (last_backslash && (!last_slash || last_backslash > last_slash)) {
        last_slash = last_backslash;
    }
#endif
    if (last_slash) {
        *last_slash = '\0';
    } else {
        strcpy(out, ".");
    }
}

static void join_path(char *out, size_t out_size, const char *a, const char *b) {
    size_t len = strlen(a);
    if (len > 0 && a[len - 1] == '/') {
        snprintf(out, out_size, "%s%s", a, b);
    } else {
        snprintf(out, out_size, "%s/%s", a, b);
    }
}

static char *read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) {
        fprintf(stderr, "Error: cannot open file %s\n", path);
        perror("fopen");
        exit(1);
    }
    fseek(f, 0, SEEK_END);
    long size = ftell(f);
    if (size < 0) {
        perror("ftell");
        exit(1);
    }
    fseek(f, 0, SEEK_SET);
    char *buf = malloc((size_t)size + 1);
    if (!buf) {
        perror("malloc");
        exit(1);
    }
    size_t n = fread(buf, 1, (size_t)size, f);
    if (n != (size_t)size) {
        perror("fread");
        exit(1);
    }
    buf[size] = '\0';
    fclose(f);
    return buf;
}

int main(int argc, char *argv[]) {
    if (argc < 1) return 1;

    char exe_dir[PATH_MAX];
    get_dirname(argv[0], exe_dir, sizeof(exe_dir));

    char root[PATH_MAX];
    snprintf(root, sizeof(root), "%s/..", exe_dir);

    char bridgePath[PATH_MAX];
    join_path(bridgePath, sizeof(bridgePath), root, "mobile-shared/webview-bridge.js");

    char *source = read_file(bridgePath);

    const char *required[] = {
        "location.hostname !== \"www.tiktok.com\"",
        "root.top === root",
        "if (!isTop) return",
        "MAX_MESSAGE_BYTES = 64 * 1024",
        "MAX_AUDIO_SECONDS = 12",
        "QUICK_RECOVER_RELOAD_COOLDOWN_MS = 400",
        "ALLOWED_COMMANDS",
        "\"set-auto-reconnect\"",
        "\"set-limiter\"",
        "\"scan-recommendations\"",
        "\"cancel-recommendation-scan\"",
        "MAX_MEDIA_URLS = 12",
        "const mediaUrls = new Map()",
        "emit(\"media-url\"",
        "addEventListener(\"message\"",
        "FORCE_RETURN_KEY = \"tlc-force-return\"",
        "sessionStorage.getItem(FORCE_RETURN_KEY)"
    };
    size_t num_required = sizeof(required) / sizeof(required[0]);
    for (size_t i = 0; i < num_required; i++) {
        if (!strstr(source, required[i])) {
            fprintf(stderr, "Assertion failed: source does not include: %s\n", required[i]);
            free(source);
            return 1;
        }
    }

    const char *forbidden[] = {
        ".send =",
        "document.cookie",
        "localStorage",
        "sessionStorage.clear",
        "innerHTML"
    };
    size_t num_forbidden = sizeof(forbidden) / sizeof(forbidden[0]);
    for (size_t i = 0; i < num_forbidden; i++) {
        if (strstr(source, forbidden[i])) {
            fprintf(stderr, "Assertion failed: source includes forbidden string: %s\n", forbidden[i]);
            free(source);
            return 1;
        }
    }

    const char *ios_env = getenv("TLC_IOS_ROOT");
    char ios_base[PATH_MAX];
    if (ios_env) {
        strncpy(ios_base, ios_env, sizeof(ios_base));
        ios_base[sizeof(ios_base) - 1] = '\0';
    } else {
        snprintf(ios_base, sizeof(ios_base), "%s/..", root);
    }
    char ios_copy[PATH_MAX];
    join_path(ios_copy, sizeof(ios_copy), ios_base, "mobile/ios/Resources/webview-bridge.js");

    const char *android_env = getenv("TLC_ANDROID_ROOT");
    char android_base[PATH_MAX];
    if (android_env) {
        strncpy(android_base, android_env, sizeof(android_base));
        android_base[sizeof(android_base) - 1] = '\0';
    } else {
        snprintf(android_base, sizeof(android_base), "%s/..", root);
    }
    char android_copy[PATH_MAX];
    join_path(android_copy, sizeof(android_copy), android_base, "mobile/android/app/src/main/res/raw/webview_bridge.js");

    const char *copies[] = { ios_copy, android_copy };
    for (size_t i = 0; i < 2; i++) {
        char *copy_content = read_file(copies[i]);
        if (strcmp(copy_content, source) != 0) {
            fprintf(stderr, "Bridge copy drifted: %s\n", copies[i]);
            free(copy_content);
            free(source);
            return 1;
        }
        free(copy_content);
    }

    free(source);
    printf("PASS: mobile bridge origin, main-frame, size, command, audio-duration and storage guards\n");
    return 0;
}
