// abstraction-provenance: {"artifact_sha256": "9ede03181aaedf0169b4fbc08db16631d7fcb3a4fbf98819e5de69b085b9fea7", "source_sha256": "4a141701a1fbc80014d8b9997818b98dbf8556ee75bcac6bd81abbf3ad1a89fb", "target_language": "c"}
// openwebui-probe.mjs — portiert nach c
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/e2e/openwebui-probe.mjs
// Erzeugt: 2026-12-25 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>
#include <json-c/json.h>

#define MAX_URL_LEN 1024
#define MAX_HEADER_LEN 4096
#define MAX_BODY_LEN (1024 * 1024) // 1MB max body size

typedef struct {
    char *data;
    size_t size;
} string_buffer;

static size_t write_callback(void *contents, size_t size, size_t nmemb, void *userp) {
    size_t realsize = size * nmemb;
    string_buffer *buf = (string_buffer *)userp;

    char *ptr = realloc(buf->data, buf->size + realsize + 1);
    if (ptr == NULL) {
        return 0; // out of memory
    }

    buf->data = ptr;
    memcpy(buf->data + buf->size, contents, realsize);
    buf->size += realsize;
    buf->data[buf->size] = '\0';

    return realsize;
}

static char *get_env(const char *name, const char *default_val) {
    char *val = getenv(name);
    return val ? val : (char *)default_val;
}

static char *extract_cookie_value(const char *cookie_header) {
    if (!cookie_header || !*cookie_header) return NULL;

    // Duplicate the header to avoid modifying the original
    char *header_copy = strdup(cookie_header);
    if (!header_copy) return NULL;

    char *saveptr = NULL;
    char *part = strtok_r(header_copy, ",", &saveptr);
    char *result = NULL;

    while (part) {
        // Trim leading spaces
        while (*part == ' ') part++;
        // Find semicolon
        char *semicolon = strchr(part, ';');
        if (semicolon) *semicolon = '\0';
        // Trim trailing spaces
        size_t len = strlen(part);
        while (len > 0 && part[len - 1] == ' ') {
            part[len - 1] = '\0';
            len--;
        }
        // Skip empty parts
        if (*part) {
            // Extract cookie name=value
            char *eq = strchr(part, '=');
            if (eq) {
                *eq = '\0';
                // Only keep session cookie (e.g., "session")
                if (strcmp(part, "session") == 0) {
                    result = strdup(eq + 1);
                    break;
                }
                *eq = '='; // restore for next iteration
            }
        }
        part = strtok_r(NULL, ",", &saveptr);
    }

    free(header_copy);
    return result;
}

static char *build_cookie_header(const char *session_cookie) {
    if (!session_cookie || !*session_cookie) return NULL;
    char *header = malloc(strlen(session_cookie) + 20);
    if (!header) return NULL;
    sprintf(header, "session=%s", session_cookie);
    return header;
}

static char *json_string_get(struct json_object *obj) {
    if (!obj || !json_object_is_type(obj, json_type_string)) return NULL;
    return (char *)json_object_get_string(obj);
}

static struct json_object *json_object_get_path(struct json_object *obj, const char *path) {
    if (!obj || !path) return NULL;
    struct json_object *cur = obj;
    char *path_copy = strdup(path);
    if (!path_copy) return NULL;

    char *token = strtok(path_copy, ".");
    while (token && cur && json_object_is_type(cur, json_type_object)) {
        cur = json_object_object_get(cur, token);
        token = strtok(NULL, ".");
    }

    free(path_copy);
    return cur;
}

static int json_array_length(struct json_object *obj) {
    if (!obj || !json_object_is_type(obj, json_type_array)) return 0;
    return json_object_array_length(obj);
}

static struct json_object *json_array_get(struct json_object *obj, int idx) {
    if (!obj || !json_object_is_type(obj, json_type_array)) return NULL;
    return json_object_array_get_idx(obj, idx);
}

static char *json_object_get_string_field(struct json_object *obj, const char *field) {
    if (!obj || !json_object_is_type(obj, json_type_object)) return NULL;
    struct json_object *val = json_object_object_get(obj, field);
    return json_string_get(val);
}

