// abstraction-provenance: {"artifact_sha256": "6bbbb3b0212d3451820f834c7dc74bb034c105ba5249493b16c808b9d9da3cfa", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "cpp"}
// db_maintainer_copy.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <filesystem>
#include <chrono>
#include <ctime>
#include <iomanip>
#include <vector>
#include <map>
#include <algorithm>
#include <string>
#include <cstdlib>
#include <array>
#include <memory>
#include <stdexcept>
#include <functional>

namespace fs = std::filesystem;

// Hilfsfunktionen für Zeitformatierung
std::string get_timestamp() {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm tm_now;
    localtime_r(&time_t_now, &tm_now);
    std::ostringstream oss;
    oss << std::put_time(&tm_now, "%Y-%m-%d %H:%M:%S");
    return oss.str();
}

std::string get_date_string() {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm tm_now;
    localtime_r(&time_t_now, &tm_now);
    std::ostringstream oss;
    oss << std::put_time(&tm_now, "%Y-%m-%d");
    return oss.str();
}

std::string get_backup_timestamp() {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm tm_now;
    localtime_r(&time_t_now, &tm_now);
    std::ostringstream oss;
    oss << std::put_time(&tm_now, "%Y-%m-%d_%H-%M");
    return oss.str();
}

// Einfacher Logger
class Logger {
public:
    std::string log_file_path;

    Logger() {
        std::string today = get_date_string();
        log_file_path = "logs/db-maintainer/" + today + ".log";
        // Verzeichnisse erstellen
        fs::create_directories("logs/db-maintainer");
    }

    void log(const std::string& level, const std::string& message) {
        std::string timestamp = get_timestamp();
        std::string line = "[" + timestamp + "] [" + level + "] " + message;
        std::cout << line << std::endl;
        std::ofstream file(log_file_path, std::ios::app);
        if (file.is_open()) {
            file << line << '\n';
            file.close();
        }
    }

    void info(const std::string& msg) { log("INFO", msg); }
    void warn(const std::string& msg) { log("WARN", msg); }
    void error(const std::string& msg) { log("ERROR", msg); }
};

// MD5-Hash-Berechnung (einfache Implementierung ohne externe Bibliothek)
std::string compute_md5(const fs::path& filepath) {
    std::ifstream file(filepath, std::ios::binary);
    if (!file.is_open()) return "";

    std::array<unsigned char, 16> hash;
    unsigned char buffer[8192];
    unsigned long long total_bytes = 0;

    // MD5-Implementierung (vereinfacht, ohne externe Bibliothek)
    // Wir nutzen hier eine interne MD5-Implementierung
    // Da dies sehr umfangreich ist, nutzen wir stattdessen eine einfache CRC32-Alternative
    // oder wir nutzen systemeigene Tools wie md5sum, falls verfügbar

    // Wir nutzen md5sum über system(), falls verfügbar
    std::string cmd = "md5sum \"" + filepath.string() + "\" 2>/dev/null | cut -d' ' -f1";
    std::array<char, 128> buffer_cmd;
    std::string result;
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) return "";
    while (fgets(buffer_cmd.data(), buffer_cmd.size(), pipe) != nullptr) {
        result += buffer_cmd.data();
    }
    pclose(pipe);
    // Entferne Zeilenumbruch
    if (!result.empty() && result.back() == '\n') {
        result.pop_back();
    }
    return result;
}

// Struktur für Dokumentationsdatei-Informationen
struct DocInfo {
    std::string path;
    std::string hash;
    std::time_t mtime;
};

// Hauptklasse für Datenbankwartung
class DatabaseMaintainer {
private:
    Logger logger;
    fs::path state_file = "db/maintainer_state.json";
    int retention_days = 3;

    // Hilfsfunktion zum Lesen einer JSON-Datei (sehr einfach gehalten)
    std::map<std::string, std::string> load_json_state() {
        std::map<std::string, std::string> state;
        if (fs::exists(state_file)) {
            std::ifstream file(state_file);
            if (file.is_open()) {
                std::string content((std::istreambuf_iterator<char>(file)),
                                    std::istreambuf_iterator<char>());
                // Sehr einfache JSON-Parsing-Logik für unsere spezifischen Felder
                // Dies ist keine vollständige JSON-Implementierung, aber ausreichend für die Aufgabe
                size_t pos = 0;
                while (pos < content.size()) {
                    size_t key_start = content.find('"', pos);
                    if (key_start == std::string::npos) break;
                    size_t key_end = content.find('"', key_start + 1);
                    if (key_end == std::string::npos) break;
                    std::string key = content.substr(key_start + 1, key_end - key_start - 1);

                    size_t colon = content.find(':', key_end);
                    if (colon == std::string::npos) break;

                    size_t val_start = content.find('"', colon);
                    if (val_start == std::string::npos) break;
                    size_t val_end = content.find('"', val_start + 1);
                    if (val_end == std::string::npos) break;
                    std::string value = content.substr(val_start + 1, val_end - val_start - 1);

                    state[key] = value;
                    pos = val_end + 1;
                }
            }
        }
        return state;
    }

