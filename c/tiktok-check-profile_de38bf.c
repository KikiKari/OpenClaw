// abstraction-provenance: {"artifact_sha256": "6dd7c15be56ed31f9e6b443cc3c3ea3d2a6a13b181f35fbdac0d765b1a21f24a", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "c"}
// tiktok-check-profile.js — portiert nach c
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define MAX_OUTPUT (64U * 1024U * 1024U)

static char *iso_timestamp(void)
{
    time_t now = time(NULL);
    struct tm tm_value;
    char *result = malloc(32);

    if (!result)
        return NULL;

    if (!gmtime_r(&now, &tm_value) ||
        strftime(result, 32, "%Y-%m-%dT%H:%M:%SZ", &tm_value) == 0) {
        free(result);
        return NULL;
    }

    return result;
}

static void json_string(FILE *stream, const char *text)
{
    const unsigned char *p = (const unsigned char *)(text ? text : "");

    fputc('"', stream);
    while (*p) {
        switch (*p) {
        case '"':
            fputs("\\\"", stream);
            break;
        case '\\':
            fputs("\\\\", stream);
            break;
        case '\b':
            fputs("\\b", stream);
            break;
        case '\f':
            fputs("\\f", stream);
            break;
        case '\n':
            fputs("\\n", stream);
            break;
        case '\r':
            fputs("\\r", stream);
            break;
        case '\t':
            fputs("\\t", stream);
            break;
        default:
            if (*p < 0x20)
                fprintf(stream, "\\u%04x", (unsigned int)*p);
            else
                fputc(*p, stream);
        }
        p++;
    }
    fputc('"', stream);
}

static void print_error_json(const char *message, int include_stack)
{
    char *timestamp = iso_timestamp();

    fputs("{\"error\":true,\"message\":", stderr);
    json_string(stderr, message);
    if (include_stack) {
        fputs(",\"stack\":", stderr);
        char stack_text[1024];
        snprintf(stack_text, sizeof(stack_text),
                 "Error: %s\n    at checkLiveStatus (tiktok-check-profile.c)",
                 message);
        json_string(stderr, stack_text);
    }
    fputs(",\"timestamp\":", stderr);
    json_string(stderr, timestamp ? timestamp : "");
    fputs("}\n", stderr);
    free(timestamp);
}

static char *url_encode(const char *text)
{
    static const char hex[] = "0123456789ABCDEF";
    size_t len = strlen(text);
    char *encoded = malloc(len * 3 + 1);
    char *out = encoded;

    if (!encoded)
        return NULL;

    for (const unsigned char *p = (const unsigned char *)text; *p; p++) {
        if (isalnum(*p) || *p == '-' || *p == '_' || *p == '.' || *p == '~') {
            *out++ = (char)*p;
        } else {
            *out++ = '%';
            *out++ = hex[*p >> 4];
            *out++ = hex[*p & 15];
        }
    }
    *out = '\0';
    return encoded;
}

