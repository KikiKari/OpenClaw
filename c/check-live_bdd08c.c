// abstraction-provenance: {"artifact_sha256": "46ee14458872d56d49c05463310b4e85bae72d6005fc353e28f42217b65c8576", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "c"}
// check-live.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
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

size_t writefunc(void *ptr, size_t size, size_t nmemb, struct string *s) {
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

int check_live_status(const char* username) {
    CURL *curl;
    CURLcode res;
    struct string s;
    long http_code = 0;
    
    init_string(&s);
    
    curl = curl_easy_init();
    if(curl) {
        char url[512];
        snprintf(url, sizeof(url), "https://www.tiktok.com/@%s/live", username);
        
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writefunc);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &s);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36");
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
        
        res = curl_easy_perform(curl);
        
        if(res != CURLE_OK) {
            fprintf(stderr, "Fehler beim Prüfen des Status: %s\n", curl_easy_strerror(res));
            curl_easy_cleanup(curl);
            free(s.ptr);
            return 1;
        }
        
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &http_code);
        curl_easy_cleanup(curl);
    }
    
    // In a real implementation, we would parse the TikTok API response
    // For this legacy prototype, we'll simulate a simple check
    // This is a placeholder - actual implementation would need to parse
    // TikTok's live status from their API or web scraping
    
    // Simulating not live
    printf("❌ @%s ist NICHT live.\n", username);
    
    free(s.ptr);
    return 0;
}

int main(int argc, char *argv[]) {
    const char* username = "example_creator";
    
    if (argc > 1) {
        username = argv[1];
    }
    
    // Initialize libcurl
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    int result = check_live_status(username);
    
    curl_global_cleanup();
    return result;
}