static int fetch_json(const char *url, const char *method, const char *body,
                      const char *auth_header, const char *cookie_header,
                      struct json_object **json_out, char **raw_out) {
    CURL *curl = curl_easy_init();
    if (!curl) return -1;

    string_buffer response = {NULL, 0};
    struct curl_slist *headers = NULL;

    // Set URL
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, write_callback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);

    // Set method and body
    if (strcmp(method, "POST") == 0) {
        curl_easy_setopt(curl, CURLOPT_POST, 1L);
        if (body) {
            curl_easy_setopt(curl, CURLOPT_POSTFIELDS, body);
            curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE, (long)strlen(body));
        }
    }

    // Build headers
    char header_buf[MAX_HEADER_LEN];
    headers = curl_slist_append(headers, "Content-Type: application/json");
    headers = curl_slist_append(headers, "Accept: application/json");
    if (auth_header) {
        snprintf(header_buf, sizeof(header_buf), "Authorization: %s", auth_header);
        headers = curl_slist_append(headers, header_buf);
    }
    if (cookie_header) {
        snprintf(header_buf, sizeof(header_buf), "Cookie: %s", cookie_header);
        headers = curl_slist_append(headers, header_buf);
    }
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);

    // Perform request
    CURLcode res = curl_easy_perform(curl);
    if (res != CURLE_OK) {
        fprintf(stderr, "curl_easy_perform() failed: %s\n", curl_easy_strerror(res));
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        free(response.data);
        return -1;
    }

    long status_code = 0;
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &status_code);

    // Extract headers for cookies
    char *cookie_header_raw = NULL;
    struct curl_slist *cookies = NULL;
    res = curl_easy_getinfo(curl, CURLINFO_COOKIELIST, &cookies);
    if (res == CURLE_OK && cookies) {
        // We'll extract session cookie manually later
        // For now, just use the raw Set-Cookie header from response
        // curl doesn't expose raw headers easily, so we parse manually
        // We'll skip this for now and rely on Set-Cookie in response body
    }

    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);

    // Parse JSON
    if (json_out) {
        *json_out = json_tokener_parse(response.data);
    }
    if (raw_out) {
        *raw_out = response.data;
    } else {
        free(response.data);
    }

    return (int)status_code;
}

