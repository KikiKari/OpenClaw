// abstraction-provenance: {"artifact_sha256": "928bd956d0623c8e358027a98dd87af0c31bf4f65f91317ec6cec0ff2910e1ea", "source_sha256": "9e1571035b3437fe4d1a830b7a20217de22a01508d7fc92bfed5fd58b7738b33", "target_language": "c"}
// pplx-inject.mjs — portiert nach c
// Quelle: javascript, OpenClaw@main:scripts/pplx-tools/pplx-inject.mjs
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <dirent.h>
#include <time.h>
#include <fcntl.h>
#include <errno.h>

#define MAX_PATH 1024
#define MAX_LINE 4096

typedef struct {
    char *name;
    char *value;
    char *domain;
    char *path;
    long expires;
    int httpOnly;
    int secure;
    char *sameSite;
} Cookie;

typedef struct {
    Cookie **cookies;
    int count;
} CookieList;

void trim(char *str) {
    char *end = str + strlen(str) - 1;
    while(end > str && (*end == ' ' || *end == '\t' || *end == '\n' || *end == '\r')) end--;
    *(end + 1) = 0;
}

int file_exists(const char *path) {
    struct stat st;
    return stat(path, &st) == 0;
}

int dir_exists(const char *path) {
    struct stat st;
    return stat(path, &st) == 0 && S_ISDIR(st.st_mode);
}

int make_dir(const char *path) {
    return mkdir(path, 0755);
}

char* read_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long len = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *buf = malloc(len + 1);
    fread(buf, 1, len, f);
    buf[len] = 0;
    fclose(f);
    return buf;
}

int starts_with(const char *str, const char *prefix) {
    return strncmp(str, prefix, strlen(prefix)) == 0;
}

int ends_with(const char *str, const char *suffix) {
    size_t len_str = strlen(str);
    size_t len_suffix = strlen(suffix);
    if (len_suffix > len_str) return 0;
    return strcmp(str + len_str - len_suffix, suffix) == 0;
}

char* find_dist_path() {
    static char path[MAX_PATH];
    const char *home = getenv("HOME");
    if (!home) return NULL;

    snprintf(path, sizeof(path), "%s/.npm/_npx", home);
    DIR *dir = opendir(path);
    if (!dir) return NULL;

    struct dirent *entry;
    while ((entry = readdir(dir)) != NULL) {
        if (entry->d_type == DT_DIR && strcmp(entry->d_name, ".") != 0 && strcmp(entry->d_name, "..") != 0) {
            char full_path[MAX_PATH];
            snprintf(full_path, sizeof(full_path), "%s/%s", path, entry->d_name);
            DIR *subdir = opendir(full_path);
            if (subdir) {
                struct dirent *subentry;
                while ((subentry = readdir(subdir)) != NULL) {
                    if (subentry->d_type == DT_DIR && strcmp(subentry->d_name, "dist") == 0) {
                        closedir(subdir);
                        closedir(dir);
                        strncat(full_path, "/dist", sizeof(full_path) - strlen(full_path) - 1);
                        return strdup(full_path);
                    }
                }
                closedir(subdir);
            }
        }
    }
    closedir(dir);
    return NULL;
}

char* normalize_same_site(const char *s) {
    if (!s) return strdup("Lax");
    char lower[64];
    strncpy(lower, s, sizeof(lower)-1);
    lower[sizeof(lower)-1] = 0;
    for(int i=0; lower[i]; i++) lower[i] = tolower(lower[i]);

    if (strcmp(lower, "no_restriction") == 0 || strcmp(lower, "none") == 0)
        return strdup("None");
    if (strcmp(lower, "strict") == 0)
        return strdup("Strict");
    return strdup("Lax");
}

