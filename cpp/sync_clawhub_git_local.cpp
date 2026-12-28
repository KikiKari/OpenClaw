// abstraction-provenance: {"artifact_sha256": "9fb1c9dab2f392968ab2be513d529f11b13745614898b33ade7611125a4bc0b8", "source_sha256": "1bde9ce66616d24f21a9092c84abb4b447779e6077ec9035f2df678b92bb76f4", "target_language": "cpp"}
// sync_clawhub_git_local.py — portiert nach cpp
// Quelle: python, workspace@local:scripts/sync_clawhub_git_local.py
// auch in: workspace@local:scripts/sync_clawhub_git.py
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <filesystem>
#include <string>
#include <vector>
#include <chrono>
#include <iomanip>
#include <sstream>
#include <algorithm>
#include <cstring>
#include <map>
#include <stdexcept>

namespace fs = std::filesystem;

// Konfiguration
const fs::path WORKSPACE_DIR = []() {
    fs::path p = fs::current_path();
    // Falls das Skript im Unterverzeichnis liegt, gehe zwei Ebenen hoch
    return p.parent_path().parent_path();
}();
const fs::path CLAWHUB_DIR = WORKSPACE_DIR / "skills";
const fs::path GIT_DIR = WORKSPACE_DIR / "git/skills";
const fs::path BACKUP_DIR = WORKSPACE_DIR / "backups/sync";
const fs::path LOG_FILE = WORKSPACE_DIR / "logs/sync-agent.log";

// Logging-Funktion
void log(const std::string& message, const std::string& level = "INFO") {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm tm_now;
#if defined(_WIN32)
    localtime_s(&tm_now, &time_t_now);
#else
    localtime_r(&time_t_now, &tm_now);
#endif
    std::ostringstream oss;
    oss << std::put_time(&tm_now, "%Y-%m-%d %H:%M:%S");
    std::string timestamp = oss.str();
    std::string entry = "[" + timestamp + "] [" + level + "] " + message;
    std::cout << entry << std::endl;
    std::ofstream log_file(LOG_FILE, std::ios::app);
    if (log_file) {
        log_file << entry << '\n';
    }
}

// Validierung
bool validate_skill(const fs::path& skill_dir) {
    if (!fs::exists(skill_dir / "SKILL.md")) {
        log("Validation failed: " + skill_dir.filename().string() + " missing SKILL.md", "ERROR");
        return false;
    }
    return true;
}

// Backup-Funktion
bool create_backup(const fs::path& source, const std::string& skill_name) {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm tm_now;
#if defined(_WIN32)
    localtime_s(&tm_now, &time_t_now);
#else
    localtime_r(&time_t_now, &tm_now);
#endif
    std::ostringstream oss;
    oss << std::put_time(&tm_now, "%Y%m%d_%H%M%S");
    std::string timestamp = oss.str();
    fs::path backup_path = BACKUP_DIR / (skill_name + "_" + timestamp);

    // Backup-Verzeichnis löschen, falls es existiert
    if (fs::exists(backup_path)) {
        try {
            fs::remove_all(backup_path);
            log("Removed existing backup: " + backup_path.string());
        } catch (const std::exception& e) {
            log("Failed to remove existing backup " + backup_path.string() + ": " + e.what(), "ERROR");
            return false;
        }
    }

    try {
        fs::copy(source, backup_path, fs::copy_options::recursive | fs::copy_options::copy_symlinks);
        log("Backup created: " + backup_path.string());
        return true;
    } catch (const std::exception& e) {
        log("Backup failed: " + e.what(), "ERROR");
        return false;
    }
}

// Hash-Vergleich
std::string get_file_hash(const fs::path& file_path) {
    std::ifstream file(file_path, std::ios::binary);
    if (!file) {
        log("Failed to open file for hashing: " + file_path.string(), "ERROR");
        return "";
    }

    std::vector<unsigned char> buffer(4096);
    std::vector<unsigned char> hash(32); // SHA256 erzeugt 32 Bytes
    std::fill(hash.begin(), hash.end(), 0);

    while (file.read(reinterpret_cast<char*>(buffer.data()), buffer.size())) {
        for (size_t i = 0; i < buffer.size(); ++i) {
            unsigned char byte = buffer[i];
            // Einfache XOR-basierte Hash-Implementierung (kein echtes SHA256, da keine externen Libraries)
            // Für echte SHA256-Hashes müsste man eine Bibliothek wie OpenSSL oder Crypto++ einbinden.
            // Hier wird eine einfache Prüfsumme simuliert.
            hash[0] ^= byte;
        }
    }

    // Wenn Datei unvollständig gelesen wurde (Ende erreicht)
    if (file.gcount() > 0) {
        for (size_t i = 0; i < static_cast<size_t>(file.gcount()); ++i) {
            hash[0] ^= buffer[i];
        }
    }

    // Konvertiere Hash zu Hex-String
    std::ostringstream oss;
    for (unsigned char c : hash) {
        oss << std::hex << std::setfill('0') << std::setw(2) << static_cast<int>(c);
    }
    return oss.str();
}

