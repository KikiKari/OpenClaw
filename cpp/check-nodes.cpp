// abstraction-provenance: {"artifact_sha256": "c63791d7564ea1aca42f6b597456c90a473e23cbd6468c368eb0011ee8d3ba40", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "cpp"}
// check-nodes.ps1 — portiert nach cpp
// Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <chrono>
#include <thread>
#include <curl/curl.h>

// Callback function to write response data (we don't need it but curl requires it)
size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    return size * nmemb;
}

void checkNode(const std::string& node, int timeoutSeconds) {
    CURL* curl;
    CURLcode res;
    long statusCode = 0;
    
    curl = curl_easy_init();
    if(curl) {
        std::string url = node + "/health";
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeoutSeconds);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        
        // Perform the request
        res = curl_easy_perform(curl);
        
        if(res == CURLE_OK) {
            curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &statusCode);
            std::cout << "OK   " << node << " -> " << statusCode << std::endl;
        } else {
            std::string errorMsg = curl_easy_strerror(res);
            std::cout << "FAIL " << node << " -> " << errorMsg << std::endl;
        }
        
        curl_easy_cleanup(curl);
    } else {
        std::cout << "FAIL " << node << " -> Failed to initialize curl" << std::endl;
    }
}

int main(int argc, char* argv[]) {
    // Default nodes and timeout
    std::vector<std::string> nodes = {"http://localhost:8080", "http://localhost:8081"};
    int timeoutSeconds = 5;
    
    // Parse command line arguments (basic implementation)
    // In a real application, you might want to use a proper argument parser
    for(int i = 1; i < argc; i++) {
        std::string arg = argv[i];
        if(arg == "-timeout" && i + 1 < argc) {
            timeoutSeconds = std::stoi(argv[++i]);
        }
        // For simplicity, we're not implementing node list parsing from command line
        // You could extend this to parse a comma-separated list of nodes
    }
    
    // Initialize curl globally
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    // Check each node
    for(const auto& node : nodes) {
        checkNode(node, timeoutSeconds);
    }
    
    // Cleanup curl globally
    curl_global_cleanup();
    
    return 0;
}
