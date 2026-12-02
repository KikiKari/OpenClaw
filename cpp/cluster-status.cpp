// abstraction-provenance: {"artifact_sha256": "8184b364739427f3aa159321816d0965dfa4dff13143bc5d41a5ef911dff9038", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "cpp"}
// cluster-status.rb — portiert nach cpp
// Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <sstream>
#include <curl/curl.h>
#include <cstdlib>

struct NodeResult {
    std::string node;
    long status;
    bool ok;
    std::string error;
};

static size_t WriteCallback(void* contents, size_t size, size_t nmemb, std::string* response) {
    size_t totalSize = size * nmemb;
    response->append((char*)contents, totalSize);
    return totalSize;
}

NodeResult check_node(const std::string& host, const std::string& port) {
    CURL* curl;
    CURLcode res;
    std::string response_body;
    long response_code = 0;
    
    curl = curl_easy_init();
    if (!curl) {
        return {host + ":" + port, 0, false, "Failed to initialize CURL"};
    }
    
    std::string url = "http://" + host + ":" + port + "/health";
    curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
    curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, WriteCallback);
    curl_easy_setopt(curl, CURLOPT_WRITEDATA, &response_body);
    curl_easy_setopt(curl, CURLOPT_TIMEOUT, 3L);
    curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 3L);
    
    res = curl_easy_perform(curl);
    
    if (res == CURLE_OK) {
        curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &response_code);
        curl_easy_cleanup(curl);
        bool is_ok = (response_code == 200);
        return {host + ":" + port, response_code, is_ok, ""};
    } else {
        std::string error_msg = curl_easy_strerror(res);
        curl_easy_cleanup(curl);
        return {host + ":" + port, 0, false, error_msg};
    }
}

std::vector<std::string> split(const std::string& str, char delimiter) {
    std::vector<std::string> tokens;
    std::stringstream ss(str);
    std::string token;
    
    while (std::getline(ss, token, delimiter)) {
        tokens.push_back(token);
    }
    
    return tokens;
}

int main() {
    const char* nodes_env = std::getenv("OPENCLAW_NODES");
    std::string nodes_str = nodes_env ? nodes_env : "localhost:8080,localhost:8081";
    std::vector<std::string> nodes = split(nodes_str, ',');
    
    std::vector<NodeResult> results;
    
    for (const auto& node : nodes) {
        std::vector<std::string> parts = split(node, ':');
        std::string host = parts[0];
        std::string port = parts.size() > 1 ? parts[1] : "8080";
        
        results.push_back(check_node(host, port));
    }
    
    for (const auto& result : results) {
        std::cout << (result.ok ? "✓" : "✗") << " " << result.node << " — " << result.status << std::endl;
    }
    
    return 0;
}
