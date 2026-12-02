// abstraction-provenance: {"artifact_sha256": "4fdf9f51a61698f7b7c65849bcb3b3e163750f9252df967cdb729dfdcde0248f", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "c"}
// check-nodes.ps1 — portiert nach c
// Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>

// Struktur für CURL Response
struct CurlResponse {
    char *data;
    size_t size;
    long statusCode;
};

// Callback Funktion zum Schreiben der empfangenen Daten
static size_t WriteCallback(void *contents, size_t size, size_t nmemb, struct CurlResponse *response) {
    size_t realsize = size * nmemb;
    char *ptr = realloc(response->data, response->size + realsize + 1);
    
    if (ptr == NULL) {
        fprintf(stderr, "Nicht genügend Speicher\n");
        return 0;
    }
    
    response->data = ptr;
    memcpy(&(response->data[response->size]), contents, realsize);
    response->size += realsize;
    response->data[response->size] = 0;
    
    return realsize;
}

// Funktion zur Überprüfung eines Knotens
void checkNode(const char *node, int timeoutSeconds) {
    CURL *curl;
    CURLcode res;
    struct CurlResponse response = {0};
    char url[1024];
    
    // URL zusammensetzen
    snprintf(url, sizeof(url), "%s/health", node);
    
    curl = curl_easy_init();
    if (curl) {
        // CURL Optionen setzen
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeoutSeconds);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
        
        // Anfrage ausführen
        res = curl_easy_perform(curl);
        
        if (res != CURLE_OK) {
            printf("FAIL %s -> %s\n", node, curl_easy_strerror(res));
        } else {
            // Status Code abrufen
            curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response.statusCode);
            printf("OK   %s -> %ld\n", node, response.statusCode);
        }
        
        curl_easy_cleanup(curl);
    } else {
        printf("FAIL %s -> Konnte CURL nicht initialisieren\n", node);
    }
    
    // Speicher freigeben
    if (response.data) {
        free(response.data);
    }
}

int main(int argc, char *argv[]) {
    // Standard Knoten
    const char *defaultNodes[] = {"http://localhost:8080", "http://localhost:8081"};
    int nodeCount = 2;
    int timeoutSeconds = 5;
    
    // Globale CURL Initialisierung
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    // Knoten überprüfen
    for (int i = 0; i < nodeCount; i++) {
        checkNode(defaultNodes[i], timeoutSeconds);
    }
    
    // Globale CURL Bereinigung
    curl_global_cleanup();
    
    return 0;
}
