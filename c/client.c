// abstraction-provenance: {"artifact_sha256": "14610a790deb5696a6a5f22e69169a4f95c3575ad2c6b02060bb758e2dc72aee", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "c"}
// client.py — portiert nach c
// Quelle: python, OpenClaw@main:openclaw/client.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>
#include <json-c/json.h>

// Structure to hold response data
struct ResponseData {
    char *data;
    size_t size;
};

// Callback function to write response data
static size_t WriteCallback(void *contents, size_t size, size_t nmemb, struct ResponseData *response) {
    size_t realsize = size * nmemb;
    char *ptr = realloc(response->data, response->size + realsize + 1);
    if (ptr == NULL) {
        fprintf(stderr, "Not enough memory\n");
        return 0;
    }
    response->data = ptr;
    memcpy(&(response->data[response->size]), contents, realsize);
    response->size += realsize;
    response->data[response->size] = 0;
    return realsize;
}

// GatewayClient structure
typedef struct {
    char *url;
    long timeout;
} GatewayClient;

// Initialize GatewayClient
GatewayClient* gateway_client_init(const char *url, long timeout) {
    GatewayClient *client = malloc(sizeof(GatewayClient));
    if (!client) return NULL;
    
    // Remove trailing slash if present
    size_t url_len = strlen(url);
    if (url[url_len - 1] == '/') {
        client->url = malloc(url_len);
        if (!client->url) {
            free(client);
            return NULL;
        }
        strncpy(client->url, url, url_len - 1);
        client->url[url_len - 1] = '\0';
    } else {
        client->url = malloc(url_len + 1);
        if (!client->url) {
            free(client);
            return NULL;
        }
        strcpy(client->url, url);
    }
    
    client->timeout = timeout;
    return client;
}

// Free GatewayClient
void gateway_client_free(GatewayClient *client) {
    if (client) {
        free(client->url);
        free(client);
    }
}

// Health check function
struct json_object* gateway_client_health(GatewayClient *client) {
    CURL *curl;
    CURLcode res;
    struct ResponseData response = {0};
    struct json_object *result = NULL;
    
    curl = curl_easy_init();
    if (!curl) return NULL;
    
    char *url = malloc(strlen(client->url) + strlen("/health") + 1);
    if (!url) {
        curl_easy_cleanup(curl);
        return NULL;
    }
    
    sprintf(url, "%s/health", client->url);
    
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, client->timeout);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
    
    res = curl_easy_perform(curl);
    if (res == CURLE_OK) {
        result = json_tokener_parse(response.data);
    }
    
    free(url);
    curl_easy_cleanup(curl);
    if (response.data) free(response.data);
    
    return result;
}

// Send function
struct json_object* gateway_client_send(GatewayClient *client, struct json_object *payload, const char *endpoint) {
    CURL *curl;
    CURLcode res;
    struct curl_slist *headers = NULL;
    struct ResponseData response = {0};
    struct json_object *result = NULL;
    
    curl = curl_easy_init();
    if (!curl) return NULL;
    
    // Default endpoint
    if (!endpoint) endpoint = "/api/agent";
    
    char *url = malloc(strlen(client->url) + strlen(endpoint) + 1);
    if (!url) {
        curl_easy_cleanup(curl);
        return NULL;
    }
    
    sprintf(url, "%s%s", client->url, endpoint);
    
    // Convert payload to string
    const char *payload_str = json_object_to_json_string(payload);
    size_t payload_len = strlen(payload_str);
    
    // Set headers
    headers = curl_slist_append(headers, "Content-Type: application/json");
    
    curl_easy_setopt(curl, CURLOPT_URL, url);
    curl_easy_setopt(curl, CURLOPT_POSTFIELDS, payload_str);
    curl_easy_setopt(curl, CURLOPT_POSTFIELDSIZE, (long)payload_len);
    curl_easy_setopt(curl, CURLOPT_HTTPHEADER, headers);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, client->timeout);
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response);
    
    res = curl_easy_perform(curl);
    if (res == CURLE_OK) {
        result = json_tokener_parse(response.data);
    }
    
    free(url);
    curl_slist_free_all(headers);
    curl_easy_cleanup(curl);
    if (response.data) free(response.data);
    
    return result;
}
