// abstraction-provenance: {"artifact_sha256": "9eec163cb11ac9c4ce228e5f47448a01cd3c25551451047668a607e3e109e54a", "source_sha256": "8621f6f7e524474de82b3d877ee62bbcbd9fa3b247b69c437b063b71fa995f5a", "target_language": "cpp"}
// ops-hub-heartbeat.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:scripts/ops-hub-heartbeat.js
// auch in: OpenClaw@gateway2:scripts/ops-hub-heartbeat.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <chrono>
#include <iomanip>
#include <filesystem>
#include <exception>

namespace fs = std::filesystem;

// Aktualisiere den Statusbericht mit aktueller Zeit
const std::string statusPath = fs::current_path().parent_path().string() + "/docs/ops-hub/status.md";

std::string getCurrentTime() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%d.%m.%Y, %H:%M:%S");
    return ss.str();
}

void updateHeartbeat() {
    std::ifstream file(statusPath);
    if (!file.is_open()) {
        std::cerr << "❌ Konnte status.md nicht lesen: " << strerror(errno) << std::endl;
        return;
    }

    std::stringstream buffer;
    buffer << file.rdbuf();
    std::string content = buffer.str();
    file.close();

    std::string now = getCurrentTime();
    size_t pos = content.find("Letzter Heartbeat:");
    if (pos != std::string::npos) {
        size_t endPos = content.find("\n", pos);
        if (endPos != std::string::npos) {
            content.replace(pos, endPos - pos, "Letzter Heartbeat: " + now);
        } else {
            content.replace(pos, std::string::npos, "Letzter Heartbeat: " + now);
        }
    }

    std::ofstream outFile(statusPath);
    if (!outFile.is_open()) {
        std::cerr << "❌ Konnte status.md nicht schreiben: " << strerror(errno) << std::endl;
        return;
    }

    outFile << content;
    outFile.close();
    std::cout << "✅ Heartbeat aktualisiert: " << now << std::endl;
}

int main() {
    updateHeartbeat();
    return 0;
}
