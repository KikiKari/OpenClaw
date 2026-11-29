// abstraction-provenance: {"artifact_sha256": "ca05342bd97536651e83c4c076fc9a842bf655c0d1cdd048410b908e1f444254", "source_sha256": "8cb73cb9ea3a2ccee09205fcea5d8d2e1f29c369b21a3dfcf948b8029436a339", "target_language": "cpp"}
// node_health.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/node-health-monitor/scripts/node_health.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <map>
#include <sstream>
#include <chrono>
#include <filesystem>
#include <cstdlib>
#include <thread>
#include <stdexcept>
#include <memory>
#include <algorithm>
#include <iomanip>
#include <ctime>
#include <cstdio>

namespace fs = std::filesystem;

// Konfiguration
const std::string WORKSPACE = "/home/openclaw/.openclaw/workspace";
const std::string HEALTH_DB = WORKSPACE + "/db/health.db";
const std::string LOG_FILE = WORKSPACE + "/logs/node-health.log";

// Node-Definitionen
struct NodeConfig {
    std::string name;
    std::string host;
    std::string user;
    std::string ssh_key;
    bool critical = false;
    bool optional = false;
    int disk_warning = 85;
};

std::map<std::string, NodeConfig> NODES = {
    {"node1", {"Gateway", "localhost", "openclaw", "", true, false, 85}},
    {"node2", {"Worker", "100.92.155.34", "root", "~/.ssh/id_rsa", false, false, 85}},
    {"node3", {"Relay", "185.242.xxx.xxx", "root", "", false, false, 85}},
    {"node5", {"Redmi", "192.168.1.x", "openclaw", "", false, true, 85}}
};

enum class LogLevel {
    INFO,
    WARN,
    ERROR
};

std::string logLevelToString(LogLevel level) {
    switch(level) {
        case LogLevel::INFO: return "INFO";
        case LogLevel::WARN: return "WARN";
        case LogLevel::ERROR: return "ERROR";
        default: return "UNKNOWN";
    }
}

void log(const std::string& message, LogLevel level = LogLevel::INFO) {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%Y-%m-%d %H:%M:%S");
    std::string timestamp = ss.str();
    
    std::string entry = "[" + timestamp + "] [" + logLevelToString(level) + "] " + message;
    std::cout << entry << std::endl;
    
    // Ensure log directory exists
    fs::create_directories(fs::path(LOG_FILE).parent_path());
    
    std::ofstream file(LOG_FILE, std::ios::app);
    if (file.is_open()) {
        file << entry << std::endl;
    }
}

bool check_ping(const std::string& host, int timeout = 5) {
    try {
        std::string cmd = "ping -c 1 -W " + std::to_string(timeout) + " " + host + " >/dev/null 2>&1";
        int result = std::system(cmd.c_str());
        return WIFEXITED(result) && WEXITSTATUS(result) == 0;
    } catch (...) {
        return false;
    }
}

bool check_ssh(const NodeConfig& node_config) {
    std::string host = node_config.host;
    std::string user = node_config.user.empty() ? "root" : node_config.user;
    
    std::string cmd = "ssh -o ConnectTimeout=10 -o BatchMode=yes " + 
                     user + "@" + host + " 'echo \"OK\"' >/dev/null 2>&1";
    
    try {
        int result = std::system(cmd.c_str());
        return WIFEXITED(result) && WEXITSTATUS(result) == 0;
    } catch (...) {
        return false;
    }
}

struct NodeMetrics {
    std::string timestamp;
    bool available = false;
    double cpu = 0.0;
    double ram = 0.0;
    int disk = 0;
    double load = 0.0;
    std::string gateway_status;
};