int main() {
    // Initialize libcurl
    curl_global_init(CURL_GLOBAL_DEFAULT);

    // Get environment variables
    const char *base_url = get_env("OPENWEBUI_BASE_URL", "");
    const char *email = get_env("OPENWEBUI_ADMIN_EMAIL", "");
    const char *password = get_env("OPENWEBUI_ADMIN_PASSWORD", "");
    const char *expected_nonce = get_env("OPENWEBUI_EXPECTED_NONCE", "");
    const char *prompt = get_env("OPENWEBUI_PROMPT", "");

    if (!*base_url || !*email || !*password || !*expected_nonce || !*prompt) {
        fprintf(stderr, "Missing required OPENWEBUI_* environment variables\n");
        curl_global_cleanup();
        return 1;
    }

    // Sign in
    char url[MAX_URL_LEN];
    snprintf(url, sizeof(url), "%s/api/v1/auths/signin", base_url);

    char body[MAX_BODY_LEN];
    snprintf(body, sizeof(body),
             "{\"email\":\"%s\",\"password\":\"%s\"}",
             email, password);

    struct json_object *signin_json = NULL;
    char *signin_raw = NULL;
    int status = fetch_json(url, "POST", body, NULL, NULL, &signin_json, &signin_raw);
    if (status < 200 || status >= 300) {
        fprintf(stderr, "signin failed: HTTP %d %s\n", status,
                signin_raw ? signin_raw : "(no body)");
        free(signin_raw);
        if (signin_json) json_object_put(signin_json);
        curl_global_cleanup();
        return 1;
    }

    // Extract token and cookie
    char *token = json_object_get_string_field(signin_json, "token");
    if (!token) token = json_object_get_string_field(signin_json, "access_token");
    if (!token) token = json_object_get_string_field(signin_json, "jwt");
    if (!token) {
        struct json_object *data = json_object_object_get(signin_json, "data");
        if (data && json_object_is_type(data, json_type_object)) {
            token = json_object_get_string_field(data, "token");
        }
    }

    // Extract session cookie from Set-Cookie header
    // Since we can't easily get raw headers in libcurl, we'll parse the raw response
    // We'll look for "Set-Cookie: session=..." in the raw response
    char *session_cookie = NULL;
    if (signin_raw) {
        char *set_cookie = strstr(signin_raw, "Set-Cookie: ");
        if (set_cookie) {
            set_cookie += strlen("Set-Cookie: ");
            char *end = strchr(set_cookie, '\r');
            if (!end) end = strchr(set_cookie, '\n');
            if (end) *end = '\0';
            session_cookie = extract_cookie_value(set_cookie);
        }
    }

    // Build auth headers
    char auth_header[MAX_HEADER_LEN] = "";
    if (token && *token) {
        snprintf(auth_header, sizeof(auth_header), "Bearer %s", token);
    }

    char *cookie_header = build_cookie_header(session_cookie);

    // Get models
    snprintf(url, sizeof(url), "%s/api/models", base_url);
    struct json_object *models_json = NULL;
    char *models_raw = NULL;
    status = fetch_json(url, "GET", NULL, auth_header, cookie_header, &models_json, &models_raw);
    if (status < 200 || status >= 300) {
        fprintf(stderr, "/api/models failed: HTTP %d %s\n", status,
                models_raw ? models_raw : "(no body)");
        free(models_raw);
        if (models_json) json_object_put(models_json);
        if (cookie_header) free(cookie_header);
        if (session_cookie) free(session_cookie);
        if (signin_json) json_object_put(signin_json);
        curl_global_cleanup();
        return 1;
    }

    // Extract model IDs
    struct json_object *models_array = NULL;
    if (json_object_is_type(models_json, json_type_array)) {
        models_array = models_json;
    } else {
        models_array = json_object_object_get(models_json, "data");
        if (!models_array || !json_object_is_type(models_array, json_type_array)) {
            models_array = json_object_object_get(models_json, "models");
        }
    }

    int model_count = json_array_length(models_array);
    char **model_ids = malloc((model_count + 1) * sizeof(char *));
    int model_id_count = 0;

    for (int i = 0; i < model_count; i++) {
        struct json_object *entry = json_array_get(models_array, i);
        if (!entry || !json_object_is_type(entry, json_type_object)) continue;

        char *id = json_object_get_string_field(entry, "id");
        if (!id) id = json_object_get_string_field(entry, "model");
        if (!id) id = json_object_get_string_field(entry, "name");

        if (id && *id) {
            model_ids[model_id_count++] = strdup(id);
        }
    }

    // Find target model
    char *target_model = NULL;
    for (int i = 0; i < model_id_count; i++) {
        if (strcmp(model_ids[i], "openclaw/default") == 0) {
            target_model = model_ids[i];
            break;
        }
    }
    if (!target_model) {
        for (int i = 0; i < model_id_count; i++) {
            if (strcmp(model_ids[i], "openclaw") == 0) {
                target_model = model_ids[i];
                break;
            }
        }
    }

    if (!target_model) {
        fprintf(stderr, "openclaw model missing from Open WebUI model list: [");
        for (int i = 0; i < model_id_count; i++) {
            fprintf(stderr, "\"%s\"", model_ids[i]);
            if (i < model_id_count - 1) fprintf(stderr, ", ");
        }
        fprintf(stderr, "]\n");
        for (int i = 0; i < model_id_count; i++) free(model_ids[i]);
        free(model_ids);
        free(models_raw);
        if (models_json) json_object_put(models_json);
        if (cookie_header) free(cookie_header);
        if (session_cookie) free(session_cookie);
        if (signin_json) json_object_put(signin_json);
        curl_global_cleanup();
        return 1;
    }

    // Send chat request
    snprintf(url, sizeof(url), "%s/api/chat/completions", base_url);

    char chat_body[MAX_BODY_LEN];
    snprintf(chat_body, sizeof(chat_body),
             "{\"model\":\"%s\",\"messages\":[{\"role\":\"user\",\"content\":\"%s\"}]}",
             target_model, prompt);

    struct json_object *chat_json = NULL;
    char *chat_raw = NULL;
    status = fetch_json(url, "POST", chat_body, auth_header, cookie_header, &chat_json, &chat_raw);
    if (status < 200 || status >= 300) {
        fprintf(stderr, "/api/chat/completions failed: HTTP %d %s\n", status,
                chat_raw ? chat_raw : "(no body)");
        free(chat_raw);
        if (chat_json) json_object_put(chat_json);
        for (int i = 0; i < model_id_count; i++) free(model_ids[i]);
        free(model_ids);
        free(models_raw);
        if (models_json) json_object_put(models_json);
        if (cookie_header) free(cookie_header);
        if (session_cookie) free(session_cookie);
        if (signin_json) json_object_put(signin_json);
        curl_global_cleanup();
        return 1;
    }

    // Extract reply
    char *reply = NULL;
    struct json_object *choices = json_object_object_get(chat_json, "choices");
    if (choices && json_object_is_type(choices, json_type_array) &&
        json_array_length(choices) > 0) {
        struct json_object *first_choice = json_array_get(choices, 0);
        if (first_choice && json_object_is_type(first_choice, json_type_object)) {
            struct json_object *message = json_object_object_get(first_choice, "message");
            if (message && json_object_is_type(message, json_type_object)) {
                reply = json_object_get_string_field(message, "content");
            }
        }
    }
    if (!reply) {
        reply = json_object_get_string_field(chat_json, "message");
    }
    if (!reply) {
        reply = json_object_get_string_field(chat_json, "content");
    }

    if (!reply || !strstr(reply, expected_nonce)) {
        fprintf(stderr, "chat reply missing nonce: \"%s\"\n", reply ? reply : "(null)");
        free(chat_raw);
        if (chat_json) json_object_put(chat_json);
        for (int i = 0; i < model_id_count; i++) free(model_ids[i]);
        free(model_ids);
        free(models_raw);
        if (models_json) json_object_put(models_json);
        if (cookie_header) free(cookie_header);
        if (session_cookie) free(session_cookie);
        if (signin_json) json_object_put(signin_json);
        curl_global_cleanup();
        return 1;
    }

    // Output result
    printf("{\n");
    printf("  \"ok\": true,\n");
    printf("  \"model\": \"%s\",\n", target_model);
    printf("  \"reply\": \"%s\"\n", reply);
    printf("}\n");

    // Cleanup
    free(chat_raw);
    if (chat_json) json_object_put(chat_json);
    for (int i = 0; i < model_id_count; i++) free(model_ids[i]);
    free(model_ids);
    free(models_raw);
    if (models_json) json_object_put(models_json);
    if (cookie_header) free(cookie_header);
    if (session_cookie) free(session_cookie);
    if (signin_json) json_object_put(signin_json);

    curl_global_cleanup();
    return 0;
}
