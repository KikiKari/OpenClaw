// abstraction-provenance: {"artifact_sha256": "3d7de23465c1db318b063d31171e8b98e7a3c0ac6d4b9f05b3cb2767609809b8", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "cpp"}
// cluster-ops.sh — portiert nach cpp
// Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <cstdlib>
#include <curl/curl.h>
#include <unistd.h>

// OpenClaw cluster operations — health check, restart, log tail

struct ClusterOps {
    std::vector<std::string> nodes;
    long timeout = 5;
    
    ClusterOps() {
        const char* env_nodes = std::getenv("OPENCLAW_NODES");
        if (env_nodes) {
            parseNodes(env_nodes);
        } else {
            nodes = {"localhost:8080", "localhost:8081"};
        }
    }
    
    void parseNodes(const std::string& env_str) {
        size_t start = 0;
        size_t pos = 0;
        while ((pos = env_str.find(' ', start)) != std::string::npos) {
            if (pos > start) {
                nodes.push_back(env_str.substr(start, pos - start));
            }
            start = pos + 1;
        }
        if (start < env_str.length()) {
            nodes.push_back(env_str.substr(start));
        }
    }
    
    static size_t writeCallback(void* contents, size_t size, size_t nmemb, void* userp) {
        return size * nmemb; // Discard content
    }
    
    void usage() {
        std::cerr << "Usage: cluster-ops [health|restart|logs]\n";
        std::exit(1);
    }
    
    bool health() {
        int ok = 0, fail = 0;
        CURL* curl = curl_easy_init();
        
        if (!curl) {
            std::cerr << "Failed to initialize curl\n";
            return false;
        }
        
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeout);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writeCallback);
        curl_easy_setopt(curl, CURLOPT_FAILONERROR, 1L);
        
        for (const auto& node : nodes) {
            std::string url = "http://" + node + "/health";
            curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
            
            CURLcode res = curl_easy_perform(curl);
            if (res == CURLE_OK) {
                std::cout << "  OK    " << node << "\n";
                ok++;
            } else {
                std::cout << "  FAIL  " << node << "\n";
                fail++;
            }
        }
        
        curl_easy_cleanup(curl);
        std::cout << "--- " << ok << " OK / " << fail << " FAIL\n";
        return fail == 0;
    }
    
    void restart() {
        CURL* curl = curl_easy_init();
        
        if (!curl) {
            std::cerr << "Failed to initialize curl\n";
            return;
        }
        
        curl_easy_setopt(curl, CURLOPT_CUSTOMREQUEST, "POST");
        curl_easy_setopt(curl, CURLOPT_TIMEOUT, timeout);
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, writeCallback);
        curl_easy_setopt(curl, CURLOPT_FAILONERROR, 1L);
        
        for (const auto& node : nodes) {
            std::cout << "Restarting " << node << "...\n";
            std::string url = "http://" + node + "/admin/restart";
            curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
            
            CURLcode res = curl_easy_perform(curl);
            if (res != CURLE_OK) {
                std::cout << "  WARNING: " << node << " did not respond\n";
            }
        }
        
        curl_easy_cleanup(curl);
    }
    
    void logs(const std::string& node_arg = "") {
        std::string node = node_arg.empty() ? nodes[0] : node_arg;
        std::cout << "Streaming logs from " << node << " (Ctrl+C to stop)...\n";
        
        CURL* curl = curl_easy_init();
        if (!curl) {
            std::cerr << "Failed to initialize curl\n";
            return;
        }
        
        std::string url = "http://" + node + "/logs/stream";
        curl_easy_setopt(curl, CURLOPT_URL, url.c_str());
        curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, NULL); // Use default write function
        curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
        
        curl_easy_perform(curl);
        curl_easy_cleanup(curl);
    }
};

int main(int argc, char* argv[]) {
    curl_global_init(CURL_GLOBAL_DEFAULT);
    
    ClusterOps ops;
    std::string command = (argc > 1) ? argv[1] : "health";
    
    if (command == "health") {
        bool success = ops.health();
        curl_global_cleanup();
        return success ? 0 : 1;
    } else if (command == "restart") {
        ops.restart();
    } else if (command == "logs") {
        std::string arg = (argc > 2) ? argv[2] : "";
        ops.logs(arg);
    } else {
        ops.usage();
    }
    
    curl_global_cleanup();
    return 0;
}
