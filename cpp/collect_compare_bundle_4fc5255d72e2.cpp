// abstraction-provenance: {"artifact_sha256": "cf7c3a3fe1258cef9f8791aca6452dfcae4485c9e340f425fd760cdabcfb8e0c", "source_sha256": "5aa602a80e57cbc63f54485d4cd66e205c54bd9f32bc03434218ff9bd388b3ab", "target_language": "cpp"}
// collect_compare_bundle.sh — portiert nach cpp
// Quelle: shell, OpenClaw@gateway1:scripts/collect_compare_bundle.sh
// auch in: OpenClaw@gateway2:scripts/collect_compare_bundle.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <filesystem>
#include <cstdlib>
#include <ctime>
#include <chrono>
#include <iomanip>
#include <algorithm>
#include <sys/utsname.h>
#include <unistd.h>

namespace fs = std::filesystem;

const std::string ROOT = "/home/openclaw/.openclaw";
const std::string OUT_DIR = ROOT + "/workspace/vscode/compare";
const std::string TRANSFER_DIR = OUT_DIR + "/transfer";
const std::string MD_FILE = OUT_DIR + "/local-gateway-config.md";
const std::string TREE_FILE = OUT_DIR + "/tree.txt";
const std::string BACKUP_FILE = "/home/openclaw/openclaw-backup.tar.gz";

std::string get_current_time_local() {
    auto now = std::time(nullptr);
    char buffer[100];
    std::strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M:%S %Z", std::localtime(&now));
    return std::string(buffer);
}

std::string get_current_time_utc() {
    auto now = std::time(nullptr);
    char buffer[100];
    std::strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%SZ", std::gmtime(&now));
    return std::string(buffer);
}

std::string get_hostname() {
    char hostname[1024];
    if (gethostname(hostname, sizeof(hostname)) == 0) {
        hostname[sizeof(hostname)-1] = '\0';
        return std::string(hostname);
    }
    return "unknown";
}

bool command_exists(const std::string& cmd) {
    return system(("which " + cmd + " > /dev/null 2>&1").c_str()) == 0;
}

void append_file_verbatim(std::ofstream& md_file, const std::string& label, const std::string& path, const std::string& lang = "text") {
    md_file << "\n## " << label << "\n\n";
    md_file << "Pfad: `" << path << "`\n\n";
    md_file << "```" << lang << "\n";
    
    if (fs::exists(path)) {
        std::ifstream file(path);
        if (file.is_open()) {
            std::string line;
            while (std::getline(file, line)) {
                md_file << line << "\n";
            }
        }
    } else {
        md_file << "[FEHLT] " << path << "\n";
    }
    
    md_file << "\n```\n";
}

void append_env_verbatim(std::ofstream& md_file) {
    md_file << "\n## Umgebungsvariablen (env)\n\n";
    md_file << "```text\n";
    
    // Get environment variables
    for (char** env = environ; *env != nullptr; ++env) {
        md_file << *env << "\n";
    }
    
    md_file << "```\n";
}

void append_dir_files_verbatim(std::ofstream& md_file, const std::string& section, const std::string& dir) {
    md_file << "\n## " << section << "\n\n";
    
    if (!fs::exists(dir)) {
        md_file << "[FEHLT] " << dir << "\n";
        return;
    }
    
    md_file << "Basisverzeichnis: `" << dir << "`\n";
    
    std::vector<fs::path> files;
    try {
        for (const auto& entry : fs::recursive_directory_iterator(dir)) {
            if (entry.is_regular_file()) {
                files.push_back(entry.path());
            }
        }
        std::sort(files.begin(), files.end());
        
        for (const auto& file_path : files) {
            md_file << "\n### Datei: `" << file_path.string() << "`\n\n";
            md_file << "```text\n";
            
            std::ifstream file(file_path);
            if (file.is_open()) {
                std::string line;
                while (std::getline(file, line)) {
                    md_file << line << "\n";
                }
            }
            
            md_file << "\n```\n";
        }
    } catch (...) {
        md_file << "[FEHLER BEIM LESEN] " << dir << "\n";
    }
}

int main() {
    try {
        // Create directories
        fs::create_directories(OUT_DIR);
        fs::create_directories(TRANSFER_DIR);
        
        // Check if 'tree' command exists
        if (!command_exists("tree")) {
            std::cerr << "Fehler: 'tree' ist nicht installiert.\n";
            return 1;
        }
        
        // Open markdown file for writing
        std::ofstream md_file(MD_FILE);
        if (!md_file.is_open()) {
            std::cerr << "Fehler beim Öffnen der Datei: " << MD_FILE << "\n";
            return 1;
        }
        
        // Write header to markdown file
        md_file << "# Lokaler Gateway-Konfigurationsstand\n\n";
        md_file << "Generiert: " << get_current_time_local() << "\n";
        md_file << "UTC: " << get_current_time_utc() << "\n";
        md_file << "Host: " << get_hostname() << "\n\n";
        md_file << "Diese Datei enthaelt den lokalen Stand mit unveraenderten Inhalten.\n";
        
        // Append various configuration files
        append_file_verbatim(md_file, "openclaw.json", ROOT + "/openclaw.json", "json");
        append_file_verbatim(md_file, "exec-approvals.json", ROOT + "/exec-approvals.json", "json");
        append_file_verbatim(md_file, "gateway.systemd.env", ROOT + "/gateway.systemd.env", "dotenv");
        append_file_verbatim(md_file, ".env", ROOT + "/.env", "dotenv");
        append_env_verbatim(md_file);
        append_dir_files_verbatim(md_file, ".config (alle Dateien rekursiv)", ROOT + "/.config");
        append_dir_files_verbatim(md_file, "agents (alle Dateien rekursiv)", ROOT + "/agents");
        
        md_file.close();
        
        // Generate tree output
        std::string tree_cmd = "tree -a -L 6 \"" + ROOT + "\" > \"" + TREE_FILE + "\"";
        int tree_result = system(tree_cmd.c_str());
        if (tree_result != 0) {
            std::cerr << "Warnung: Fehler beim Ausführen von 'tree'\n";
        }
        
        // Create backup
        std::string backup_cmd = "openclaw backup create --output \"" + BACKUP_FILE + "\" --verify";
        int backup_result = system(backup_cmd.c_str());
        if (backup_result != 0) {
            std::cerr << "Fehler beim Erstellen des Backups\n";
            return 1;
        }
        
        // Copy backup file
        fs::copy(BACKUP_FILE, OUT_DIR + "/", fs::copy_options::overwrite_existing);
        
        // Print success message
        std::cout << "OK\n";
        std::cout << "Erzeugt:\n";
        std::cout << "- " << MD_FILE << "\n";
        std::cout << "- " << TREE_FILE << "\n";
        std::cout << "- " << BACKUP_FILE << "\n";
        std::cout << "- " << TRANSFER_DIR << " (leer)\n";
        
    } catch (const std::exception& e) {
        std::cerr << "Fehler: " << e.what() << "\n";
        return 1;
    }
    
    return 0;
}
