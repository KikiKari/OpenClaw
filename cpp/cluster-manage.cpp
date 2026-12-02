// abstraction-provenance: {"artifact_sha256": "0c8493e0a7e42f7717f8b18a62604bfc9b036f726e85d158c8ad67f35288bdef", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "cpp"}
// cluster-manage.ps1 — portiert nach cpp
// Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <thread>
#include <chrono>
#include <curl/curl.h>
#include <algorithm>

struct NodeResponse {
    bool success;
    long statusCode;
    std::string body;
    std::string error;
};

struct HealthResult {
    std::string node;
    std::string status;
    long code;
};

size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* userp) {
    size_t totalSize = size * nmemb;
    userp->append((char*)contents, totalSize);
    return totalSize;
}

NodeResponse invokeNodeRequest(const std::string& uri, const std::string& method = "GET", int timeoutSec = 5) {
    CURL* curl;
    CURLcode res;
    NodeResponse response;
    response.success = false;
    response.statusCode = 0;
    
    curl = curl_easy_init();
    if(curl) {
        std::string readBuffer;
        
        curl_easy_setopt(curl, CURLOPT_URL, uri.c_str());
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
        curl_easy_setopt(curl, CURLOPT_WRITEDATA, &readBuffer);
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeoutSec);
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        
        if (method == "POST") {
            curl_easy_setopt(curl, CURLOPT_POST, 1L);
        }
        
        res = curl_easy_perform(curl);
        
        if(res == CURLE_OK) {
            long http_code = 0;
            curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &http_code);
            response.success = true;
            response.statusCode = http_code;
            response.body = readBuffer;
        } else {
            response.error = curl_easy_strerror(res);
        }
        
        curl_easy_cleanup(curl);
    }
    
    return response;
}

std::vector<HealthResult> checkHealth(const std::vector<std::string>& nodes, int timeoutSec) {
    std::vector<HealthResult> results;
    
    for (const auto& node : nodes) {
        NodeResponse r = invokeNodeRequest(node + "/health", "GET", timeoutSec);
        HealthResult result;
        result.node = node;
        result.status = r.success ? "OK" : "FAIL";
        result.code = r.statusCode;
        results.push_back(result);
    }
    
    return results;
}

void printHealthResults(const std::vector<HealthResult>& results) {
    printf("%-20s %-10s %-10s\n", "Node", "Status", "Code");
    printf("----------------------------------------\n");
    for (const auto& result : results) {
        printf("%-20s %-10s %-10ld\n", result.node.c_str(), result.status.c_str(), result.code);
    }
    
    int failed = 0;
    for (const auto& result : results) {
        if (result.status == "FAIL") {
            failed++;
        }
    }
    
    if (failed > 0) {
        std::cerr << "WARNING: " << failed << " node(s) unreachable" << std::endl;
        exit(1);
    }
}

void restartNodes(const std::vector<std::string>& nodes, int timeoutSec) {
    for (const auto& node : nodes) {
        std::cout << "Restarting " << node << "..." << std::endl;
        NodeResponse r = invokeNodeRequest(node + "/admin/restart", "POST", timeoutSec);
        if (r.success) {
            std::cout << "  OK" << std::endl;
        } else {
            std::cout << "  WARN: " << r.error << std::endl;
        }
    }
}

void showStatus(const std::vector<std::string>& nodes, int timeoutSec) {
    for (const auto& node : nodes) {
        NodeResponse r = invokeNodeRequest(node + "/status", "GET", timeoutSec);
        std::cout << node << ": ";
        if (r.success) {
            std::cout << r.body << std::endl;
        } else {
            std::cout << r.error << std::endl;
        }
    }
}

int main(int argc, char* argv[]) {
    std::string action = "Health";
    std::vector<std::string> nodes = {"http://localhost:8080", "http://localhost:8081"};
    int timeoutSec = 5;
    
    // Simple argument parsing
    for (int i = 1; i < argc; i++) {
        std::string arg = argv[i];
        if (arg == "-Action" && i + 1 < argc) {
            action = argv[++i];
        } else if (arg == "-Nodes" && i + 1 < argc) {
            nodes.clear();
            std::string nodesStr = argv[++i];
            size_t pos = 0;
            while ((pos = nodesStr.find(",")) != std::string::npos) {
                nodes.push_back(nodesStr.substr(0, pos));
                nodesStr.erase(0, pos + 1);
            }
            nodes.push_back(nodesStr);
        } else if (arg == "-TimeoutSec" && i + 1 < argc) {
            timeoutSec = std::stoi(argv[++i]);
        }
    }
    
    // Initialize curl
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    if (action == "Health") {
        std::vector<HealthResult> results = checkHealth(nodes, timeoutSec);
        printHealthResults(results);
    } else if (action == "Restart") {
        restartNodes(nodes, timeoutSec);
    } else if (action == "Status") {
        showStatus(nodes, timeoutSec);
    }
    
    // Cleanup curl
    curl_global_cleanup();
    
    return 0;
}
