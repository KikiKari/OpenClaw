// abstraction-provenance: {"artifact_sha256": "d8afe4ccd582445d17ffb202086cd292a5ef9b64d2e6ba84c9c62c35bfd51875", "source_sha256": "d5eb18db536b690023fd61c3dfa4d99f899ec602247f48fb044c53baebb78556", "target_language": "cpp"}
// serve_compare_transfer.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/serve_compare_transfer.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <vector>
#include <string>
#include <filesystem>
#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <sstream>
#include <fstream>
#include <sys/stat.h>
#include <unistd.h>

namespace fs = std::filesystem;

// Hilfsfunktion: Ausführen eines Shell-Befehls und Rückgabe der Ausgabe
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

// Hilfsfunktion: Überprüfen, ob Datei existiert
bool file_exists(const std::string& name) {
    struct stat buffer;
    return (stat(name.c_str(), &buffer) == 0);
}

// Hilfsfunktion: realpath analog
std::string get_realpath(const std::string& path) {
    char* real_path = realpath(path.c_str(), nullptr);
    if (real_path == nullptr) {
        return path;
    }
    std::string result(real_path);
    free(real_path);
    return result;
}

int main() {
    const std::string COMPARE_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare";
    const std::string TRANSFER_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare/transfer";
    const std::string HOST_IP = "152.53.145.65";
    const std::string PORT = "80";

    // Selbst-Pfad ermitteln
    std::string SELF_PATH;
    {
        char buf[1024];
        ssize_t len = readlink("/proc/self/exe", buf, sizeof(buf)-1);
        if (len != -1) {
            buf[len] = '\0';
            SELF_PATH = get_realpath(std::string(buf));
        } else {
            std::cerr << "Warnung: Konnte eigenen Pfad nicht ermitteln." << std::endl;
            SELF_PATH = "";
        }
    }

    // Alle Dateien im COMPARE_DIR finden (maxdepth 1, nur Dateien), sortiert
    std::vector<std::string> files;
    try {
        for (const auto& entry : fs::directory_iterator(COMPARE_DIR)) {
            if (!entry.is_regular_file()) continue;
            std::string path = entry.path().string();
            if (get_realpath(path) == SELF_PATH) continue;
            files.push_back(path);
        }
    } catch (const fs::filesystem_error& ex) {
        std::cerr << "Fehler beim Lesen des Verzeichnisses: " << ex.what() << std::endl;
        return 1;
    }

    // Sortieren nach Namen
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
    std::string cmd = "python3 -m http.server " + PORT + " --bind 0.0.0.0";
    std::system(cmd.c_str());

    return 0;
}
