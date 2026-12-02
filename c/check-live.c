// abstraction-provenance: {"artifact_sha256": "324e2d3a9e5afe28a7bc85c216fb20a1c29279808cacd5b1e90962bf42cf387f", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "c"}
// check-live.js — portiert nach c
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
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
static size_t write_callback(void *ptr, size_t size, size_t nmemb, struct string *s) {
    size_t new_len = s->len + size * nmemb;
    s->ptr = realloc(s->ptr, new_len + 1);
    if (s->ptr == NULL) {
        fprintf(stderr, "Speicher konnte nicht allokiert werden\n");
        exit(EXIT_FAILURE);
    }
    memcpy(s->ptr + s->len, ptr, size * nmemb);
    s->ptr[new_len] = '\0';
    s->len = new_len;
    return size * nmemb;
}

// Initialisiere String-Struktur
static void init_string(struct string *s) {
    s->len = 0;
    s->ptr = malloc(s->len + 1);
    if (s->ptr == NULL) {
        fprintf(stderr, "Speicher konnte nicht allokiert werden\n");
        exit(EXIT_FAILURE);
    }
    s->ptr[0] = '\0';
}

// Hole Raum-Informationen über TikTok-API
int get_room_info(const char* username, int* is_live, char** room_id, int* viewer_count) {
    CURL *curl;
    CURLcode res;
    struct string s;
    init_string(&s);
    
    char url[512];
    snprintf(url, sizeof(url), "https://www.tiktok.com/@%s/live", username);
    
    curl = curl_easy_init();
    if(curl) {
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, write_callback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &s);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_USERAGENT, "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36");
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 30L);
        
        res = curl_easy_perform(curl);
        if(res != CURLE_OK) {
            fprintf(stderr, "cURL Fehler: %s\n", curl_easy_strerror(res));
            curl_easy_cleanup(curl);
            free(s.ptr);
            return 1;
        }
        
        curl_easy_cleanup(curl);
        
        // Versuche, grundlegende Live-Informationen zu extrahieren
        // Hinweis: Dies ist eine vereinfachte Implementierung
        // In der Praxis würde man die offizielle API oder komplexere Parsing-Logik benötigen
        if (strstr(s.ptr, "live") != NULL || strstr(s.ptr, "Live") != NULL) {
            *is_live = 1;
            *room_id = strdup("unbekannt"); // In echter Implementierung würde dies aus dem JSON kommen
            *viewer_count = 0; // Viewer Count ist ohne spezifische API schwer zu extrahieren
        } else {
            *is_live = 0;
        }
        
        free(s.ptr);
        return 0;
    }
    return 1;
}

// @deprecated Legacy API probe. Not a canonical Live-status signal.
// See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

int main(int argc, char *argv[]) {
    const char* username;
    char clean_username[256];
    
    // Entferne @-Zeichen vom Anfang des Usernamens
    if (argc > 1) {
        username = argv[1];
        if (username[0] == '@') {
            strncpy(clean_username, username + 1, sizeof(clean_username) - 1);
            clean_username[sizeof(clean_username) - 1] = '\0';
            username = clean_username;
        }
    } else {
        username = "example_creator";
    }
    
    // Initialisiere cURL
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    int is_live;
    char* room_id = NULL;
    int viewer_count;
    
    if (get_room_info(username, &is_live, &room_id, &viewer_count) != 0) {
        fprintf(stderr, "Fehler beim Prüfen des Status: Verbindungsfehler\n");
        curl_global_cleanup();
        return 1;
    }
    
    if (is_live) {
        printf("✅ @%s IST LIVE!\n", username);
        printf("Stream ID: %s\n", room_id ? room_id : "unbekannt");
        printf("Zuschauer: %s\n", viewer_count > 0 ? "unbekannt" : "unbekannt");
        
        // Aktuelle Zeit ausgeben
        time_t now;
        time(&now);
        struct tm *local = localtime(&now);
        char time_str[100];
        strftime(time_str, sizeof(time_str), "%d.%m.%Y, %H:%M:%S", local);
        printf("Startzeit: %s\n", time_str);
    } else {
        printf("❌ @%s ist NICHT live.\n", username);
    }
    
    // Aufräumen
    if (room_id) {
        free(room_id);
    }
    
    curl_global_cleanup();
    return 0;
}
