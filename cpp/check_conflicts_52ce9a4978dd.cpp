// abstraction-provenance: {"artifact_sha256": "9d096e104a9522ccd9528b51bf2409d23c1744a5a35dabc3324a4bad4bda1d37", "source_sha256": "5d90ebcd250a3cb80a0de664d94397af7ec03343d9d9fa64a28a9a11ad880754", "target_language": "cpp"}
// check_conflicts.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/sync-utils/scripts/check_conflicts.py
// auch in: OpenClaw@gateway2:skills/sync-utils/scripts/check_conflicts.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <filesystem>
#include <string>
#include <vector>
#include <set>
#include <map>
#include <algorithm>
#include <iomanip>
#include <sstream>
#include <fstream>
#include <openssl/sha.h>
#include <ctime>

// Pfade definieren
const std::filesystem::path CLAWHUB_DIR = "/home/openclaw/.openclaw/workspace/skills";
const std::filesystem::path GIT_DIR = "/home/openclaw/.openclaw/workspace/git/skills";

/**
 * Berechnet den SHA256 Hash einer Datei
 */
std::string get_file_hash(const std::filesystem::path& file_path) {
    std::ifstream file(file_path, std::ios::binary);
    if (!file) {
        return "";
    }

    SHA256_CTX sha256;
    SHA256_Init(&sha256);
    char buffer[8192];
    while (file.read(buffer, sizeof(buffer)) || file.gcount() > 0) {
        SHA256_Update(&sha256, buffer, file.gcount());
    }

    unsigned char hash[SHA256_DIGEST_LENGTH];
    SHA256_Final(hash, &sha256);

    std::stringstream ss;
    for (int i = 0; i < SHA256_DIGEST_LENGTH; ++i) {
        ss << std::hex << std::setw(2) << std::setfill('0') << static_cast<int>(hash[i]);
    }
    return ss.str();
}

/**
 * Konvertiert einen Zeitstempel in einen lesbares Format
 */
std::string format_time_t(std::time_t time) {
    std::tm* tm_ptr = std::localtime(&time);
    std::ostringstream oss;
    oss << std::put_time(tm_ptr, "%Y-%m-%d %H:%M:%S");
    return oss.str();
}

/**
 * Prüft auf Konflikte zwischen ClawHub und Git
 */
void check_conflicts() {
    std::vector<std::map<std::string, std::vector<std::map<std::string, std::string>>>> conflicts;

    // Gemeinsame Skills finden
    std::set<std::string> clawhub_skills;
    std::set<std::string> git_skills;
    std::set<std::string> common_skills;

    if (std::filesystem::exists(CLAWHUB_DIR) && std::filesystem::exists(GIT_DIR)) {
        for (const auto& entry : std::filesystem::directory_iterator(CLAWHUB_DIR)) {
            if (entry.is_directory()) {
                clawhub_skills.insert(entry.path().filename().string());
            }
        }
        for (const auto& entry : std::filesystem::directory_iterator(GIT_DIR)) {
            if (entry.is_directory()) {
                git_skills.insert(entry.path().filename().string());
            }
        }

        std::set_intersection(clawhub_skills.begin(), clawhub_skills.end(),
                              git_skills.begin(), git_skills.end(),
                              std::inserter(common_skills, common_skills.begin()));
    }

    std::cout << "Prüfe " << common_skills.size() << " Skills auf Konflikte...\n\n";

    for (const auto& skill : common_skills) {
        std::filesystem::path clawhub_path = CLAWHUB_DIR / skill;
        std::filesystem::path git_path = GIT_DIR / skill;

        // ClawHub Dateien sammeln
        std::map<std::string, std::filesystem::path> clawhub_files;
        for (const auto& entry : std::filesystem::recursive_directory_iterator(clawhub_path)) {
            if (entry.is_regular_file() && entry.path().string().find(".git") == std::string::npos) {
                std::string rel_path = std::filesystem::relative(entry.path(), clawhub_path).string();
                clawhub_files[rel_path] = entry.path();
            }
        }

        // Git Dateien sammeln
        std::map<std::string, std::filesystem::path> git_files;
        for (const auto& entry : std::filesystem::recursive_directory_iterator(git_path)) {
            if (entry.is_regular_file() && entry.path().string().find(".git") == std::string::npos) {
                std::string rel_path = std::filesystem::relative(entry.path(), git_path).string();
                git_files[rel_path] = entry.path();
            }
        }

        // Gemeinsame Dateien vergleichen
        std::vector<std::map<std::string, std::string>> skill_conflicts;
        for (const auto& [rel_path, clawhub_file] : clawhub_files) {
            auto it = git_files.find(rel_path);
            if (it != git_files.end()) {
                std::filesystem::path git_file = it->second;
                std::string clawhub_hash = get_file_hash(clawhub_file);
                std::string git_hash = get_file_hash(git_file);

                if (clawhub_hash != git_hash) {
                    std::time_t clawhub_mtime = std::filesystem::last_write_time(clawhub_file).time_since_epoch().count() / 1000000000;
                    std::time_t git_mtime = std::filesystem::last_write_time(git_file).time_since_epoch().count() / 1000000000;

                    std::string newer = (clawhub_mtime > git_mtime) ? "clawhub" : "git";

                    skill_conflicts.push_back({
                        {"file", rel_path},
                        {"clawhub_modified", format_time_t(clawhub_mtime)},
                        {"git_modified", format_time_t(git_mtime)},
                        {"newer", newer}
                    });
                }
            }
        }

        if (!skill_conflicts.empty()) {
            conflicts.push_back({{"skill", {{skill}}}, {"conflicts", skill_conflicts}});
        }
    }

    // Ausgabe
    if (!conflicts.empty()) {
        std::cout << "⚠️  KONFLIKTE GEFUNDEN:\n";
        std::cout << std::string(80, '=') << "\n";

        for (const auto& conflict : conflicts) {
            std::cout << "\n📦 Skill: " << conflict.at("skill").at(0) << "\n";
            std::cout << std::string(40, '-') << "\n";

            for (const auto& file_conflict : conflict.at("conflicts")) {
                std::cout << "  📄 " << file_conflict.at("file") << "\n";
                std::cout << "     ClawHub: " << file_conflict.at("clawhub_modified") << "\n";
                std::cout << "     Git:     " << file_conflict.at("git_modified") << "\n";
                std::cout << "     Neuer:   " << file_conflict.at("newer") << "\n\n";
            }
        }

        std::cout << std::string(80, '=') << "\n";
        std::cout << "Gesamt: " << conflicts.size() << " Skills mit Konflikten\n";
        std::cout << "\nNutze 'sync_utils/scripts/resolve_conflict.py' zum Auflösen.\n";
    } else {
        std::cout << "✅ Keine Konflikte gefunden!\n";
        std::cout << "Alle gemeinsamen Skills sind synchron.\n";
    }
}

/**
 * Hauptfunktion
 */
int main() {
    check_conflicts();
    return 0;
}
