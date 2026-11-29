// abstraction-provenance: {"artifact_sha256": "c3499e78b73d44921146f1d7f937ae9ffc9e255d5bfc85158846eb0d0cfdccc9", "source_sha256": "04afaeaf031d1de3a9c71606dba8c1d6ea78b3b575d8ecf94af9256d4dc3886d", "target_language": "cpp"}
// post-nodes-report.js — portiert nach cpp
// Quelle: javascript, OpenClaw@gateway1:scripts/post-nodes-report.js
// auch in: OpenClaw@gateway2:scripts/post-nodes-report.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <chrono>
#include <sstream>
#include <filesystem>
#include <cstdlib>
#include <stdexcept>

namespace fs = std::filesystem;

// Pfade
const std::string DASHBOARD_PATH = "../dashboards/nodes-overview.md";
const std::string REPORT_LOG = "../logs/nodes-report.log";

// Farbcodes
struct Color {
    static const std::string green;
    static const std::string yellow;
    static const std::string red;
    static const std::string reset;
};

const std::string Color::green = "\033[32m";
const std::string Color::yellow = "\033[33m";
const std::string Color::red = "\033[31m";
const std::string Color::reset = "\033[0m";

std::string getCurrentTimestamp() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << "[" << std::put_time(std::gmtime(&time_t), "%Y-%m-%dT%H:%M:%SZ") << "]";
    return ss.str();
}

std::string escapeSingleQuotes(const std::string& str) {
    std::string result;
    for (char c : str) {
        if (c == '\'') {
            result += "'\"'\"'";
        } else {
            result += c;
        }
    }
    return result;
}

std::string readFile(const std::string& filepath) {
    std::ifstream file(filepath);
    if (!file.is_open()) {
        throw std::runtime_error("Cannot open file: " + filepath);
    }
    
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

void appendToLog(const std::string& message) {
    std::ofstream logFile(REPORT_LOG, std::ios_base::app);
    if (logFile.is_open()) {
        logFile << message << std::endl;
    }
}

void executeCommand(const std::string& cmd) {
    int result = std::system(cmd.c_str());
    if (result != 0) {
        throw std::runtime_error("Command failed with exit code " + std::to_string(result));
    }
}

void postReport() {
    std::string content;
    try {
        content = readFile(DASHBOARD_PATH);
    } catch (const std::exception& err) {
        std::cerr << Color::red << "❌ Fehler beim Lesen der Dashboard-Datei:" << Color::reset << " " << err.what() << std::endl;
        return;
    }

    // Nachricht über OpenClaw message senden
    std::string escapedContent = escapeSingleQuotes(content);
    std::string messageCmd = "openclaw message send --target=main --message '" + escapedContent + "'";

    try {
        executeCommand(messageCmd);
        std::cout << Color::green << "✅ Report erfolgreich im 'main'-Channel gepostet." << Color::reset << std::endl;
        appendToLog(getCurrentTimestamp() + " Report posted.");
    } catch (const std::exception& err) {
        std::cerr << Color::red << "❌ Fehler beim Senden der Nachricht:" << Color::reset << " " << err.what() << std::endl;
        appendToLog(getCurrentTimestamp() + " Failed to post: " + err.what());
    }
}

int main() {
    std::cout << Color::yellow << "📤 Sende Nodes-Übersicht in 'main'..." << Color::reset << std::endl;
    postReport();
    return 0;
}
