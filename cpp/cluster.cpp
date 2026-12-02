// abstraction-provenance: {"artifact_sha256": "d98fe85e2c80cc50d72107bdbc650c0752d23bf8c6b64b99763ed7cba7e5b6a0", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "cpp"}
// cluster.py — portiert nach cpp
// Quelle: python, OpenClaw@main:openclaw/cluster.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <vector>
#include <string>
#include <functional>
#include <exception>
#include <thread>
#include <future>
#include <algorithm>

#include "client.h"

class ClusterManager {
public:
    /** Manages a pool of OpenClaw gateway nodes. */
    
    ClusterManager(const std::vector<std::string>& nodes) {
        for (const auto& node : nodes) {
            this->nodes.emplace_back(node);
        }
    }

    std::vector<std::map<std::string, std::string>> health_check() {
        std::vector<std::future<std::map<std::string, std::string>>> futures;
        
        for (auto& client : this->nodes) {
            futures.push_back(std::async(std::launch::async, [&client]() {
                std::map<std::string, std::string> result;
                result["url"] = client.get_url();
                
                try {
                    client.health();
                    result["status"] = "ok";
                } catch (const std::exception& exc) {
                    result["status"] = "error";
                    result["error"] = exc.what();
                }
                
                return result;
            }));
        }
        
        std::vector<std::map<std::string, std::string>> results;
        for (auto& future : futures) {
            results.push_back(future.get());
        }
        
        return results;
    }

    std::vector<std::map<std::string, std::string>> broadcast(const std::map<std::string, std::string>& payload) {
        std::vector<std::map<std::string, std::string>> results;
        
        for (auto& node : this->nodes) {
            results.push_back(node.send(payload));
        }
        
        return results;
    }

private:
    std::vector<GatewayClient> nodes;
};