CookieList* parse_cookies_json(const char *json_text) {
    // Simplified JSON parsing for cookies array
    CookieList *list = calloc(1, sizeof(CookieList));
    list->cookies = NULL;
    list->count = 0;

    // This is a simplified parser assuming format like [{"name":"...", "value":"..."}, ...]
    const char *p = json_text;
    while ((p = strstr(p, "\"name\""))) {
        p += 6;
        while(*p == ' ' || *p == ':') p++;
        if (*p != '"') continue;
        p++;

        char name[256], value[1024], domain[256] = "", path[256] = "/";
        long expires = -1;
        int httpOnly = 0, secure = 1;
        char sameSite[64] = "Lax";

        // Extract name
        char *np = name;
        while(*p && *p != '"' && np < name + sizeof(name) - 1) *np++ = *p++;
        *np = 0;
        if (*p == '"') p++;

        // Find value
        p = strstr(p, "\"value\"");
        if (!p) break;
        p += 7;
        while(*p == ' ' || *p == ':') p++;
        if (*p == '"') {
            p++;
            char *vp = value;
            while(*p && *p != '"' && vp < value + sizeof(value) - 1) *vp++ = *p++;
            *vp = 0;
            if (*p == '"') p++;
        }

        // Optional fields
        const char *tmp_p = p;
        if ((tmp_p = strstr(tmp_p, "\"domain\""))) {
            tmp_p += 8;
            while(*tmp_p == ' ' || *tmp_p == ':') tmp_p++;
            if (*tmp_p == '"') {
                tmp_p++;
                char *dp = domain;
                while(*tmp_p && *tmp_p != '"' && dp < domain + sizeof(domain) - 1) *dp++ = *tmp_p++;
                *dp = 0;
            }
        }

        tmp_p = p;
        if ((tmp_p = strstr(tmp_p, "\"path\""))) {
            tmp_p += 6;
            while(*tmp_p == ' ' || *tmp_p == ':') tmp_p++;
            if (*tmp_p == '"') {
                tmp_p++;
                char *pp = path;
                while(*tmp_p && *tmp_p != '"' && pp < path + sizeof(path) - 1) *pp++ = *tmp_p++;
                *pp = 0;
            }
        }

        tmp_p = p;
        if ((tmp_p = strstr(tmp_p, "\"expires\""))) {
            tmp_p += 9;
            while(*tmp_p == ' ' || *tmp_p == ':') tmp_p++;
            if (*tmp_p >= '0' && *tmp_p <= '9') {
                expires = strtol(tmp_p, NULL, 10);
            }
        }

        tmp_p = p;
        if ((tmp_p = strstr(tmp_p, "\"httpOnly\""))) {
            tmp_p += 10;
            while(*tmp_p == ' ' || *tmp_p == ':') tmp_p++;
            if (*tmp_p == 't' || *tmp_p == 'T') httpOnly = 1;
        }

        tmp_p = p;
        if ((tmp_p = strstr(tmp_p, "\"secure\""))) {
            tmp_p += 8;
            while(*tmp_p == ' ' || *tmp_p == ':') tmp_p++;
            if (*tmp_p == 'f' || *tmp_p == 'F') secure = 0;
        }

        tmp_p = p;
        if ((tmp_p = strstr(tmp_p, "\"sameSite\""))) {
            tmp_p += 10;
            while(*tmp_p == ' ' || *tmp_p == ':') tmp_p++;
            if (*tmp_p == '"') {
                tmp_p++;
                char ss[64];
                char *sp = ss;
                while(*tmp_p && *tmp_p != '"' && sp < ss + sizeof(ss) - 1) *sp++ = *tmp_p++;
                *sp = 0;
                strcpy(sameSite, ss);
            }
        }

        // Validate domain
        if (!strstr(domain, "perplexity.ai") && strlen(domain) > 0) {
            strcpy(domain, ".perplexity.ai");
        } else if (strlen(domain) == 0) {
            strcpy(domain, ".perplexity.ai");
        }

        // Add cookie
        Cookie *cookie = malloc(sizeof(Cookie));
        cookie->name = strdup(name);
        cookie->value = strdup(value);
        cookie->domain = strdup(domain);
        cookie->path = strdup(path);
        cookie->expires = expires;
        cookie->httpOnly = httpOnly;
        cookie->secure = secure;
        cookie->sameSite = normalize_same_site(sameSite);

        list->cookies = realloc(list->cookies, (list->count + 1) * sizeof(Cookie*));
        list->cookies[list->count++] = cookie;
    }

    return list;
}

