// abstraction-provenance: {"artifact_sha256": "e9c4f219029c05f7e4d83e516db0f73c3a1036b2b0b69229eeda120c844c62c8", "source_sha256": "6c23ff00768ce1330418c830e49267b41cc1b3cf0c85a0af4b35a0130c6bcc4f", "target_language": "c"}
// test_mobile_bridge.cjs — portiert nach c
// Quelle: javascript, Projects@TikTok-Live-Companion-iOS:plugin-source/scripts/test_mobile_bridge.cjs
// Erzeugt: 2026-12-20 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <assert.h>
#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <limits.h>

#define MAX_MESSAGE_BYTES (64 * 1024)
#define MAX_AUDIO_SECONDS 12
#define QUICK_RECOVER_RELOAD_COOLDOWN_MS 400
#define MAX_MEDIA_URLS 12

#define FORCE_RETURN_KEY "tlc-force-return"

static const char *root = NULL;
static const char *bridgePath = NULL;
static const char *source = NULL;

static int isTop;

static int read_file(const char *path, char **out) {
    FILE *f = fopen(path, "rb");
    if (!f) {
        fprintf(stderr, "Failed to open %s\n", path);
        return -1;
    }
    long size = 0;
    if (fseek(f, 0, SEEK_END) == 0) {
        size = ftell(f);
        if (size < 0) {
            fclose(f);
            return -1;
        }
    }
    char *buf = (char *)malloc(size + 1);
    if (!buf) {
        fclose(f);
        return -1;
    }
    if (fread(buf, 1, size, f) != (size_t)size) {
        fclose(f);
        free(buf);
        return -1;
    }
    buf[size] = '\0';
    fclose(f);
    *out = buf;
    return 0;
}

static int contains(const char *haystack, const char *needle) {
    return strstr(haystack, needle) != NULL;
}

static int equal_strings(const char *a, const char *b) {
    return strcmp(a, b) == 0;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <root> [bridgePath]\n", argv[0]);
        return 1;
    }
    root = argv[1];
    bridgePath = (argc > 2) ? argv[2] : NULL;

    char mobile_bridge_path[PATH_MAX];
    char android_bridge_path[PATH_MAX];
    char copy_path[PATH_MAX];
    char *source_copy = NULL;

    if (bridgePath) {
        snprintf(mobile_bridge_path, sizeof(mobile_bridge_path), "%s", bridgePath);
        if (read_file(mobile_bridge_path, &source_copy) != 0) {
            return 1;
        }
    } else {
        snprintf(mobile_bridge_path, sizeof(mobile_bridge_path), "%s/mobile-shared/webview-bridge.js", root);
        if (read_file(mobile_bridge_path, &source_copy) != 0) {
            return 1;
        }
    }

    assert(contains(source_copy, "location.hostname !== \"www.tiktok.com\""));
    assert(contains(source_copy, "root.top === root"));
    assert(contains(source_copy, "if (!isTop) return"));
    assert(contains(source_copy, "MAX_MESSAGE_BYTES = 64 * 1024"));
    assert(contains(source_copy, "MAX_AUDIO_SECONDS = 12"));
    assert(contains(source_copy, "QUICK_RECOVER_RELOAD_COOLDOWN_MS = 400"));
    assert(contains(source_copy, "ALLOWED_COMMANDS"));
    assert(contains(source_copy, "\"set-auto-reconnect\""));
    assert(contains(source_copy, "\"set-limiter\""));
    assert(contains(source_copy, "\"scan-recommendations\""));
    assert(contains(source_copy, "\"cancel-recommendation-scan\""));
    assert(contains(source_copy, "MAX_MEDIA_URLS = 12"));
    assert(contains(source_copy, "const mediaUrls = new Map()"));
    assert(contains(source_copy, "emit(\"media-url\""));
    assert(contains(source_copy, "addEventListener(\"message\""));
    assert(!contains(source_copy, ".send ="));
    assert(!contains(source_copy, "document.cookie"));
    assert(!contains(source_copy, "localStorage"));
    assert(contains(source_copy, "FORCE_RETURN_KEY = \"tlc-force-return\""));
    assert(contains(source_copy, "sessionStorage.getItem(FORCE_RETURN_KEY)"));
    assert(!contains(source_copy, "sessionStorage.clear"));
    assert(!contains(source_copy, "innerHTML"));

    int copy_count = 0;
    char *copies[2] = { NULL, NULL };

    char ios_path[PATH_MAX];
    char android_path[PATH_MAX];
    char env_root[PATH_MAX];
    char env_android_path[PATH_MAX];

    snprintf(ios_path, sizeof(ios_path), "%s/../mobile/ios/Resources/webview-bridge.js", root);
    copies[0] = ios_path;
    copy_count = 1;

    if (getenv("TLC_ANDROID_ROOT")) {
        snprintf(env_root, sizeof(env_root), "%s", getenv("TLC_ANDROID_ROOT"));
        snprintf(android_path, sizeof(android_path), "%s/mobile/android/app/src/main/res/raw/webview_bridge.js", env_root);
        copies[1] = android_path;
        copy_count = 2;
    }

    for (int i = 0; i < copy_count; i++) {
        char *copy = copies[i];
        char *copy_content = NULL;
        if (read_file(copy, &copy_content) != 0) {
            fprintf(stderr, "Failed to read copy: %s\n", copy);
            return 1;
        }
        if (!equal_strings(copy_content, source_copy)) {
            fprintf(stderr, "Bridge copy drifted: %s\n", copy);
            free(copy_content);
            return 1;
        }
        free(copy_content);
    }

    printf("PASS: mobile bridge origin, main-frame, size, command, audio-duration and storage guards\n");

    free(source_copy);
    return 0;
}
