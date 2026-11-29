// abstraction-provenance: {"artifact_sha256": "6d1ef7f81c9697df7b4698d9ad19d4b2200559e47ec07800ab698b0f6e267a44", "source_sha256": "b0b2d14634c78d492d814989a9bf887ffef50ac058176565e0d55191bb8ac787", "target_language": "cpp"}
// serve_compare_transfer.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway2:scripts/serve_compare_transfer.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <filesystem>
#include <fstream>
#include <cstdlib>
#include <algorithm>
#include <sstream>
#include <thread>
#include <chrono>

namespace fs = std::filesystem;

// Hilfsfunktion zum Ausführen eines Shell-Befehls und Zurückgeben der Ausgabe
std::string exec(const char* cmd) {
    std::array<char, 128> buffer;
    std::string result;
    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(cmd, "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }
    while (fgets(buffer.data(), buffer.size(), pipe.get()) != nullptr) {
        result += buffer.data();
    }
    return result;
}

// Hilfsfunktion zum Entfernen von Leerzeichen am Anfang und Ende
std::string trim(const std::string& str) {
    size_t start = str.find_first_not_of(" \t\n\r");
    if (start == std::string::npos) return "";
    size_t end = str.find_last_not_of(" \t\n\r");
    return str.substr(start, end - start + 1);
}

int main() {
    const std::string COMPARE_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare";
    const std::string TRANSFER_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare/transfer";
    const std::string HOST_IP = "89.58.15.220";
    const std::string PORT = "80";

    // Selbstpfad ermitteln
    std::string SELF_PATH;
    {
        char buf[1024];
        ssize_t len = readlink("/proc/self/exe", buf, sizeof(buf)-1);
        if (len != -1) {
            buf[len] = '\0';
            SELF_PATH = std::string(buf);
        } else {
            std::cerr << "Fehler beim Ermitteln des eigenen Pfads." << std::endl;
            return 1;
        }
    }

    // Alle Dateien im COMPARE_DIR finden (nur Dateien, keine Unterverzeichnisse, maxdepth 1)
    std::vector<std::string> files;
    try {
        for (const auto& entry : fs::directory_iterator(COMPARE_DIR)) {
            if (entry.is_regular_file()) {
                std::string path = entry.path().string();
                if (path != SELF_PATH) {
                    files.push_back(path);
                }
            }
        }
    } catch (const fs::filesystem_error& ex) {
        std::cerr << "Fehler beim Durchsuchen des Verzeichnisses: " << ex.what() << std::endl;
        return 1;
    }

    // Sortieren der Dateien (lexikographisch)
    std::sort(files.begin(), files.end());

    if (files.empty()) {
        std::cout << "Keine Dateien in " << COMPARE_DIR << " gefunden." << std::endl;
        return 1;
    }

    std::cout << std::endl;
    std::cout << "Bereitgestellte Dateien aus " << COMPARE_DIR << ":" << std::endl;
    for (const auto& src : files) {
        std::cout << "- " << fs::path(src).filename().string() << std::endl;
    }

    std::cout << std::endl;
    std::cout << "Copy/Paste auf anderem Gateway (Download nach " << TRANSFER_DIR << "):" << std::endl;
    for (const auto& src : files) {
        std::string file = fs::path(src).filename().string();
        std::cout << "curl -fL --retry 3 --connect-timeout 10 -o " << TRANSFER_DIR << "/" << file
                  << " http://" << HOST_IP << ":" << PORT << "/" << file << std::endl;
    }

    std::cout << std::endl;
    std::cout << "Server auf Port " << PORT << " aktiv. Beenden mit STRG+C." << std::endl;
    std::cout << std::endl;

    // In das COMPARE_DIR wechseln und HTTP-Server starten
    try {
        fs::current_path(COMPARE_DIR);
    } catch (const fs::filesystem_error& ex) {
        std::cerr << "Kann nicht in Verzeichnis wechseln: " << ex.what() << std::endl;
        return 1;
    }

    // Python-HTTP-Server starten
    std::string command = "python3 -m http.server " + PORT + " --bind 0.0.0.0";
    int result = std::system(command.c_str());

    return result;
}
