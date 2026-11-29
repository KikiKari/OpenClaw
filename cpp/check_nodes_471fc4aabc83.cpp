// abstraction-provenance: {"artifact_sha256": "43b8122181d4d87407d61e531956830269ee4f2b30a3a403ce671922a3f3b524", "source_sha256": "5a841c728d9c1585b5c3191e88fdd38cf887a0d51560ce803b8c0172412bef3d", "target_language": "cpp"}
// check_nodes.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/check_nodes.py
// auch in: OpenClaw@gateway2:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <sstream>
#include <fstream>
#include <chrono>
#include <iomanip>
#include <algorithm>
#include <memory>
#include <stdexcept>
#include <thread>
#include <future>
#include <nlohmann/json.hpp>

using json = nlohmann::json;

// Node-Konfiguration (sollte aus config file geladen werden)
std::map<std::string, json> NODES = {
    {"node1", {
        {"always_available", true},
        {"capacity", "medium"},
        {"priority", 2},
        {"description", "Gateway-Master"}
    }},
    {"node2", {
        {"always_available", true},
        {"capacity", "medium"},
        {"priority", 3},
        {"description", "Stable Worker"}
    }},
    {"node3", {
        {"always_available", false},
        {"capacity", "medium"},
        {"priority", 4},
        {"description", "Bald verfügbar (nach Reorganisation)"}
    }},
    {"node5", {
        {"always_available", false},
        {"capacity", "low"},
        {"priority", 5},
        {"device", "Redmi Note 11S"},
        {"description", "Mobile (bei Internet verfügbar)"}
    }},
    {"node7", {
        {"always_available", true},
        {"capacity", "high"},
        {"priority", 1},
        {"description", "Docker Hauptarbeitspferd (bald verfügbar)"}
    }}
};

struct NodeStatus {
    std::string id;
    bool online = false;
    bool available = false;
    std::string response;
};

std::string execCommand(const std::string& cmd, int timeout_seconds = 5) {
    // Starte den Prozess
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    
    std::ostringstream result;
    char buffer[128];
    
    // Setze Timeout
    auto start_time = std::chrono::steady_clock::now();
    
    while (true) {
        if (fgets(buffer, sizeof buffer, pipe) != nullptr) {
            result << buffer;
        } else {
            break;
        }
        
        auto current_time = std::chrono::steady_clock::now();
        auto duration = std::chrono::duration_cast<std::chrono::seconds>(current_time - start_time);
        if (duration.count() >= timeout_seconds) {
            pclose(pipe);
            throw std::runtime_error("Timeout");
        }
    }
    
    int exit_code = pclose(pipe);
    if (exit_code != 0) {
        throw std::runtime_error("Command failed with exit code " + std::to_string(exit_code));
    }
    
    return result.str();
}

NodeStatus check_node_status(const std::string& node_id) {
    NodeStatus status;
    status.id = node_id;
    status.available = NODES[node_id].value("always_available", false);
    
    try {
        std::string command = "openclaw nodes status " + node_id;
        std::string output = execCommand(command);
        
        std::transform(output.begin(), output.end(), output.begin(), ::tolower);
        status.online = (output.find("online") != std::string::npos || 
                         output.find("active") != std::string::npos);
        
        status.response = output.substr(0, 100);
        if (status.response.empty()) {
            status.response = "No response";
        }
    } catch (const std::exception& e) {
        status.online = false;
        status.response = "Error: " + std::string(e.what());
    }
    
    return status;
}

void print_table(const std::vector<NodeStatus>& nodes_status) {
    std::cout << "\n" << std::string(90, '=') << std::endl;
    printf("%-8s %-12s %-12s %-10s %-10s %s\n", "Node", "Status", "Verfügbar", "Kapazität", "Priorität", "Gerät/Beschreibung");
    std::cout << std::string(90, '=') << std::endl;
    
    for (const auto& status : nodes_status) {
        std::string node_id = status.id;
        auto config = NODES[node_id];
        
        std::string status_icon = status.online ? "🟢 Online" : "🔴 Offline";
        std::string avail_icon = status.available ? "✅ Immer" : "📱 Bedingt";
        std::string capacity = config.value("capacity", std::string("unknown"));
        std::string priority = std::to_string(config.value("priority", 0));
        if (config.find("priority") == config.end()) {
            priority = "-";
        }
        std::string device = config.value("device", config.value("description", std::string("")));
        
        printf("%-8s %-12s %-12s %-10s %-10s %s\n", 
               node_id.c_str(), status_icon.c_str(), avail_icon.c_str(), 
               capacity.c_str(), priority.c_str(), device.c_str());
    }
    
    std::cout << std::string(90, '=') << std::endl;
    
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::cout << "\nGeprüft am: " << std::put_time(std::localtime(&time_t), "%Y-%m-%d %H:%M:%S") << std::endl;
}

void print_json(const std::vector<NodeStatus>& nodes_status) {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    
    json output;
    output["timestamp"] = std::ctime(&time_t);
    output["timestamp"].erase(output["timestamp"].find_last_not_of("\n") + 1);
    
    for (const auto& status : nodes_status) {
        json node_info;
        node_info["status"]["id"] = status.id;
        node_info["status"]["online"] = status.online;
        node_info["status"]["available"] = status.available;
        node_info["status"]["response"] = status.response;
        node_info["config"] = NODES[status.id];
        output["nodes"][status.id] = node_info;
    }
    
    std::cout << output.dump(2) << std::endl;
}

int main(int argc, char* argv[]) {
    std::string format = "table";
    std::string save_file = "";
    
    // Einfache Argumentverarbeitung
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if ((arg == "--format" || arg == "-f") && i + 1 < argc) {
            format = argv[++i];
        } else if ((arg == "--save" || arg == "-s") && i + 1 < argc) {
            save_file = argv[++i];
        }
    }
    
    std::cout << "🔍 Prüfe Node-Status..." << std::endl;
    
    // Prüfe alle Nodes
    std::vector<NodeStatus> nodes_status;
    std::vector<std::string> node_ids;
    for (const auto& pair : NODES) {
        node_ids.push_back(pair.first);
    }
    std::sort(node_ids.begin(), node_ids.end());
    
    for (const auto& node_id : node_ids) {
        std::cout << "  → " << node_id << "... ";
        std::cout.flush();
        
        NodeStatus status = check_node_status(node_id);
        nodes_status.push_back(status);
        
        std::cout << (status.online ? "✓" : "✗") << std::endl;
    }
    
    // Ausgabe
    if (format == "table") {
        print_table(nodes_status);
    } else {
        print_json(nodes_status);
    }
    
    // Speichern
    if (!save_file.empty()) {
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        
        json output;
        output["timestamp"] = std::ctime(&time_t);
        output["timestamp"].erase(output["timestamp"].find_last_not_of("\n") + 1);
        
        for (const auto& status : nodes_status) {
            json node_data;
            node_data["id"] = status.id;
            node_data["online"] = status.online;
            node_data["available"] = status.available;
            node_data["response"] = status.response;
            output["nodes"][status.id] = node_data;
        }
        
        std::ofstream file(save_file);
        if (file.is_open()) {
            file << output.dump(2) << std::endl;
            file.close();
            std::cout << "\n💾 Gespeichert: " << save_file << std::endl;
        }
    }
    
    // Zusammenfassung
    int online_count = 0;
    for (const auto& status : nodes_status) {
        if (status.online) {
            online_count++;
        }
    }
    std::cout << "\n📊 Zusammenfassung: " << online_count << "/" << nodes_status.size() << " Nodes online" << std::endl;
    
    return 0;
}