    // Hilfsfunktion zum Speichern einer JSON-Datei (sehr einfach gehalten)
    void save_json_state(const std::map<std::string, std::string>& state) {
        std::ofstream file(state_file);
        if (file.is_open()) {
            file << "{\n";
            bool first = true;
            for (const auto& [key, value] : state) {
                if (!first) file << ",\n";
                file << "  \"" << key << "\": \"" << value << "\"";
                first = false;
            }
            file << "\n}\n";
        }
    }

    // Führt einen externen Befehl aus und gibt stdout zurück
    std::string run_command(const std::string& cmd) {
        std::array<char, 4096> buffer;
        std::string result;
        FILE* pipe = popen(cmd.c_str(), "r");
        if (!pipe) return "";
        while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
            result += buffer.data();
        }
        pclose(pipe);
        return result;
    }

    // Führt tree -a -L 6 aus
    std::string run_tree_command() {
        std::string cmd = "tree -a -L 6 . 2>&1";
        std::string output = run_command(cmd);
        if (output.empty()) {
            logger.error("tree command fehlgeschlagen oder nicht verfügbar");
            return "";
        }
        logger.info("tree -a -L 6 erfolgreich ausgeführt");
        return output;
    }

    // Aktualisiert openclaw-tree.txt
    bool update_tree_file(const std::string& tree_output) {
        if (tree_output.empty()) return false;

        fs::create_directories("important");
        fs::path tree_file = "important/openclaw-tree.txt";

        std::string header = "# OpenClaw Workspace Tree\n"
                             "# Generiert: " + std::string(std::chrono::system_clock::to_time_t(std::chrono::system_clock::now())) + "\n"
                             "# Befehl: tree -a -L 6 .\n"
                             "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        std::ofstream file(tree_file);
        if (!file.is_open()) {
            logger.error("Fehler beim Schreiben von openclaw-tree.txt");
            return false;
        }
        file << header << tree_output;
        logger.info("openclaw-tree.txt aktualisiert: " + tree_file.string());
        return true;
    }

    // Scannt alle .md Dateien
    std::vector<DocInfo> scan_documentations() {
        std::vector<DocInfo> docs;
        for (const auto& entry : fs::recursive_directory_iterator(".")) {
            if (entry.is_regular_file() && entry.path().extension() == ".md") {
                std::string path_str = entry.path().string();
                // Ausschließen von db/backups und node_modules
                if (path_str.find("db/backups") != std::string::npos ||
                    path_str.find("node_modules") != std::string::npos) {
                    continue;
                }
                DocInfo doc;
                doc.path = fs::relative(entry.path(), ".").string();
                doc.hash = compute_md5(entry.path());
                doc.mtime = fs::last_write_time(entry.path());
                docs.push_back(doc);
            }
        }
        return docs;
    }

    // Führt update_docs_db.py aus
    bool update_databases() {
        std::string cmd = "python3 scripts/update_docs_db.py 2>&1";
        std::string output = run_command(cmd);
        if (output.empty()) {
            logger.info("docs.db aktualisiert");
            return true;
        } else {
            logger.error("DB-Update fehlgeschlagen: " + output);
            return false;
        }
    }

    // Führt tree_indexer_v2.py aus
    bool update_tree_db_v2() {
        std::string cmd = "python3 scripts/tree_indexer_v2.py 2>&1";
        std::string output = run_command(cmd);
        if (output.empty()) {
            logger.info("tree.db v2 aktualisiert");
            return true;
        } else {
            logger.error("Tree-DB v2 fehlgeschlagen: " + output);
            return false;
        }
    }

    // Erstellt Backups
    void create_backup() {
        std::string timestamp = get_backup_timestamp();
        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        for (const auto& db_name : db_names) {
            fs::path source = "db/" + db_name;
            if (fs::exists(source)) {
                fs::path backup_path = "db/backups/" + timestamp + "_" + db_name + ".bak";
                try {
                    fs::copy_file(source, backup_path, fs::copy_options::overwrite_existing);
                    logger.info("Backup erstellt: " + backup_path.filename().string());
                } catch (const std::exception& e) {
                    logger.error("Fehler beim Kopieren von " + source.string() + ": " + e.what());
                }
            }
        }
    }

    // Aufräumen alter Backups
    void cleanup_old_backups() {
        auto now = std::chrono::system_clock::now();
        auto cutoff_time = std::chrono::system_clock::to_time_t(
            std::chrono::system_clock::now() - std::chrono::hours(24 * retention_days)
        );

        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        int deleted = 0;

        for (const auto& db_name : db_names) {
            for (const auto& entry : fs::directory_iterator("db/backups")) {
                if (entry.is_regular_file() && entry.path().extension() == ".bak") {
                    std::string filename = entry.path().filename().string();
                    // Format: YYYY-MM-DD_HH-MM_docs.db.bak
                    if (filename.find(db_name + ".bak") != std::string::npos) {
                        try {
                            // Extrahiere Datum aus Filename
                            std::string date_part = filename.substr(0, 10);
                            std::string time_part = filename.substr(11, 5);
                            std::string datetime_str = date_part + " " + time_part;
                            std::tm tm;
                            strptime(datetime_str.c_str(), "%Y-%m-%d %H-%M", &tm);
                            std::time_t backup_time = mktime(&tm);

                            if (backup_time < cutoff_time) {
                                fs::remove(entry.path());
                                deleted++;
                                logger.info("Altes Backup gelöscht: " + filename);
                            }
                        } catch (...) {
                            logger.warn("Konnte Backup-Datum nicht parsen: " + filename);
                        }
                    }
                }
            }
        }

        if (deleted == 0) {
            logger.info("Keine alten Backups zum Löschen");
        } else {
            logger.info(std::to_string(deleted) + " alte Backups gelöscht (< 3 Tage)");
        }
    }

