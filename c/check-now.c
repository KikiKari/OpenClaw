// abstraction-provenance: {"artifact_sha256": "fc90cb600f6abf6e073fa9ca7b5a3eae4bc1095a84a62727acdde802aeff369d", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "c"}
// check-now.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>
#include <json-c/json.h>

// Structure to store HTTP response data
struct string {
    char *ptr;
    size_t len;
};

// Callback function to write HTTP response data
static size_t writefunc(void *ptr, size_t size, size_t nmemb, struct string *s) {
    size_t new_len = s->len + size * nmemb;
    s->ptr = realloc(s->ptr, new_len + 1);
    if (s->ptr == NULL) {
        fprintf(stderr, "ERROR: realloc failed\n");
        exit(EXIT_FAILURE);
    }
    memcpy(s->ptr + s->len, ptr, size * nmemb);
    s->ptr[new_len] = '\0';
    s->len = new_len;
    return size * nmemb;
}

// Initialize string structure
static void init_string(struct string *s) {
    s->len = 0;
    s->ptr = malloc(s->len + 1);
    if (s->ptr == NULL) {
        fprintf(stderr, "ERROR: malloc failed\n");
        exit(EXIT_FAILURE);
    }
    s->ptr[0] = '\0';
}

// Extract room ID from HTML content
char* extract_room_id(const char* html_content) {
    const char* pattern = "\"roomId\":\"";
    char* start = strstr(html_content, pattern);
    if (!start) return NULL;
    
    start += strlen(pattern);
    char* end = strchr(start, '"');
    if (!end) return NULL;
    
    int len = end - start;
    char* room_id = malloc(len + 1);
    if (!room_id) return NULL;
    
    strncpy(room_id, start, len);
    room_id[len] = '\0';
    return room_id;
}

// Get stream URLs from room info
void get_stream_urls(const char* room_id, const char* user_agent) {
    CURL *curl;
    CURLcode res;
    struct string s;
    init_string(&s);
    
    char url[512];
    snprintf(url, sizeof(url), "https://webcast.tiktok.com/webcast/room/info/?room_id=%s", room_id);
    
    curl = curl_easy_init();
    if(curl) {
        struct curl_slist *headers = NULL;
        char header_str[256];
        
        snprintf(header_str, sizeof(header_str), "User-Agent: %s", user_agent);
        headers = curl_slist_append(headers, header_str);
        headers = curl_slist_append(headers, "Accept: application/json");
        
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writefunc);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &s);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
        
        res = curl_easy_perform(curl);
        
        if(res != CURLE_OK) {
            printf("ERROR: curl_easy_perform() failed: %s\n", curl_easy_strerror(res));
        } else {
            json_object *root = json_tokener_parse(s.ptr);
            if (root) {
                json_object *data, *status, *stream_url_obj;
                
                if (json_object_object_get_ex(root, "data", &data)) {
                    if (json_object_object_get_ex(data, "status", &status)) {
                        int status_code = json_object_get_int(status);
                        
                        if (status_code == 2) { // Live status
                            if (json_object_object_get_ex(data, "stream_url", &stream_url_obj)) {
                                json_object *flv_url, *hls_url, *rtmp_url;
                                
                                if (json_object_object_get_ex(stream_url_obj, "flv_pull_url", &flv_url)) {
                                    printf("FLV_URL: %s\n", json_object_get_string(flv_url) ? json_object_get_string(flv_url) : "NOT_FOUND");
                                } else {
                                    printf("FLV_URL: NOT_FOUND\n");
                                }
                                
                                if (json_object_object_get_ex(stream_url_obj, "hls_pull_url", &hls_url)) {
                                    printf("HLS_URL: %s\n", json_object_get_string(hls_url) ? json_object_get_string(hls_url) : "NOT_FOUND");
                                } else {
                                    printf("HLS_URL: NOT_FOUND\n");
                                }
                                
                                if (json_object_object_get_ex(stream_url_obj, "rtmp_push_url", &rtmp_url)) {
                                    printf("RTMP_URL: %s\n", json_object_get_string(rtmp_url) ? json_object_get_string(rtmp_url) : "NOT_FOUND");
                                } else {
                                    printf("RTMP_URL: NOT_FOUND\n");
                                }
                            } else {
                                printf("OFFLINE\n");
                            }
                        } else {
                            printf("OFFLINE\n");
                        }
                    } else {
                        printf("OFFLINE\n");
                    }
                } else {
                    printf("OFFLINE\n");
                }
                
                json_object_put(root);
            } else {
                printf("ERROR: Failed to parse JSON\n");
            }
        }
        
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
    }
    
    free(s.ptr);
}

int main(int argc, char *argv[]) {
    const char *username = "example_creator";
    if (argc > 1) {
        username = argv[1];
        // Remove @ prefix if present
        if (username[0] == '@') {
            username++;
        }
    }
    
    // Initialize curl
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    CURL *curl;
    CURLcode res;
    struct string s;
    init_string(&s);
    
    char url[512];
    snprintf(url, sizeof(url), "https://www.tiktok.com/@%s", username);
    
    const char *user_agent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36";
    
    curl = curl_easy_init();
    if(curl) {
        struct curl_slist *headers = NULL;
        char header_str[256];
        
        snprintf(header_str, sizeof(header_str), "User-Agent: %s", user_agent);
        headers = curl_slist_append(headers, header_str);
        
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writefunc);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &s);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
        
        res = curl_easy_perform(curl);
        
        if(res != CURLE_OK) {
            printf("ERROR: curl_easy_perform() failed: %s\n", curl_easy_strerror(res));
        } else {
            char* room_id = extract_room_id(s.ptr);
            if (room_id) {
                get_stream_urls(room_id, user_agent);
                free(room_id);
            } else {
                printf("OFFLINE\n");
            }
        }
        
        curl_slist_free_all(headers);
        curl_easy_cleanup(curl);
    }
    
    free(s.ptr);
    curl_global_cleanup();
    
    return 0;
}