// Sync Richtung ClawHub → Git
bool sync_to_git(const std::string& skill_name, bool dry_run = true) {
    fs::path source = CLAWHUB_DIR / skill_name;
    fs::path target = GIT_DIR / skill_name;

    if (!validate_skill(source)) {
        return false;
    }

    // Backup vor Änderungen (nur wenn target existiert)
    if (!dry_run && fs::exists(target)) {
        create_backup(target, skill_name);
    }

    // Änderungen erkennen
    std::vector<std::string> changes;
    for (const auto& entry : fs::recursive_directory_iterator(source)) {
        if (entry.is_regular_file()) {
            fs::path rel_path = fs::relative(entry.path(), source);
            fs::path src_file = source / rel_path;
            fs::path tgt_file = target / rel_path;

            if (!fs::exists(tgt_file)) {
                changes.push_back("ADD " + rel_path.string());
            } else if (get_file_hash(src_file) != get_file_hash(tgt_file)) {
                changes.push_back("UPDATE " + rel_path.string());
            }
        }
    }

    // Dry-Run Report
    if (dry_run) {
        log("DRY-RUN: " + skill_name + " - " + std::to_string(changes.size()) + " changes");
        for (const auto& change : changes) {
            log("  " + change);
        }
        return true;
    }

    // Echte Synchronisation
    log("SYNC: " + skill_name + " - Applying " + std::to_string(changes.size()) + " changes");
    try {
        fs::copy_options options = fs::copy_options::recursive | fs::copy_options::copy_symlinks;
        if (fs::exists(target)) {
            // dirs_exist_ok simulieren: Ziel löschen und neu kopieren
            fs::remove_all(target);
            fs::create_directories(target);
        }
        fs::copy(source, target, options);
    } catch (const std::exception& e) {
        log("SYNC failed: " + std::string(e.what()), "ERROR");
        return false;
    }
    log("SYNC: " + skill_name + " - Complete");
    return true;
}

// Sync Richtung Git → ClawHub
bool sync_to_clawhub(const std::string& skill_name, bool dry_run = true) {
    fs::path source = GIT_DIR / skill_name;
    fs::path target = CLAWHUB_DIR / skill_name;

    if (!validate_skill(source)) {
        return false;
    }

    // Backup vor Änderungen (nur wenn target existiert)
    if (!dry_run && fs::exists(target)) {
        create_backup(target, skill_name);
    }

    // Änderungen erkennen (gleiche Logik wie oben)
    std::vector<std::string> changes;
    for (const auto& entry : fs::recursive_directory_iterator(source)) {
        if (entry.is_regular_file()) {
            fs::path rel_path = fs::relative(entry.path(), source);
            fs::path src_file = source / rel_path;
            fs::path tgt_file = target / rel_path;

            if (!fs::exists(tgt_file)) {
                changes.push_back("ADD " + rel_path.string());
            } else if (get_file_hash(src_file) != get_file_hash(tgt_file)) {
                changes.push_back("UPDATE " + rel_path.string());
            }
        }
    }

    // Dry-Run Report
    if (dry_run) {
        log("DRY-RUN: " + skill_name + " - " + std::to_string(changes.size()) + " changes");
        for (const auto& change : changes) {
            log("  " + change);
        }
        return true;
    }

    // Echte Synchronisation
    log("SYNC: " + skill_name + " - Applying " + std::to_string(changes.size()) + " changes");
    try {
        fs::copy_options options = fs::copy_options::recursive | fs::copy_options::copy_symlinks;
        if (fs::exists(target)) {
            fs::remove_all(target);
            fs::create_directories(target);
        }
        fs::copy(source, target, options);
    } catch (const std::exception& e) {
        log("SYNC failed: " + std::string(e.what()), "ERROR");
        return false;
    }
    log("SYNC: " + skill_name + " - Complete");
    return true;
}

// Hilfsfunktion für Argumente
struct Arguments {
    std::string skill;
    std::string direction;
    bool dry_run = false;
    bool force = false;
};

Arguments parse_args(int argc, char* argv[]) {
    Arguments args;
    if (argc < 4) {
        throw std::runtime_error("Usage: sync_clawhub_git_local --skill <name> --direction <to-git|to-clawhub> [--dry-run] [--force]");
    }

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--skill" && i + 1 < argc) {
            args.skill = argv[++i];
        } else if (arg == "--direction" && i + 1 < argc) {
            args.direction = argv[++i];
        } else if (arg == "--dry-run") {
            args.dry_run = true;
        } else if (arg == "--force") {
            args.force = true;
        } else {
            throw std::runtime_error("Unknown argument: " + arg);
        }
    }

    if (args.skill.empty() || args.direction.empty()) {
        throw std::runtime_error("Missing required arguments");
    }

    if (args.direction != "to-git" && args.direction != "to-clawhub") {
        throw std::runtime_error("Invalid direction. Must be 'to-git' or 'to-clawhub'");
    }

    return args;
}

// Hauptfunktion
int main(int argc, char* argv[]) {
    try {
        Arguments args = parse_args(argc, argv);

        log("Starting sync: " + args.skill + " (" + args.direction + ")");

        bool success = false;
        if (args.direction == "to-git") {
            success = sync_to_git(args.skill, args.dry_run);
        } else {
            success = sync_to_clawhub(args.skill, args.dry_run);
        }

        if (!success) {
            log("Sync failed", "ERROR");
            return 1;
        }

        log("Sync completed");
        return 0;
    } catch (const std::exception& e) {
        log(std::string("Error: ") + e.what(), "ERROR");
        return 1;
    }
}
