// abstraction-provenance: {"artifact_sha256": "9bdb6d2b3183eb3584132e91f5d22cdf411cfb5c0a3078d5b953f22ee2b7a251", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "cpp"}
// GatewayConnector.java — portiert nach cpp
// Quelle: java, OpenClaw@main:examples/GatewayConnector.java
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <chrono>
#include <curl/curl.h>

class GatewayConnector {
private:
    std::string baseUrl;
    
    // Callback function to handle CURL response data
    static size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
        size_t totalSize = size * nmemb;
        userp->append((char*)contents, totalSize);
        return totalSize;
    }

public:
    GatewayConnector(const std::string& baseUrl) : baseUrl(baseUrl) {
        // Initialize CURL globally (should be done once in the application)
        curl_global_init(CURL_GLOBAL_DEFAULT);
    }
    
    ~GatewayConnector() {
        curl_global_cleanup();
    }

    long checkHealth() {
        CURL* curl = curl_easy_init();
        if (!curl) {
            throw std::runtime_error("Failed to initialize CURL");
        }
        
        std::string url = baseUrl + "/health";
        std::string response_data;
        
        // Set URL
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        
        // Set timeout to 5 seconds
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, 5L);
        curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 5L);
        
        // Follow redirects
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        
        // Set callback for writing response data
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response_data);
        
        // Perform the request
        CURLcode res = curl_easy_perform(curl);
        
        long http_code = 0;
        if (res == CURLE_OK) {
            // Get HTTP response code
            curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &http_code);
        } else {
            // If there was an error with the request itself
            http_code = -1;
        }
        
        curl_easy_cleanup(curl);
        
        if (res != CURLE_OK) {
            throw std::runtime_error("CURL request failed: " + std::string(curl_easy_strerror(res)));
        }
        
        return http_code;
    }
};

int main(int argc, char* argv[]) {
    std::string url = argc > 1 ? argv[1] : "http://localhost:8080";
    
    try {
        GatewayConnector connector(url);
        long status = connector.checkHealth();
        std::cout << "Gateway " << url << " -> HTTP " << status << std::endl;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
    
    return 0;
}