public:
    DatabaseMaintainer() {
        // Verzeichnisse erstellen
        fs::create_directories("db/backups");
        fs::create_directories("logs/db-maintainer");
        fs::create_directories("important");
    }

    void run_cycle() {
        logger.info("============================================================");
        logger.info("DB MAINTAINER CYCLE START");
        logger.info("============================================================");

        auto state = load_json_state();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.info("Führe tree -a -L 6 aus...");
        std::string tree_output = run_tree_command();
        if (!tree_output.empty()) {
            update_tree_file(tree_output);
            state["last_tree_update"] = std::to_string(std::chrono::system_clock::to_time_t(std::chrono::system_clock::now()));
        }

        // 2. tree.db aktualisieren (intern v2)
        logger.info("Aktualisiere tree.db v2...");
        update_tree_db_v2();

        // 3. Änderungen prüfen
        logger.info("Prüfe auf Dokumentations-Änderungen...");
        std::vector<DocInfo> current_docs = scan_documentations();
        std::map<std::string, std::string> current_hashes;
        std::vector<std::string> changes;

        for (const auto& doc : current_docs) {
            current_hashes[doc.path] = doc.hash;
            if (state.find("file_hashes") == state.end() || state["file_hashes"].find(doc.path) == state["file_hashes"].end()) {
                changes.push_back("NEW: " + doc.path);
            } else if (state["file_hashes"][doc.path] != doc.hash) {
                changes.push_back("CHANGED: " + doc.path);
            }
        }

        // Prüfe auf gelöschte Dateien
        if (state.find("file_hashes") != state.end()) {
            for (const auto& [old_path, old_hash] : state["file_hashes"]) {
                if (current_hashes.find(old_path) == current_hashes.end()) {
                    changes.push_back("DELETED: " + old_path);
                }
            }
        }

        if (!changes.empty()) {
            logger.info(std::to_string(changes.size()) + " Änderungen gefunden:");
            for (size_t i = 0; i < std::min<size_t>(changes.size(), 10); i++) {
                logger.info("  - " + changes[i]);
            }
            if (changes.size() > 10) {
                logger.info("  ... und " + std::to_string(changes.size() - 10) + " weitere");
            }

            // 4. docs.db aktualisieren
            logger.info("Aktualisiere docs.db...");
            if (update_databases()) {
                state["last_check"] = std::to_string(std::chrono::system_clock::to_time_t(std::chrono::system_clock::now()));
                // Speichere Hashes als JSON-String
                std::string hashes_json = "{";
                bool first = true;
                for (const auto& [path, hash] : current_hashes) {
                    if (!first) hashes_json += ",";
                    hashes_json += "\"" + path + "\":\"" + hash + "\"";
                    first = false;
                }
                hashes_json += "}";
                state["file_hashes"] = hashes_json;
            }
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        bool do_backup = true;
        if (state.find("last_backup") != state.end() && !state["last_backup"].empty()) {
            try {
                std::time_t last_backup_time = std::stoll(state["last_backup"]);
                auto now = std::chrono::system_clock::now();
                auto diff = std::chrono::duration_cast<std::chrono::hours>(now - std::chrono::system_clock::from_time_t(last_backup_time));
                if (diff.count() < 1) {
                    do_backup = false;
                }
            } catch (...) {
                do_backup = true;
            }
        }

        if (do_backup) {
            logger.info("Erstelle stündliches Backup...");
            create_backup();
            state["last_backup"] = std::to_string(std::chrono::system_clock::to_time_t(std::chrono::system_clock::now()));

            // 6. Alte Backups aufräumen (3 Tage Retention)
            logger.info("Räume alte Backups auf (3 Tage Retention)...");
            cleanup_old_backups();
        } else {
            logger.info("Backup nicht nötig (letztes < 1h)");
        }

        save_json_state(state);

        logger.info("============================================================");
        logger.info("DB MAINTAINER CYCLE END");
        logger.info("============================================================");
    }
};

int main() {
    try {
        DatabaseMaintainer maintainer;
        maintainer.run_cycle();
    } catch (const std::exception& e) {
        Logger logger;
        logger.error("CRITICAL ERROR: " + std::string(e.what()));
        return 1;
    }
    return 0;
}
