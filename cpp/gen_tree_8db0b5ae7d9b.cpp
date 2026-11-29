// abstraction-provenance: {"artifact_sha256": "df00aecdcebbfb09ce1fe61ef058859c2fa9f1d52a1c9f105722cdc92c8c88cb", "source_sha256": "0a55a33f11db266892b50c887fd8d01783f387e3072c8c5b9ed86ca6788a8c52", "target_language": "cpp"}
// gen_tree.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:scripts/gen_tree.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <vector>
#include <string>
#include <filesystem>
#include <algorithm>
#include <chrono>
#include <iomanip>
#include <sstream>

namespace fs = std::filesystem;

const std::string ROOT = "/workspace";
const std::string OUT = "/workspace/important/openclaw-tree.txt";
const int MAX_DEPTH = 6;

std::vector<std::string> collect(const std::string& path, const std::string& prefix = "", int depth = 1) {
    std::vector<std::string> lines;
    
    try {
        std::vector<fs::path> entries;
        for (const auto& entry : fs::directory_iterator(path)) {
            entries.push_back(entry.path());
        }
        
        // Sort entries by filename
        std::sort(entries.begin(), entries.end(), [](const fs::path& a, const fs::path& b) {
            return a.filename().string() < b.filename().string();
        });
        
        size_t total = entries.size();
        for (size_t i = 0; i < total; ++i) {
            bool is_last = (i == total - 1);
            std::string connector = is_last ? "\u2514\u2500\u2500 " : "\u251c\u2500\u2500 ";
            
            std::string name = entries[i].filename().string();
            lines.push_back(prefix + connector + name);
            
            // Check if it's a directory and we haven't reached max depth
            if (depth < MAX_DEPTH && fs::is_directory(entries[i]) && !fs::is_symlink(entries[i])) {
                std::string next_prefix = prefix + (is_last ? "    " : "\u2502   ");
                auto sub_lines = collect(entries[i].string(), next_prefix, depth + 1);
                lines.insert(lines.end(), sub_lines.begin(), sub_lines.end());
            }
        }
    } catch (const fs::filesystem_error&) {
        // Ignore directories we can't read
    }
    
    return lines;
}

std::string getCurrentTimeISO() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    
    std::stringstream ss;
    ss << std::put_time(std::gmtime(&time_t), "%Y-%m-%dT%H:%M:%SZ");
    return ss.str();
}

int main() {
    auto body = collect(ROOT);
    
    std::string header = 
        "# OpenClaw Workspace Tree\n"
        "# Generiert: " + getCurrentTimeISO() + "\n"
        "# Befehl: tree -a -L 6 " + ROOT + " (emuliert via gen_tree.cpp)\n"
        "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
    
    std::string content = header + ".\n";
    for (const auto& line : body) {
        content += line + "\n";
    }
    
    std::ofstream file(OUT);
    if (file.is_open()) {
        file << content;
        file.close();
        
        std::cout << "written " << OUT << ": " << (body.size() + 1) << " lines, " << content.length() << " bytes" << std::endl;
    } else {
        std::cerr << "Error opening file for writing: " << OUT << std::endl;
        return 1;
    }
    
    return 0;
}