NodeMetrics get_node_metrics(const NodeConfig& node_config) {
    NodeMetrics metrics;
    
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%Y-%m-%dT%H:%M:%S");
    metrics.timestamp = ss.str();
    
    std::string host = node_config.host;
    std::string user = node_config.user.empty() ? "root" : node_config.user;
    
    std::string cmd = "ssh -o ConnectTimeout=10 " + user + "@" + host + " '"
        "# CPU\n"
        "echo \"CPU:$(top -bn1 | grep \\\"Cpu(s)\\\" | awk \\\"{print \\\\\\$2}\\\" | cut -d\\\"%\\\" -f1)\"\n"
        "\n"
        "# RAM\n"
        "echo \"RAM:$(free | grep Mem | awk \\\"{print (\\\\\\$3/\\\\\\$2) * 100.0}\\\")\"\n"
        "\n"
        "# Disk\n"
        "echo \"DISK:$(df -h / | tail -1 | awk \\\"{print \\\\\\$5}\\\" | tr -d \\\"%\\\")\"\n"
        "\n"
        "# Load\n"
        "echo \"LOAD:$(uptime | awk -F\\\"load average:\\\" \\\"{print \\\\\\$2}\\\" | awk \\\"{print \\\\\\$1}\\\" | tr -d \\\",\\\")\"\n"
        "\n"
        "# Gateway Status\n"
        "if command -v openclaw >/dev/null 2>&1; then\n"
        "    systemctl is-active openclaw-gateway 2>/dev/null || echo \\\"GATEWAY:inactive\\\"\n"
        "fi\n"
        "' 2>/dev/null";
    
    try {
        FILE* pipe = popen(cmd.c_str(), "r");
        if (!pipe) {
            log("Failed to execute SSH command for " + node_config.name, LogLevel::ERROR);
            return metrics;
        }
        
        char buffer[128];
        std::string result = "";
        while (fgets(buffer, sizeof buffer, pipe) != nullptr) {
            result += buffer;
        }
        
        int exit_code = pclose(pipe);
        if (exit_code != 0) {
            log("SSH command failed for " + node_config.name, LogLevel::WARN);
            return metrics;
        }
        
        metrics.available = true;
        
        std::istringstream iss(result);
        std::string line;
        while (std::getline(iss, line)) {
            size_t pos = line.find(':');
            if (pos != std::string::npos) {
                std::string key = line.substr(0, pos);
                std::string value = line.substr(pos + 1);
                
                if (key == "CPU" && !value.empty()) {
                    try { metrics.cpu = std::stod(value); } catch (...) {}
                } else if (key == "RAM" && !value.empty()) {
                    try { metrics.ram = std::stod(value); } catch (...) {}
                } else if (key == "DISK" && !value.empty()) {
                    try { metrics.disk = std::stoi(value); } catch (...) {}
                } else if (key == "LOAD" && !value.empty()) {
                    try { metrics.load = std::stod(value); } catch (...) {}
                } else if (key == "GATEWAY") {
                    metrics.gateway_status = value;
                }
            }
        }
        
    } catch (const std::exception& e) {
        log("Error checking " + node_config.name + ": " + e.what(), LogLevel::ERROR);
    }
    
    return metrics;
}

struct Alert {
    std::string level;
    std::string message;
};

std::vector<Alert> check_alerts(const std::string& node_id, const NodeConfig& node_config, const NodeMetrics& metrics) {
    std::vector<Alert> alerts;
    
    // Verfügbarkeit
    if (!metrics.available) {
        if (!node_config.optional) {
            alerts.push_back({"CRITICAL", "Node " + node_config.name + " nicht erreichbar!"});
        }
    } else {
        // CPU
        if (metrics.cpu > 90) {
            alerts.push_back({"WARNING", "Node " + node_config.name + ": CPU bei " + std::to_string(metrics.cpu) + "%"});
        }
        
        // RAM
        if (metrics.ram > 90) {
            alerts.push_back({"WARNING", "Node " + node_config.name + ": RAM bei " + std::to_string(metrics.ram) + "%"});
        }
        
        // Disk
        int disk_threshold = node_config.disk_warning;
        if (metrics.disk > disk_threshold) {
            std::string level = metrics.disk > 95 ? "CRITICAL" : "WARNING";
            alerts.push_back({level, "Node " + node_config.name + ": Disk bei " + std::to_string(metrics.disk) + "%"});
        }
        
        // Gateway
        if (node_config.critical && metrics.gateway_status == "inactive") {
            alerts.push_back({"CRITICAL", "Node " + node_config.name + ": OpenClaw Gateway nicht aktiv!"});
        }
    }
    
    return alerts;
}

