// abstraction-provenance: {"artifact_sha256": "76635b218b40e494049ab48e49b61f13e75726e9b1255dd0d168f1574e775c16", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "c"}
// GatewayConnector.java — portiert nach c
// Quelle: java, OpenClaw@main:examples/GatewayConnector.java
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <curl/curl.h>

typedef struct {
    CURL *curl;
    char *base_url;
} GatewayConnector;

// Callback function to write response data to a buffer
struct WriteResult {
    char *data;
    size_t size;
};

static size_t WriteCallback(void *contents, size_t size, size_t nmemb, struct WriteResult *result) {
    size_t realsize = size * nmemb;
    result->data = realloc(result->data, result->size + realsize + 1);
    if (result->data == NULL) {
        fprintf(stderr, "Not enough memory\n");
        return 0;
    }
    memcpy(&(result->data[result->size]), contents, realsize);
    result->size += realsize;
    result->data[result->size] = 0;
    return realsize;
}

GatewayConnector* create_gateway_connector(const char *base_url) {
    GatewayConnector *connector = malloc(sizeof(GatewayConnector));
    if (!connector) {
        return NULL;
    }
    
    connector->base_url = strdup(base_url);
    if (!connector->base_url) {
        free(connector);
        return NULL;
    }
    
    connector->curl = curl_easy_init();
    if (!connector->curl) {
        free(connector->base_url);
        free(connector);
        return NULL;
    }
    
    // Set connection timeout to 5 seconds
    curl_easy_setopt(connector->curl, CURLOPT_CONNECTTIMEOUT, 5L);
    // Set total timeout to 5 seconds
    curl_easy_setopt(connector->curl, CURLOPT_TIMEOUT, 5L);
    // Follow redirects
    curl_easy_setopt(connector->curl, CURLOPT_FOLLOWLOCATION, 1L);
    
    return connector;
}

void destroy_gateway_connector(GatewayConnector *connector) {
    if (connector) {
        if (connector->curl) {
            curl_easy_cleanup(connector->curl);
        }
        if (connector->base_url) {
            free(connector->base_url);
        }
        free(connector);
    }
}

int check_health(GatewayConnector *connector) {
    CURLcode res;
    long response_code;
    char *url;
    struct WriteResult chunk = {0};
    
    if (!connector || !connector->base_url) {
        return -1;
    }
    
    // Build the full URL
    size_t url_len = strlen(connector->base_url) + strlen("/health") + 1;
    url = malloc(url_len);
    if (!url) {
        return -1;
    }
    
    snprintf(url, url_len, "%s/health", connector->base_url);
    
    // Set URL for the request
    curl_easy_setopt(connector->curl, CURLOPT_URL, url);
    
    // Set callback for writing response
    curl_easy_setopt(connector->curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(connector->curl, CURLOPT_WRITEDATA, &chunk);
    
    // Perform the request
    res = curl_easy_perform(connector->curl);
    
    // Get response code
    if (res == CURLE_OK) {
        curl_easy_getinfo(connector->curl, CURLINFO_RESPONSE_CODE, &response_code);
    } else {
        response_code = -1;
    }
    
    // Clean up
    free(url);
    if (chunk.data) {
        free(chunk.data);
    }
    
    return (int)response_code;
}

int main(int argc, char *argv[]) {
    const char *url;
    GatewayConnector *connector;
    int status;
    
    // Initialize curl globally
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    // Determine URL from command line or use default
    url = argc > 1 ? argv[1] : "http://localhost:8080";
    
    // Create connector
    connector = create_gateway_connector(url);
    if (!connector) {
        fprintf(stderr, "Failed to create gateway connector\n");
        curl_global_cleanup();
        return 1;
    }
    
    // Check health
    status = check_health(connector);
    
    // Print result
    printf("Gateway %s -> HTTP %d\n", url, status);
    
    // Clean up
    destroy_gateway_connector(connector);
    curl_global_cleanup();
    
    return 0;
}
