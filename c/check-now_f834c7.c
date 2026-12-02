// abstraction-provenance: {"artifact_sha256": "1a17588ff2c559b584b0238830f25a11eea16a1f5a0514d5b49d8d9731383aaf", "source_sha256": "f834c7f0b77fc283e7f0d2ec1c386facc1ecd917d407a7c24c6700b9276355e3", "target_language": "c"}
// check-now.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>
#include <json-c/json.h>

// LEGACY PROTOTYPE: retained for history only.
// Use tiktok-monitor/tiktok_dispatch.py for operational checks.

struct string {
    char *ptr;
    size_t len;
};

void init_string(struct string *s) {
    s->len = 0;
    s->ptr = malloc(s->len+1);
    if (s->ptr == NULL) {
        fprintf(stderr, "malloc() failed\n");
        exit(EXIT_FAILURE);
    }
    s->ptr[0] = '\0';
}

size_t writefunc(void *ptr, size_t size, size_t nmemb, struct string *s)
{
    size_t new_len = s->len + size*nmemb;
    s->ptr = realloc(s->ptr, new_len+1);
    if (s->ptr == NULL) {
        fprintf(stderr, "realloc() failed\n");
        exit(EXIT_FAILURE);
    }
    memcpy(s->ptr+s->len, ptr, size*nmemb);
    s->ptr[new_len] = '\0';
    s->len = new_len;

    return size*nmemb;
}

int main(int argc, char *argv[]) {
    CURL *curl;
    CURLcode res;
    struct string s;
    const char *username = "example_creator";
    
    if (argc > 1) {
        username = argv[1];
    }
    
    char url[512];
    snprintf(url, sizeof(url), "https://www.tiktok.com/@%s/live", username);
    
    curl_global_init(CURL_GLOBAL_DEFAULT);
    curl = curl_easy_init();
    
    if(curl) {
        init_string(&s);
        
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writefunc);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &s);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36");
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
        
        res = curl_easy_perform(curl);
        
        if(res != CURLE_OK) {
            printf("ERROR: %s\n", curl_easy_strerror(res));
        } else {
            // Simple check - in reality you'd need to parse the HTML/JSON response
            // This is a simplified version since we can't easily replicate the exact API calls
            if (strstr(s.ptr, "live") != NULL || strstr(s.ptr, "stream") != NULL) {
                printf("FLV_URL: NOT_FOUND\n");
                printf("HLS_URL: NOT_FOUND\n");
                printf("RTMP_URL: NOT_FOUND\n");
            } else {
                printf("OFFLINE\n");
            }
        }
        
        free(s.ptr);
        curl_easy_cleanup(curl);
    } else {
        printf("ERROR: Failed to initialize curl\n");
    }
    
    curl_global_cleanup();
    return 0;
}