static char *run_browser(const char *url, const char *screenshot_path,
                         int debug, int *exit_status)
{
    int fds[2];
    pid_t child;
    char **argv;
    int argc = 0;
    char *buffer = NULL;
    size_t used = 0, capacity = 0;

    if (pipe(fds) != 0)
        return NULL;

    child = fork();
    if (child < 0) {
        close(fds[0]);
        close(fds[1]);
        return NULL;
    }

    if (child == 0) {
        const char *candidates[] = {
            "/snap/bin/chromium",
            "chromium",
            "chromium-browser",
            "google-chrome",
            "google-chrome-stable",
            NULL
        };
        char timeout_arg[] = "--timeout=30000";
        char virtual_time_arg[] = "--virtual-time-budget=13000";
        char *debug_arg = NULL;

        close(fds[0]);
        dup2(fds[1], STDOUT_FILENO);
        close(fds[1]);

        int nullfd = open("/dev/null", O_WRONLY);
        if (nullfd >= 0) {
            dup2(nullfd, STDERR_FILENO);
            close(nullfd);
        }

        argv = calloc(16, sizeof(char *));
        if (!argv)
            _exit(127);

        argv[argc++] = (char *)"chromium";
        argv[argc++] = (char *)"--headless";
        argv[argc++] = (char *)"--no-sandbox";
        argv[argc++] = (char *)"--disable-gpu";
        argv[argc++] = (char *)"--disable-dev-shm-usage";
        argv[argc++] = (char *)"--no-first-run";
        argv[argc++] = (char *)"--no-zygote";
        argv[argc++] = (char *)"--dump-dom";
        argv[argc++] = timeout_arg;
        argv[argc++] = virtual_time_arg;

        if (debug) {
            size_t n = strlen(screenshot_path) + 32;
            debug_arg = malloc(n);
            if (debug_arg) {
                snprintf(debug_arg, n, "--screenshot=%s", screenshot_path);
                argv[argc++] = debug_arg;
            }
        }

        argv[argc++] = (char *)url;
        argv[argc] = NULL;

        for (int i = 0; candidates[i]; i++) {
            if (strchr(candidates[i], '/'))
                execv(candidates[i], argv);
            else
                execvp(candidates[i], argv);
        }
        _exit(127);
    }

    close(fds[1]);

    for (;;) {
        char chunk[16384];
        ssize_t n = read(fds[0], chunk, sizeof(chunk));

        if (n < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (n == 0)
            break;

        if (used + (size_t)n + 1 > MAX_OUTPUT) {
            close(fds[0]);
            kill(child, SIGKILL);
            waitpid(child, NULL, 0);
            free(buffer);
            return NULL;
        }

        if (used + (size_t)n + 1 > capacity) {
            size_t new_capacity = capacity ? capacity * 2 : 32768;
            while (new_capacity < used + (size_t)n + 1)
                new_capacity *= 2;
            char *new_buffer = realloc(buffer, new_capacity);
            if (!new_buffer) {
                close(fds[0]);
                kill(child, SIGKILL);
                waitpid(child, NULL, 0);
                free(buffer);
                return NULL;
            }
            buffer = new_buffer;
            capacity = new_capacity;
        }

        memcpy(buffer + used, chunk, (size_t)n);
        used += (size_t)n;
    }

    close(fds[0]);

    int status = 0;
    if (waitpid(child, &status, 0) < 0) {
        free(buffer);
        return NULL;
    }

    if (!buffer) {
        buffer = calloc(1, 1);
        if (!buffer)
            return NULL;
    } else {
        buffer[used] = '\0';
    }

    *exit_status = WIFEXITED(status) ? WEXITSTATUS(status) : 128;
    return buffer;
}

static int tag_name_equal(const char *start, size_t len, const char *name)
{
    return strlen(name) == len && strncasecmp(start, name, len) == 0;
}

static const char *tag_end(const char *p)
{
    const char *end = strchr(p, '>');
    return end ? end + 1 : NULL;
}

static const char *find_scope_end(const char *marker, const char *html,
                                  const char **scope_start)
{
    const char *open = marker;
    while (open > html && *open != '<')
        open--;
    if (*open != '<')
        return NULL;

    const char *name_start = open + 1;
    while (*name_start && isspace((unsigned char)*name_start))
        name_start++;

    const char *name_end = name_start;
    while (*name_end && (isalnum((unsigned char)*name_end) ||
                         *name_end == '-' || *name_end == ':'))
        name_end++;

    if (name_end == name_start)
        return NULL;

    size_t name_len = (size_t)(name_end - name_start);
    const char *first_end = tag_end(open);
    if (!first_end)
        return NULL;

    *scope_start = open;
    int depth = 1;
    const char *p = first_end;

    while ((p = strchr(p, '<')) != NULL) {
        if (p[1] == '!' || p[1] == '?') {
            const char *end = tag_end(p);
            if (!end)
                return NULL;
            p = end;
            continue;
        }

        int closing = p[1] == '/';
        const char *tag = p + (closing ? 2 : 1);
        while (*tag && isspace((unsigned char)*tag))
            tag++;

        const char *end_name = tag;
        while (*end_name && (isalnum((unsigned char)*end_name) ||
                             *end_name == '-' || *end_name == ':'))
            end_name++;

        const char *end = tag_end(p);
        if (!end)
            return NULL;

        if (tag_name_equal(tag, (size_t)(end_name - tag), name_start)) {
            if (closing) {
                if (--depth == 0)
                    return end;
            } else {
                const char *q = end - 2;
                while (q > p && isspace((unsigned char)*q))
                    q--;
                if (*q != '/' &&
                    !tag_name_equal(tag, (size_t)(end_name - tag), "img") &&
                    !tag_name_equal(tag, (size_t)(end_name - tag), "input") &&
                    !tag_name_equal(tag, (size_t)(end_name - tag), "meta") &&
                    !tag_name_equal(tag, (size_t)(end_name - tag), "link") &&
                    !tag_name_equal(tag, (size_t)(end_name - tag), "br") &&
                    !tag_name_equal(tag, (size_t)(end_name - tag), "hr"))
                    depth++;
            }
        }
        p = end;
    }

    return NULL;
}

static int contains_live_text(const char *start, const char *end)
{
    int in_tag = 0;
    char text[4096];
    size_t used = 0;

    for (const char *p = start; p < end; p++) {
        if (*p == '<') {
            in_tag = 1;
            continue;
        }
        if (*p == '>') {
            in_tag = 0;
            if (used < sizeof(text) - 1)
                text[used++] = ' ';
            continue;
        }
        if (!in_tag && used < sizeof(text) - 1)
            text[used++] = *p;
    }
    text[used] = '\0';

    for (char *p = text; *p;) {
        while (*p && !isalpha((unsigned char)*p))
            p++;
        char *word = p;
        while (*p && isalpha((unsigned char)*p))
            p++;
        if (p - word == 4 && strncasecmp(word, "LIVE", 4) == 0)
            return 1;
    }
    return 0;
}

static int has_red_color(const char *start, const char *end)
{
    static const char *needles[] = {
        "255", "red", "rgb(254", "fe2c55", "#fe2c", "254"
    };

    size_t len = (size_t)(end - start);
    if (len > 8192)
        len = 8192;

    for (size_t i = 0; i < sizeof(needles) / sizeof(needles[0]); i++) {
        size_t n = strlen(needles[i]);
        for (size_t j = 0; j + n <= len; j++) {
            if (strncasecmp(start + j, needles[i], n) == 0)
                return 1;
        }
    }
    return 0;
}

static int has_profile_border(const char *html)
{
    const char *markers[] = {
        "data-e2e=\"avatar\"",
        "data-e2e='avatar'",
        "data-e2e=\"profile-avatar\"",
        "alt=\"profile"
    };

    for (size_t i = 0; i < sizeof(markers) / sizeof(markers[0]); i++) {
        const char *p = html;
        while ((p = strstr(p, markers[i])) != NULL) {
            const char *open = p;
            while (open > html && *open != '<')
                open--;
            const char *end = tag_end(open);
            if (end && has_red_color(open, end))
                return 1;
            if (end) {
                const char *parent_end = strchr(end, '>');
                if (parent_end && has_red_color(open, parent_end + 1))
                    return 1;
            }
            p++;
        }
    }
    return 0;
}

static int is_live_link(const char *html, const char *username)
{
    size_t n = strlen(username);
    char *needle = malloc(n + 16);
    if (!needle)
        return 0;

    snprintf(needle, n + 16, "/@%s/live", username);
    const char *p = html;
    int found = 0;

    while ((p = strstr(p, needle)) != NULL) {
        const char *a = p;
        while (a > html && *a != '<' && p - a < 512)
            a--;
        if (*a == '<' && strncasecmp(a, "<a", 2) == 0) {
            found = 1;
            break;
        }
        p++;
    }

    free(needle);
    return found;
}

static int scope_indicator(const char *html, const char *marker_name,
                           int badge_text, int class_indicator)
{
    char marker[128];
    snprintf(marker, sizeof(marker), "data-e2e=\"%s\"", marker_name);

    const char *p = html;
    while ((p = strstr(p, marker)) != NULL) {
        const char *start = NULL;
        const char *end = find_scope_end(p, html, &start);
        if (end && start) {
            if (badge_text && contains_live_text(start, end))
                return 1;
            if (class_indicator &&
                (memmem(start, (size_t)(end - start), "live-indicator", 14) ||
                 memmem(start, (size_t)(end - start), "LiveBadge", 9)))
                return 1;
            if (!badge_text && !class_indicator &&
                (strstr(start, "data-e2e=\"live-icon\"") ||
                 strstr(start, "data-e2e='live-icon'")))
                return 1;
        }
        p++;
    }
    return 0;
}

int main(int argc, char **argv)
{
    if (argc < 2 || !argv[1][0]) {
        fprintf(stderr, "Usage: tiktok-check-profile <username>\n");
        return 1;
    }

    const char *raw_username = argv[1];
    while (*raw_username == '@')
        raw_username++;

    if (!*raw_username) {
        fprintf(stderr, "Username must not be empty\n");
        return 1;
    }

    const char *limit_text = getenv("TIKTOK_MAX_LOAD_PER_CPU");
    if (limit_text && *limit_text) {
        char *endptr;
        errno = 0;
        double limit = strtod(limit_text, &endptr);
        while (*endptr && isspace((unsigned char)*endptr))
            endptr++;

        if (endptr != limit_text && *endptr == '\0' && errno != ERANGE &&
            isfinite(limit) && limit > 0) {
            double loads[3] = {0.0, 0.0, 0.0};
            getloadavg(loads, 3);
            long cpu_count = sysconf(_SC_NPROCESSORS_ONLN);
            if (cpu_count < 1)
                cpu_count = 1;

            double normalized_load = loads[0] / (double)cpu_count;
            if (normalized_load > limit) {
                fprintf(stderr, "NODE_BUSY normalizedLoad=%.2f limit=%.2f\n",
                        normalized_load, limit);
                return 75;
            }
        }
    }

    char *encoded_username = url_encode(raw_username);
    if (!encoded_username) {
        print_error_json("Out of memory", 0);
        return 1;
    }

    size_t url_size = strlen(encoded_username) + 32;
    char *url = malloc(url_size);
    if (!url) {
        free(encoded_username);
        print_error_json("Out of memory", 0);
        return 1;
    }
    snprintf(url, url_size, "https://www.tiktok.com/@%s", encoded_username);

    int debug = getenv("DEBUG") && strcmp(getenv("DEBUG"), "1") == 0;
    size_t screenshot_size = strlen(raw_username) + 32;
    char *screenshot_path = malloc(screenshot_size);
    if (!screenshot_path) {
        free(url);
        free(encoded_username);
        print_error_json("Out of memory", 0);
        return 1;
    }

    size_t out = 0;
    const char *prefix = "/tmp/tiktok-";
    memcpy(screenshot_path + out, prefix, strlen(prefix));
    out += strlen(prefix);
    for (const unsigned char *p = (const unsigned char *)raw_username; *p; p++)
        screenshot_path[out++] =
            (isalnum(*p) || *p == '-' || *p == '_') ? (char)*p : '_';
    memcpy(screenshot_path + out, ".png", 5);

    int browser_status = 0;
    char *html = run_browser(url, screenshot_path, debug, &browser_status);
    free(url);
    free(encoded_username);
    free(screenshot_path);

    if (!html || browser_status != 0 || !*html) {
        free(html);
        print_error_json("Failed to launch Chromium or load the TikTok profile", 1);
        return 1;
    }

    int live_icon = scope_indicator(html, "creator-page-header", 0, 0) ||
                    scope_indicator(html, "profile-avatar", 0, 0);
    int live_badge = scope_indicator(html, "creator-page-header", 1, 0) ||
                     scope_indicator(html, "profile-avatar", 1, 0);
    int live_border = has_profile_border(html);
    int live_link = is_live_link(html, raw_username);
    int live_indicator = scope_indicator(html, "creator-page-header", 0, 1) ||
                         scope_indicator(html, "profile-avatar", 0, 1);
    int is_live = live_icon || live_badge || live_border ||
                  live_link || live_indicator;

    char *timestamp = iso_timestamp();
    printf("{\n");
    printf("  \"username\": ");
    json_string(stdout, raw_username);
    printf(",\n  \"isLive\": %s,\n  \"timestamp\": ",
           is_live ? "true" : "false");
    json_string(stdout, timestamp ? timestamp : "");
    printf(",\n  \"indicators\": {\n");
    printf("    \"liveIcon\": %s,\n", live_icon ? "true" : "false");
    printf("    \"liveBadge\": %s,\n", live_badge ? "true" : "false");
    printf("    \"liveBorder\": %s,\n", live_border ? "true" : "false");
    printf("    \"liveLink\": %s,\n", live_link ? "true" : "false");
    printf("    \"liveIndicator\": %s\n", live_indicator ? "true" : "false");
    printf("  }\n}\n");

    free(timestamp);
    free(html);
    return is_live ? 0 : 1;
}