void send_alert(const Alert& alert) {
    try {
        std::string script_path = WORKSPACE + "/skills/channel-status-agent/scripts/channel_status.py";
        std::string cmd = "python3 " + script_path + " --type alert --message \"" + alert.level + ": " + alert.message + "\" >/dev/null 2>&1";
        std::system(cmd.c_str());
        log("Alert sent: " + alert.message);
    } catch (const std::exception& e) {
        log("Failed to send alert: " + std::string(e.what()), LogLevel::ERROR);
    }
}

int main(int argc, char* argv[]) {
    std::string node_arg = "all";
    std::string check_arg = "all";
    bool alert_flag = false;
    
    // Simple argument parsing
    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--node" && i + 1 < argc) {
            node_arg = argv[++i];
        } else if (arg == "--check" && i + 1 < argc) {
            check_arg = argv[++i];
        } else if (arg == "--alert") {
            alert_flag = true;
        }
    }
    
    // Nodes bestimmen
    std::vector<std::pair<std::string, NodeConfig>> nodes_to_check;
    
    if (node_arg == "all") {
        for (const auto& pair : NODES) {
            nodes_to_check.push_back(pair);
        }
    } else {
        auto it = NODES.find(node_arg);
        if (it != NODES.end()) {
            nodes_to_check.push_back(*it);
        } else {
            log("Unknown node: " + node_arg, LogLevel::ERROR);
            return 1;
        }
    }
    
    // Health-Checks durchführen
    std::vector<Alert> all_alerts;
    
    for (const auto& [node_id, node_config] : nodes_to_check) {
        log("Checking " + node_config.name + " (" + node_id + ")");
        
        // Ping
        if (check_arg == "ping" || check_arg == "all") {
            if (node_config.host != "localhost") {
                bool ping_ok = check_ping(node_config.host);
                log("  Ping: " + std::string(ping_ok ? "OK" : "FAILED"));
            }
        }
        
        // SSH
        if (check_arg == "ssh" || check_arg == "all") {
            bool ssh_ok = check_ssh(node_config);
            log("  SSH: " + std::string(ssh_ok ? "OK" : "FAILED"));
        }
        
        // Metriken
        if (check_arg == "metrics" || check_arg == "all") {
            NodeMetrics metrics = get_node_metrics(node_config);
            
            if (metrics.available) {
                log("  CPU: " + (metrics.cpu > 0 ? std::to_string(metrics.cpu) + "%" : "N/A"));
                log("  RAM: " + (metrics.ram > 0 ? std::to_string(metrics.ram) + "%" : "N/A"));
                log("  Disk: " + (metrics.disk > 0 ? std::to_string(metrics.disk) + "%" : "N/A"));
                log("  Load: " + (metrics.load > 0 ? std::to_string(metrics.load) : "N/A"));
            } else {
                log("  Metrics: UNAVAILABLE");
            }
            
            // Alerts prüfen
            auto alerts = check_alerts(node_id, node_config, metrics);
            all_alerts.insert(all_alerts.end(), alerts.begin(), alerts.end());
        }
    }
    
    // Alerts senden
    if (alert_flag && !all_alerts.empty()) {
        log("\nSending " + std::to_string(all_alerts.size()) + " alerts...");
        for (const auto& alert : all_alerts) {
            send_alert(alert);
        }
    } else if (!all_alerts.empty()) {
        log("\n" + std::to_string(all_alerts.size()) + " alerts found (use --alert to send)");
    } else {
        log("\nAll nodes healthy!");
    }
    
    return 0;
}
