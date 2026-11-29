// abstraction-provenance: {"artifact_sha256": "a971af514dff0156aa34f580b384b8c310fe6b0227c590a8f8e14d91fd0625b1", "source_sha256": "705cb2cc5900c507db1038d107f06e2f8452a95c37d0611cd27dfe2ed61dd498", "target_language": "cpp"}
// channel_status.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/channel-status-agent/scripts/channel_status.py
// auch in: OpenClaw@gateway2:skills/channel-status-agent/scripts/channel_status.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <sstream>
#include <vector>
#include <map>
#include <chrono>
#include <iomanip>
#include <filesystem>
#include <cstdlib>
#include <memory>
#include <stdexcept>
#include <cstdio>
#include <array>

// Konfiguration
const std::string WORKSPACE = "/home/openclaw/.openclaw/workspace";
const std::string LOGS_DB = WORKSPACE + "/db/logs.db";
const std::string CONFIG_FILE = WORKSPACE + "/config/channel-status.json";
const std::string LOG_FILE = WORKSPACE + "/logs/channel-status.log";

void log(const std::string& message, const std::string& level = "INFO") {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(now.time_since_epoch()) % 1000;
    
    std::tm tm;
    localtime_r(&time_t, &tm);
    
    std::ostringstream oss;
    oss << std::put_time(&tm, "%Y-%m-%d %H:%M:%S");
    std::string timestamp = oss.str();
    
    std::string entry = "[" + timestamp + "] [" + level + "] " + message;
    std::cout << entry << std::endl;
    
    std::ofstream logFile(LOG_FILE, std::ios::app);
    if (logFile.is_open()) {
        logFile << entry << std::endl;
        logFile.close();
    }
}

