// abstraction-provenance: {"artifact_sha256": "8e220ee479f607aef4584ea63d3d963e6482d393f2c2952a2ffe85b00f6c117e", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "cpp"}
// LogAnalyzer.fs — portiert nach cpp
// Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <map>
#include <string>
#include <regex>

// OpenClaw log analyzer (C++) — parses gateway access logs from stdin

int main() {
    std::regex pattern(R"(^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$)");
    
    std::map<std::string, int> counts;
    counts["INFO"] = 0;
    counts["WARN"] = 0;
    counts["ERROR"] = 0;
    
    std::string line;
    while (std::getline(std::cin, line)) {
        std::smatch m;
        if (std::regex_match(line, m, pattern)) {
            std::string level = m[2].str();
            counts[level]++;
            if (level == "ERROR") {
                std::cout << "⚠ " << m[1].str() << " [" << m[3].str() << "] " << m[4].str() << std::endl;
            }
        }
    }
    
    std::cout << "\n--- Summary ---" << std::endl;
    for (const auto& level : { "ERROR", "INFO", "WARN" }) {
        std::cout << level << ": " << counts[level] << std::endl;
    }
    
    return 0;
}