CookieList* parse_cookies_header(const char *header_text) {
    CookieList *list = calloc(1, sizeof(CookieList));
    list->cookies = NULL;
    list->count = 0;

    char *text_copy = strdup(header_text);
    char *saveptr;
    char *token = strtok_r(text_copy, ";", &saveptr);
    while(token) {
        trim(token);
        char *eq = strchr(token, '=');
        if (eq) {
            *eq = 0;
            char *name = token;
            char *value = eq + 1;
            trim(name);
            trim(value);

            if (strlen(name) > 0) {
                Cookie *cookie = malloc(sizeof(Cookie));
                cookie->name = strdup(name);
                cookie->value = strdup(value);
                cookie->domain = strdup(".perplexity.ai");
                cookie->path = strdup("/");
                cookie->expires = -1;
                cookie->httpOnly = 0;
                cookie->secure = 1;
                cookie->sameSite = strdup("Lax");

                list->cookies = realloc(list->cookies, (list->count + 1) * sizeof(Cookie*));
                list->cookies[list->count++] = cookie;
            }
        }
        token = strtok_r(NULL, ";", &saveptr);
    }
    free(text_copy);
    return list;
}

CookieList* parse_cookies(const char *file_content) {
    if (file_content[0] == '[' || file_content[0] == '{') {
        return parse_cookies_json(file_content);
    } else if (starts_with(file_content, "eyJ") && !strchr(file_content, '=') && !strchr(file_content, ';')) {
        CookieList *list = calloc(1, sizeof(CookieList));
        list->cookies = malloc(sizeof(Cookie*));
        list->count = 1;
        Cookie *cookie = malloc(sizeof(Cookie));
        cookie->name = strdup("__Secure-next-auth.session-token");
        cookie->value = strdup(file_content);
        cookie->domain = strdup(".perplexity.ai");
        cookie->path = strdup("/");
        cookie->expires = -1;
        cookie->httpOnly = 0;
        cookie->secure = 1;
        cookie->sameSite = strdup("Lax");
        list->cookies[0] = cookie;
        return list;
    } else {
        return parse_cookies_header(file_content);
    }
}

void print_cookies(CookieList *list) {
    printf("Parsed %d perplexity.ai cookies: ", list->count);
    for(int i=0; i<list->count; i++) {
        if (i > 0) printf(", ");
        printf("%s", list->cookies[i]->name);
    }
    printf("\n");

    int has_session_token = 0;
    for(int i=0; i<list->count; i++) {
        if (strstr(list->cookies[i]->name, "__Secure-next-auth.session-token")) {
            has_session_token = 1;
            break;
        }
    }
    if (!has_session_token) {
        fprintf(stderr, "WARNING: no '__Secure-next-auth.session-token' — session likely won't authenticate.\n");
    }
}