std::string execCommand(const std::vector<std::string>& cmd) {
    std::string commandStr;
    for (size_t i = 0; i < cmd.size(); ++i) {
        if (i > 0) commandStr += " ";
        commandStr += cmd[i];
    }
    
    std::array<char, 128> buffer;
    std::string result;
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(commandStr.c_str(), "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    return result;
}

struct NodeInfo {
    std::string name;
    std::string status;
    std::string reason;
};

struct SystemStatus {
    std::string timestamp;
    std::map<std::string, NodeInfo> nodes;
    std::map<std::string, std::string> agents;
    std::map<std::string, std::string> system;
};

SystemStatus get_system_status() {
    SystemStatus status;
    
    // Timestamp
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::tm tm;
    localtime_r(&time_t, &tm);
    std::ostringstream oss;
    oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%S");
    status.timestamp = oss.str();
    
    // Node-Status (vereinfacht)
    status.nodes["node1"] = {"Gateway", "online", ""};
    status.nodes["node2"] = {"Worker", "online", ""};
    status.nodes["node3"] = {"Relay", "offline", "disk full"};
    status.nodes["node5"] = {"Redmi", "intermittent", ""};
    status.nodes["node7"] = {"Docker", "planned", ""};
    
    // Agent-Status aus Cron
    try {
        std::string crontabOutput = execCommand({"crontab", "-l"});
        int count = 0;
        std::istringstream iss(crontabOutput);
        std::string line;
        while (std::getline(iss, line)) {
            if (line.find("#") == std::string::npos && !line.empty()) {
                count++;
            }
        }
        status.agents["active_crons"] = std::to_string(count);
    } catch (...) {
        status.agents["active_crons"] = "unknown";
    }
    
    // System-Metriken
    try {
        // Disk usage
        std::string dfOutput = execCommand({"df", "-h", "/"});
        std::istringstream iss(dfOutput);
        std::string line;
        while (std::getline(iss, line)) {
            if (line.find("/") != std::string::npos && line.find("%") != std::string::npos) {
                std::istringstream lineIss(line);
                std::string part;
                std::vector<std::string> parts;
                while (lineIss >> part) {
                    parts.push_back(part);
                }
                if (parts.size() >= 5) {
                    status.system["disk_used"] = parts[4];
                }
                break;
            }
        }
        
        // RAM usage
        std::string freeOutput = execCommand({"free", "-h"});
        std::istringstream ramIss(freeOutput);
        std::string ramLine;
        while (std::getline(ramIss, ramLine)) {
            if (ramLine.find("Mem:") != std::string::npos) {
                std::istringstream lineIss(ramLine);
                std::string part;
                std::vector<std::string> parts;
                while (lineIss >> part) {
                    parts.push_back(part);
                }
                if (parts.size() >= 3) {
                    status.system["ram_total"] = parts[1];
                    status.system["ram_used"] = parts[2];
                }
                break;
            }
        }
    } catch (...) {
        // Ignoriere Fehler
    }
    
    return status;
}

std::string getCurrentTimeFormatted(const std::string& format) {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::tm tm;
    localtime_r(&time_t, &tm);
    std::ostringstream oss;
    oss << std::put_time(&tm, format.c_str());
    return oss.str();
}

std::string format_daily_status(const SystemStatus& status) {
    int online = 0;
    for (const auto& pair : status.nodes) {
        if (pair.second.status == "online") {
            online++;
        }
    }
    
    std::string message = "📊 **Täglicher Status-Report**\n";
    message += "🗓️ " + getCurrentTimeFormatted("%Y-%m-%d %H:%M") + "\n\n";
    message += "**🖥️ Nodes (" + std::to_string(online) + "/5 online):**\n";
    
    for (const auto& pair : status.nodes) {
        const NodeInfo& info = pair.second;
        std::string emoji;
        if (info.status == "online") {
            emoji = "🟢";
        } else if (info.status == "offline") {
            emoji = "🔴";
        } else {
            emoji = "🟡";
        }
        
        message += emoji + " " + info.name + ": " + info.status;
        if (!info.reason.empty()) {
            message += " (" + info.reason + ")";
        }
        message += "\n";
    }
    
    message += "\n**🤖 Agents:**\n";
    message += "Aktive Cron-Jobs: " + status.agents.at("active_crons") + "\n";
    
    if (status.system.find("disk_used") != status.system.end()) {
        message += "\n**💾 System:**\n";
        message += "Disk: " + status.system.at("disk_used") + " belegt\n";
        message += "RAM: " + status.system.at("ram_used") + " / " + status.system.at("ram_total") + "\n";
    }
    
    return message;
}

std::string format_weekly_status(const SystemStatus& status) {
    std::string message = "📈 **Wöchentlicher Report**\n";
    message += "📅 Woche " + getCurrentTimeFormatted("%V") + " - " + getCurrentTimeFormatted("%Y") + "\n\n";
    message += "**Zusammenfassung:**\n";
    message += "- 5 aktive Sub-Agents\n";
    message += "- 11 Skills synchronisiert\n";
    message += "- 3 neue Features implementiert\n\n";
    message += "**Top-Ereignisse:**\n";
    message += "1. ClawHub-Git Sync implementiert ✅\n";
    message += "2. Node 3 Disk voll (95%) ⚠️\n";
    message += "3. Channel-Status-Agent aktiviert 🆕\n\n";
    message += "**Geplante Wartungen:**\n";
    message += "- Node 3: Disk-Cleanup erforderlich\n";
    message += "- Node 7: Docker-Setup ausstehend\n";
    
    return message;
}

bool send_to_channel(const std::string& message, const std::string& channel_type = "telegram", const std::string& channel_id = "-1002381931352") {
    if (channel_type == "telegram") {
        std::string cmd = "openclaw message send --target " + channel_id + " --message \"" + message + "\"";
        
        try {
            int result = std::system(cmd.c_str());
            if (result == 0) {
                log("Message sent to " + channel_type + " " + channel_id);
                return true;
            } else {
                log("Failed to send message", "ERROR");
                return false;
            }
        } catch (const std::exception& e) {
            log("Send error: " + std::string(e.what()), "ERROR");
            return false;
        }
    } else {
        log("Channel type " + channel_type + " not implemented", "WARN");
        return false;
    }
}

int main(int argc, char* argv[]) {
    std::map<std::string, std::string> args;
    
    for (int i = 1; i < argc; i++) {
        std::string arg = argv[i];
        if (arg == "--type" && i + 1 < argc) {
            args["type"] = argv[++i];
        } else if (arg == "--message" && i + 1 < argc) {
            args["message"] = argv[++i];
        } else if (arg == "--channel" && i + 1 < argc) {
            args["channel"] = argv[++i];
        } else if (arg == "--dry-run") {
            args["dry-run"] = "true";
        }
    }
    
    if (args.find("type") == args.end()) {
        std::cerr << "Usage: " << argv[0] << " --type [daily|weekly|alert] [--message MESSAGE] [--channel CHANNEL] [--dry-run]" << std::endl;
        return 1;
    }
    
    // Erstelle Log-Verzeichnis falls nicht vorhanden
    std::filesystem::create_directories(std::filesystem::path(LOG_FILE).parent_path());
    
    log("Starting " + args["type"] + " status update");
    
    // Status sammeln
    SystemStatus status = get_system_status();
    
    // Message formatieren
    std::string message;
    if (args["type"] == "daily") {
        message = format_daily_status(status);
    } else if (args["type"] == "weekly") {
        message = format_weekly_status(status);
    } else if (args["type"] == "alert") {
        message = "🚨 **ALERT**\n" + (args.find("message") != args.end() ? args["message"] : "Manual alert");
    }
    
    // Senden oder Dry-Run
    if (args.find("dry-run") != args.end()) {
        std::cout << "\n--- DRY RUN ---" << std::endl;
        std::cout << message << std::endl;
        std::cout << "--- END ---" << std::endl;
    } else {
        std::string channelId = args.find("channel") != args.end() ? args["channel"] : "-1002381931352";
        send_to_channel(message, "telegram", channelId);
    }
    
    log("Status update completed");
    
    return 0;
}
