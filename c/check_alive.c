// abstraction-provenance: {"artifact_sha256": "f192468416dab6c179148e87d996c8250ce6e7d96fdbcec02a5457db10c6c621", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "c"}
// check_alive.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <curl/curl.h>
#include <json-c/json.h>

// ---------------------------------------------------------------------------
// Constants
// ---------------------------------------------------------------------------

#define REQUEST_TIMEOUT_SEC 15
#define TT_AID "1988"

static const char *USER_AGENT =
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

// ---------------------------------------------------------------------------
// Structs and types
// ---------------------------------------------------------------------------

struct MemoryStruct {
    char *memory;
    size_t size;
};

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/**
 * UTC ISO 8601 with trailing Z, second precision.
 */
void now_iso(char *buf, size_t buf_size) {
    time_t now;
    struct tm utc_tm;

    time(&now);
    gmtime_r(&now, &utc_tm);
    strftime(buf, buf_size, "%Y-%m-%dT%H:%M:%SZ", &utc_tm);
}

/**
 * Callback for libcurl to write received data into memory.
 */
size_t WriteMemoryCallback(void *contents, size_t size, size_t nmemb, void *userp) {
    size_t realsize = size * nmemb;
    struct MemoryStruct *mem = (struct MemoryStruct *)userp;

    char *ptr = realloc(mem->memory, mem->size + realsize + 1);
    if (!ptr) {
        fprintf(stderr, "Not enough memory (realloc returned NULL)\n");
        return 0;
    }

    mem->memory = ptr;
    memcpy(&(mem->memory[mem->size]), contents, realsize);
    mem->size += realsize;
    mem->memory[mem->size] = 0;

    return realsize;
}

/**
 * GET a URL via libcurl. Returns HTTP status code.
 * Stores response body in 'response_body'.
 * Returns 0 on network/timeout/CURL errors.
 */
int http_get(const char *url, char **response_body) {
    CURL *curl_handle;
    CURLcode res;
    struct MemoryStruct chunk;
    long http_code = 0;

    chunk.memory = malloc(1);  // will be grown as needed by realloc above
    chunk.size = 0;            // no data at this point

    curl_global_init(CURL_GLOBAL_ALL);
    curl_handle = curl_easy_init();

    if (!curl_handle) {
        free(chunk.memory);
        return 0;
    }

    curl_easy_setopt(curl_handle, CURLOPT_URL, url);
    curl_easy_setopt(curl_handle, CURLOPT_WRITEFUNCTION, WriteMemoryCallback);
    curl_easy_setopt(curl_handle, CURLOPT_WRITEDATA, (void *)&chunk);
    curl_easy_setopt(curl_handle, CURLOPT_USERAGENT, USER_AGENT);
    curl_easy_setopt(curl_handle, CURLOPT_TIMEOUT, REQUEST_TIMEOUT_SEC);
    curl_easy_setopt(curl_handle, CURLOPT_FOLLOWLOCATION, 1L);

    struct curl_slist *headers = NULL;
    headers = curl_slist_append(headers, "Accept: text/html,application/json,*/*");
    headers = curl_slist_append(headers, "Accept-Language: en-US,en;q=0.9");
    headers = curl_slist_append(headers, "Referer: https://www.tiktok.com/");
    curl_easy_setopt(curl_handle, CURLOPT_HTTPHEADER, headers);

    res = curl_easy_perform(curl_handle);

    if (res != CURLE_OK) {
        fprintf(stderr, "curl_easy_perform() failed: %s\n", curl_easy_strerror(res));
        curl_easy_cleanup(curl_handle);
        curl_slist_free_all(headers);
        free(chunk.memory);
        return 0;
    }

    curl_easy_getinfo(curl_handle, CURLINFO_RESPONSE_CODE, &http_code);

    curl_easy_cleanup(curl_handle);
    curl_slist_free_all(headers);
    curl_global_cleanup();

    *response_body = chunk.memory;
    return (int)http_code;
}

/**
 * Call webcast/room/check_alive for a single room_id.
 *
 * Endpoint:
 *   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
 *
 * Response shape:
 *   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
 *
 * Returns:
 *   1   if data[0].alive is truthy
 *   0   if data[0] exists and alive is falsy
 *  -1   on any failure (non-200, JSON decode error, empty data array)
 */
int check_alive(const char *room_id) {
    char url[512];
    snprintf(url, sizeof(url),
             "https://webcast.tiktok.com/webcast/room/check_alive/?aid=%s&room_ids=%s",
             TT_AID, room_id);

    char *body = NULL;
    int status = http_get(url, &body);

    if (status != 200 || !body) {
        free(body);
        return -1;
    }

    json_object *root = json_tokener_parse(body);
    free(body);

    if (!root) {
        return -1;
    }

    json_object *data_array = NULL;
    if (!json_object_object_get_ex(root, "data", &data_array)) {
        json_object_put(root);
        return -1;
    }

    if (!json_object_is_type(data_array, json_type_array)) {
        json_object_put(root);
        return -1;
    }

    if (json_object_array_length(data_array) == 0) {
        json_object_put(root);
        return -1;
    }

    json_object *first_item = json_object_array_get_idx(data_array, 0);
    if (!first_item || !json_object_is_type(first_item, json_type_object)) {
        json_object_put(root);
        return -1;
    }

    json_object *alive_obj = NULL;
    if (!json_object_object_get_ex(first_item, "alive", &alive_obj)) {
        json_object_put(root);
        return -1;
    }

    int alive = json_object_get_boolean(alive_obj);
    json_object_put(root);

    return alive ? 1 : 0;
}

// ---------------------------------------------------------------------------
// main
// ---------------------------------------------------------------------------

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "usage: check_alive.py <room_id>\n");
        return 2;
    }

    const char *room_id_str = argv[1];

    // Check if string is non-empty and all digits
    if (strlen(room_id_str) == 0) {
        fprintf(stderr, "error: invalid room_id (must be numeric): \"%s\"\n", room_id_str);
        return 2;
    }

    for (size_t i = 0; i < strlen(room_id_str); i++) {
        if (room_id_str[i] < '0' || room_id_str[i] > '9') {
            fprintf(stderr, "error: invalid room_id (must be numeric): \"%s\"\n", room_id_str);
            return 2;
        }
    }

    int alive_result = check_alive(room_id_str);

    if (alive_result == -1) {
        fprintf(stderr,
                "error: failed to check room_id %s "
                "(HTTP, parse, or empty response)\n",
                room_id_str);
        return 2;
    }

    char iso_time[32];
    now_iso(iso_time, sizeof(iso_time));

    json_object *out = json_object_new_object();
    json_object_object_add(out, "room_id", json_object_new_string(room_id_str));
    json_object_object_add(out, "alive", json_object_new_boolean(alive_result));
    json_object_object_add(out, "checked_at", json_object_new_string(iso_time));

    const char *json_str = json_object_to_json_string_ext(out, JSON_C_TO_STRING_PRETTY);
    printf("%s\n", json_str);

    int exit_code = (alive_result == 1) ? 0 : 1;

    json_object_put(out);
    return exit_code;
}
