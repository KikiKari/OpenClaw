// abstraction-provenance: {"artifact_sha256": "70d7b613c971183a09b6fb823d584b690f89c1b868571b86f89007c94c2c87b8", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "c"}
// cluster-manage.ps1 — portiert nach c
// Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>

// Struktur für HTTP-Antwort
struct HttpResponse {
    char *data;
    size_t size;
    long status_code;
};

// Callback-Funktion zum Schreiben der HTTP-Antwort
size_t WriteCallback(void *contents, size_t size, size_t nmemb, struct HttpResponse *response) {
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

// Funktion zum Ausführen einer HTTP-Anfrage
struct HttpResponse* InvokeNodeRequest(const char *url, const char *method) {
    CURL *curl;
    CURLcode res;
    struct HttpResponse *response = malloc(sizeof(struct HttpResponse));
    if (!response) return NULL;
    
    response->data = malloc(1);
    response->data[0] = '\0';
    response->size = 0;
    
    curl = curl_easy_init();
    if (curl) {
        curl_easy_setopt(curl, CURLOPT_URL, url);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, response);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 5L); // Timeout in Sekunden
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        
        if (strcmp(method, "POST") == 0) {
            curl_easy_setopt(curl, CURLOPT_POST, 1L);
        }
        
        res = curl_easy_perform(curl);
        if (res != CURLE_OK) {
            fprintf(stderr, "cURL Fehler: %s\n", curl_easy_strerror(res));
            response->status_code = 0;
        } else {
            curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response->status_code);
        }
        curl_easy_cleanup(curl);
    }
    return response;
}

// Freigeben des Speichers für HttpResponse
void FreeHttpResponse(struct HttpResponse *response) {
    if (response) {
        free(response->data);
        free(response);
    }
}

int main(int argc, char *argv[]) {
    const char *action = "Health";
    const char *nodes[] = {"http://localhost:8080", "http://localhost:8081"};
    int node_count = 2;
    int timeout_sec = 5;
    int i;
    
    // Initialisierung von cURL
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    if (strcmp(action, "Health") == 0) {
        int failed = 0;
        printf("%-25s %-10s %-4s\n", "Node", "Status", "Code");
        printf("------------------------- ---------- ----\n");
        
        for (i = 0; i < node_count; i++) {
            char url[256];
            snprintf(url, sizeof(url), "%s/health", nodes[i]);
            
            struct HttpResponse *response = InvokeNodeRequest(url, "GET");
            if (response) {
                const char *status = response->status_code == 200 ? "OK" : "FAIL";
                printf("%-25s %-10s %ld\n", nodes[i], status, response->status_code);
                if (response->status_code != 200) {
                    failed++;
                }
                FreeHttpResponse(response);
            } else {
                printf("%-25s %-10s %d\n", nodes[i], "FAIL", 0);
                failed++;
            }
        }
        
        if (failed > 0) {
            fprintf(stderr, "Warnung: %d Knoten nicht erreichbar\n", failed);
            curl_global_cleanup();
            return 1;
        }
    } 
    else if (strcmp(action, "Restart") == 0) {
        for (i = 0; i < node_count; i++) {
            char url[256];
            snprintf(url, sizeof(url), "%s/admin/restart", nodes[i]);
            
            printf("Starte %s neu...\n", nodes[i]);
            struct HttpResponse *response = InvokeNodeRequest(url, "POST");
            if (response) {
                if (response->status_code == 200) {
                    printf("  OK\n");
                } else {
                    printf("  WARNUNG: HTTP %ld\n", response->status_code);
                }
                FreeHttpResponse(response);
            } else {
                printf("  WARNUNG: Anfrage fehlgeschlagen\n");
            }
        }
    } 
    else if (strcmp(action, "Status") == 0) {
        for (i = 0; i < node_count; i++) {
            char url[256];
            snprintf(url, sizeof(url), "%s/status", nodes[i]);
            
            struct HttpResponse *response = InvokeNodeRequest(url, "GET");
            if (response) {
                if (response->status_code == 200) {
                    printf("%s: %s\n", nodes[i], response->data);
                } else {
                    printf("%s: HTTP %ld\n", nodes[i], response->status_code);
                }
                FreeHttpResponse(response);
            } else {
                printf("%s: Anfrage fehlgeschlagen\n", nodes[i]);
            }
        }
    }
    
    curl_global_cleanup();
    return 0;
}
