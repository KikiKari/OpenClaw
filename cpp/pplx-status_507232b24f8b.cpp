// abstraction-provenance: {"artifact_sha256": "4b9226c91413e1601105f92be1f5d2628344caf4e65236b1cfdfc81d4b2f3087", "source_sha256": "0d861748edb257fc44db6425a576fa977cd0d18c0ffb8eefa390f0b87a3116c8", "target_language": "cpp"}
// pplx-status.sh — portiert nach cpp
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-status.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <cstdlib>
#include <filesystem>
#include <regex>

namespace fs = std::filesystem;

std::string getEnvOrDefault(const char* envVar, const std::string& defaultVal) {
    const char* val = std::getenv(envVar);
    return val ? std::string(val) : defaultVal;
}

std::string readFile(const std::string& path) {
    std::ifstream file(path);
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

void prettyPrintJson(const std::string& content) {
    // Simple JSON formatting - in a real implementation, you might want to use a JSON library
    std::cout << content << std::endl;
}

std::vector<std::string> readLinesFromFile(const std::string& path) {
    std::vector<std::string> lines;
    std::ifstream file(path);
    std::string line;
    while (std::getline(file, line)) {
        lines.push_back(line);
    }
    return lines;
}

int main() {
    // Quick status of the codespace Perplexity daemon session.
    
    std::string cfg = getEnvOrDefault("PERPLEXITY_CONFIG_DIR", 
                                       getEnvOrDefault("HOME", "") + "/.perplexity-mcp");
    std::string profile = getEnvOrDefault("PERPLEXITY_PROFILE", "codespace");
    std::string stat = cfg + "/profiles/" + profile + "/daemon-status.json";
    
    if (fs::exists(stat)) {
        try {
            std::string content = readFile(stat);
            prettyPrintJson(content);
        } catch (const std::exception& e) {
            std::cerr << "Error reading " << stat << ": " << e.what() << std::endl;
        }
    } else {
        std::cout << "no daemon-status.json at " << stat << std::endl;
    }
    
    std::cout << "--- recent auth lines ---" << std::endl;
    
    std::string logPath = cfg + "/daemon.log";
    try {
        if (fs::exists(logPath)) {
            auto lines = readLinesFromFile(logPath);
            
            // Filter lines matching the pattern
            std::vector<std::string> matchedLines;
            std::regex pattern(R"((.*authenticated as user.*)|(.*account tier.*)|(.*injected .* cookies.*)|(.*reinit requested.*)|(.*not-logged-in.*))", 
                              std::regex_constants::icase);
            
            for (const auto& line : lines) {
                if (std::regex_search(line, pattern)) {
                    matchedLines.push_back(line);
                }
            }
            
            // Output last 6 matching lines
            int start = std::max(0, static_cast<int>(matchedLines.size()) - 6);
            for (size_t i = start; i < matchedLines.size(); ++i) {
                std::cout << matchedLines[i] << std::endl;
            }
        }
    } catch (...) {
        // Ignore errors like the original script
    }
    
    return 0;
}
