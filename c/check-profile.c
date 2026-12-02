// abstraction-provenance: {"artifact_sha256": "e52e9585581a433e999f0d324b33c61c5ca8009fa0b96c23997e30851fc2f2cf", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "c"}
// check-profile.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <curl/curl.h>
#include <json-c/json.h>

// Struktur für HTTP-Antwort
struct string {
    char *ptr;
    size_t len;
};

// Callback-Funktion für curl
static size_t WriteCallback(void *contents, size_t size, size_t nmemb, struct string *s) {
    size_t new_len = s->len + size * nmemb;
    s->ptr = realloc(s->ptr, new_len + 1);
    if (s->ptr == NULL) {
        fprintf(stderr, "Speicher nicht verfügbar\n");
        exit(EXIT_FAILURE);
    }
    memcpy(s->ptr + s->len, contents, size * nmemb);
    s->ptr[new_len] = '\0';
    s->len = new_len;
    return size * nmemb;
}

// Aktuelle Zeit als ISO-String
char* get_current_time() {
    static char buffer[100];
    time_t rawtime;
    struct tm *timeinfo;
    
    time(&rawtime);
    timeinfo = gmtime(&rawtime);
    strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%SZ", timeinfo);
    return buffer;
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Verwendung: %s <Benutzername>\n", argv[0]);
        return 1;
    }
    
    const char *username = argv[1];
    
    CURL *curl;
    CURLcode res;
    struct string s;
    
    s.len = 0;
    s.ptr = malloc(1);
    if (s.ptr == NULL) {
        fprintf(stderr, "Speicher nicht verfügbar\n");
        return 1;
    }
    s.ptr[0] = '\0';
    
    curl_global_init(CURL_GLOBAL_DEFAULT);
    curl = curl_easy_init();
    
    if(curl) {
        char url[256];
        snprintf(url, sizeof(url), "https://www.tiktok.com/@%s", username);
        
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &s);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
        
        res = curl_easy_perform(curl);
        
        if(res != CURLE_OK) {
            json_object *error_obj = json_object_new_object();
            json_object_object_add(error_obj, "error", json_object_new_boolean(1));
            json_object_object_add(error_obj, "message", json_object_new_string(curl_easy_strerror(res)));
            printf("%s\n", json_object_to_json_string_ext(error_obj, JSON_C_TO_STRING_PRETTY));
            json_object_put(error_obj);
            free(s.ptr);
            curl_easy_cleanup(curl);
            curl_global_cleanup();
            return 1;
        }
        
        // Einfache Prüfung auf Live-Indikatoren (vereinfachte Version)
        int live_icon = strstr(s.ptr, "data-e2e=\"live-icon\"") != NULL;
        int live_badge = strstr(s.ptr, "LIVE") != NULL;
        int live_link = strstr(s.ptr, "/live") != NULL;
        int live_indicator = strstr(s.ptr, "live-indicator") != NULL || strstr(s.ptr, "LiveBadge") != NULL;
        
        int is_live = live_icon || live_badge || live_link || live_indicator;
        
        json_object *result = json_object_new_object();
        json_object_object_add(result, "username", json_object_new_string(username));
        json_object_object_add(result, "isLive", json_object_new_boolean(is_live));
        json_object_object_add(result, "url", json_object_new_string(url));
        json_object_object_add(result, "timestamp", json_object_new_string(get_current_time()));
        
        json_object *indicators = json_object_new_object();
        json_object_object_add(indicators, "liveIcon", json_object_new_boolean(live_icon));
        json_object_object_add(indicators, "liveBadge", json_object_new_boolean(live_badge));
        json_object_object_add(indicators, "liveBorder", json_object_new_boolean(0)); // Nicht implementiert
        json_object_object_add(indicators, "liveLink", json_object_new_boolean(live_link));
        json_object_object_add(indicators, "liveIndicator", json_object_new_boolean(live_indicator));
        json_object_object_add(result, "indicators", indicators);
        
        printf("%s\n", json_object_to_json_string_ext(result, JSON_C_TO_STRING_PRETTY));
        
        json_object_put(result);
        free(s.ptr);
        curl_easy_cleanup(curl);
        curl_global_cleanup();
        
        return is_live ? 0 : 1;
    }
    
    free(s.ptr);
    curl_global_cleanup();
    return 1;
}
