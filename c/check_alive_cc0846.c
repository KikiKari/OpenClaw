// abstraction-provenance: {"artifact_sha256": "3ad7c0a3f026c210954fc11f1abed179c8c27bb3391e034b706d0eb98ffc1a0f", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "c"}
// check_alive.py — portiert nach c
// Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <curl/curl.h>
#include <json-c/json.h>

#define REQUEST_TIMEOUT_SEC 15
#define TT_AID "1988"

static const char *USER_AGENT = 
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36";

struct http_response {
    char *data;
    size_t size;
    long status_code;
};

static size_t write_callback(void *contents, size_t size, size_t nmemb, struct http_response *response) {
    size_t realsize = size * nmemb;
    char *ptr = realloc(response->data, response->size + realsize + 1);
    if (ptr == NULL) {
        fprintf(stderr, "error: not enough memory\n");
        return 0;
    }
    response->data = ptr;
    memcpy(&(response->data[response->size]), contents, realsize);
    response->size += realsize;
    response->data[response->size] = 0;
    return realsize;
}

const char* now_iso() {
    static char buffer[32];
    time_t rawtime;
    struct tm *timeinfo;

    time(&rawtime);
    timeinfo = gmtime(&rawtime);
    
    strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%SZ", timeinfo);
    return buffer;
}

int http_get(const char *url, struct http_response *response) {
    CURL *curl;
    CURLcode res;
    
    curl = curl_easy_init();
    if (!curl) {
        return 0;
    }
    
    memset(response, 0, sizeof(struct http_response));
    
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_USERAGENT, USER_AGENT);
    curl_easy_setopt(curl, CURLOPT_ACCEPT_ENCODING, "");
    curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, (long)REQUEST_TIMEOUT_SEC);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, write_callback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, response);
    curl_easy_setopt(curl, CURLOPT_REFERER, "https://www.tiktok.com/");
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, NULL);
    
    struct curl_slist *headers = NULL;
    headers = curl_slist_append(headers, "Accept: text/html,application/json,*/*");
    headers = curl_slist_append(headers, "Accept-Language: en-US,en;q=0.9");
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    
    res = curl_easy_perform(curl);
    if (res != CURLE_OK) {
        free(response->data);
        response->data = NULL;
        response->size = 0;
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
        return 0;
    }
    
    curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response->status_code);
    
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    return 1;
}

int check_alive(const char *room_id, int *result) {
    CURL *curl;
    CURLU *url_handle;
    char *url;
    struct http_response response = {0};
    json_object *json_obj = NULL;
    json_object *data_array = NULL;
    json_object *first_item = NULL;
    json_object *alive_obj = NULL;
    int ret = 0;
    
    url_handle = curl_url();
    if (!url_handle) {
        return 0;
    }
    
    curl_url_set(url_handle, CURLUPART_URL, "https://webcast.tiktok.com/webcast/room/check_alive/", 0);
    curl_url_set(url_handle, CURLUPART_QUERY, "aid=" TT_AID "&room_ids=", CURLU_APPENDQUERY);
    
    char *query_with_room_id;
    asprintf(&query_with_room_id, "aid=" TT_AID "&room_ids=%s", room_id);
    curl_url_set(url_handle, CURLUPART_QUERY, query_with_room_id, 0);
    free(query_with_room_id);
    
    curl_url_get(url_handle, CURLUPART_URL, &url, 0);
    
    if (!http_get(url, &response)) {
        goto cleanup;
    }
    
    if (response.status_code != 200 || !response.data) {
        goto cleanup;
    }
    
    json_obj = json_tokener_parse(response.data);
    if (!json_obj) {
        goto cleanup;
    }
    
    if (!json_object_object_get_ex(json_obj, "data", &data_array)) {
        goto cleanup;
    }
    
    if (json_object_get_type(data_array) != json_type_array) {
        goto cleanup;
    }
    
    if (json_object_array_length(data_array) == 0) {
        goto cleanup;
    }
    
    first_item = json_object_array_get_idx(data_array, 0);
    if (!first_item) {
        goto cleanup;
    }
    
    if (!json_object_object_get_ex(first_item, "alive", &alive_obj)) {
        goto cleanup;
    }
    
    *result = json_object_get_boolean(alive_obj);
    ret = 1;

cleanup:
    if (json_obj) json_object_put(json_obj);
    if (response.data) free(response.data);
    if (url) curl_free(url);
    curl_url_cleanup(url_handle);
    return ret;
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "usage: check_alive <room_id>\n");
        return 2;
    }
    
    const char *room_id = argv[1];
    
    // Validate that room_id is numeric
    if (!room_id || strlen(room_id) == 0) {
        fprintf(stderr, "error: invalid room_id (must be numeric): \"%s\"\n", room_id);
        return 2;
    }
    
    for (size_t i = 0; i < strlen(room_id); i++) {
        if (room_id[i] < '0' || room_id[i] > '9') {
            fprintf(stderr, "error: invalid room_id (must be numeric): \"%s\"\n", room_id);
            return 2;
        }
    }
    
    int alive_result;
    int success = check_alive(room_id, &alive_result);
    
    if (!success) {
        fprintf(stderr, "error: failed to check room_id %s (HTTP, parse, or empty response)\n", room_id);
        return 2;
    }
    
    json_object *json_result = json_object_new_object();
    json_object_object_add(json_result, "room_id", json_object_new_string(room_id));
    json_object_object_add(json_result, "alive", json_object_new_boolean(alive_result));
    json_object_object_add(json_result, "checked_at", json_object_new_string(now_iso()));
    
    printf("%s\n", json_object_to_json_string_ext(json_result, JSON_C_TO_STRING_PRETTY));
    
    json_object_put(json_result);
    return alive_result ? 0 : 1;
}