void write_vault_profile(const char *profile, CookieList *cookies, const char *email, const char *paths_dir, const char *models_cache, const char *reinit) {
    // Create directory if needed
    if (!dir_exists(paths_dir)) {
        make_dir(paths_dir);
    }

    // Write cookies to vault-like structure (simplified)
    char vault_path[MAX_PATH];
    snprintf(vault_path, sizeof(vault_path), "%s/vault.json", paths_dir);

    FILE *f = fopen(vault_path, "w");
    if (f) {
        fprintf(f, "{\n");
        fprintf(f, "  \"cookies\": [\n");
        for(int i=0; i<cookies->count; i++) {
            Cookie *c = cookies->cookies[i];
            fprintf(f, "    {\n");
            fprintf(f, "      \"name\": \"%s\",\n", c->name);
            fprintf(f, "      \"value\": \"%s\",\n", c->value);
            fprintf(f, "      \"domain\": \"%s\",\n", c->domain);
            fprintf(f, "      \"path\": \"%s\",\n", c->path);
            fprintf(f, "      \"expires\": %ld,\n", c->expires);
            fprintf(f, "      \"httpOnly\": %s,\n", c->httpOnly ? "true" : "false");
            fprintf(f, "      \"secure\": %s,\n", c->secure ? "true" : "false");
            fprintf(f, "      \"sameSite\": \"%s\"\n", c->sameSite);
            fprintf(f, "    }%s\n", (i == cookies->count - 1) ? "" : ",");
        }
        fprintf(f, "  ],\n");
        fprintf(f, "  \"email\": \"%s\"\n", email);
        fprintf(f, "}\n");
        fclose(f);
    }

    // Write models cache if not exists
    if (!file_exists(models_cache)) {
        f = fopen(models_cache, "w");
        if (f) {
            fprintf(f, "{\n  \"models\": {}\n}\n");
            fclose(f);
        }
    }

    // Record login success
    char login_path[MAX_PATH];
    snprintf(login_path, sizeof(login_path), "%s/login-success.json", paths_dir);
    f = fopen(login_path, "w");
    if (f) {
        time_t now = time(NULL);
        fprintf(f, "{\n  \"tier\": \"pro\",\n  \"loginMode\": \"manual\",\n  \"lastLogin\": \"%s\"\n}\n", ctime(&now));
        fclose(f);
    }

    // Write reinit timestamp
    f = fopen(reinit, "w");
    if (f) {
        fprintf(f, "%ld\n", time(NULL));
        fclose(f);
    }

    printf("OK: injected %d cookie(s) into vault profile '%s'.\n", cookies->count, profile);
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s <cookies-file>\n", argv[0]);
        return 1;
    }

    const char *file = argv[1];
    const char *profile = getenv("PERPLEXITY_PROFILE") ?: "codespace";
    const char *email = getenv("PPLX_EMAIL") ?: "KarimKiki@gmx.de";
    const char *dist_env = getenv("PPLX_DIST");

    char *dist = NULL;
    if (dist_env && file_exists(dist_env)) {
        dist = strdup(dist_env);
    } else {
        dist = find_dist_path();
        if (!dist) {
            fprintf(stderr, "cannot locate perplexity-user-mcp/dist (set PPLX_DIST)\n");
            return 1;
        }
    }

    char *file_content = read_file(file);
    if (!file_content) {
        fprintf(stderr, "failed to read file: %s\n", file);
        return 1;
    }
    trim(file_content);

    CookieList *cookies = parse_cookies(file_content);
    print_cookies(cookies);

    // Construct paths similar to JS version
    char paths_dir[MAX_PATH];
    snprintf(paths_dir, sizeof(paths_dir), "%s/.perplexity/%s", getenv("HOME"), profile);

    char models_cache[MAX_PATH];
    snprintf(models_cache, sizeof(models_cache), "%s/models-cache.json", paths_dir);

    char reinit_path[MAX_PATH];
    snprintf(reinit_path, sizeof(reinit_path), "%s/reinit", paths_dir);

    write_vault_profile(profile, cookies, email, paths_dir, models_cache, reinit_path);

    // Cleanup
    for(int i=0; i<cookies->count; i++) {
        free(cookies->cookies[i]->name);
        free(cookies->cookies[i]->value);
        free(cookies->cookies[i]->domain);
        free(cookies->cookies[i]->path);
        free(cookies->cookies[i]->sameSite);
        free(cookies->cookies[i]);
    }
    free(cookies->cookies);
    free(cookies);
    free(file_content);
    free(dist);

    return 0;
}
