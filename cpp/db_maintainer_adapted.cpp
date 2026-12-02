// abstraction-provenance: {"artifact_sha256": "2358e85fb44b99c5419b60241374c18687457c563e3c05540bef062e78cc8598", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "cpp"}
// db_maintainer_adapted.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <filesystem>
#include <chrono>
#include <sstream>
#include <iomanip>
#include <map>
#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <cstdio>
#include <openssl/md5.h>
#include <nlohmann/json.hpp>

namespace fs = std::filesystem;
using json = nlohmann::json;

// Konstanten
const fs::path WORKSPACE = "/workspace/.openclaw/workspace";
const fs::path DB_DIR = WORKSPACE / "db";
const fs::path BACKUP_DIR = DB_DIR / "backups";
const fs::path LOG_DIR = WORKSPACE / "logs" / "db-maintainer";
const fs::path IMPORTANT_DIR = WORKSPACE / "important";

class Logger {
private:
    fs::path log_file;

public:
    Logger() {
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        std::tm tm = *std::localtime(&time_t);
        std::ostringstream oss;
        oss << std::put_time(&tm, "%Y-%m-%d");
        log_file = LOG_DIR / (oss.str() + ".log");
    }

    void log(const std::string& level, const std::string& message) {
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        std::tm tm = *std::localtime(&time_t);
        std::ostringstream oss;
        oss << std::put_time(&tm, "%Y-%m-%d %H:%M:%S");
        std::string line = "[" + oss.str() + "] [" + level + "] " + message;
        std::cout << line << std::endl;
        std::ofstream f(log_file, std::ios::app);
        if (f.is_open()) {
            f << line << std::endl;
        }
    }

    void info(const std::string& msg) { log("INFO", msg); }
    void warn(const std::string& msg) { log("WARN", msg); }
    void error(const std::string& msg) { log("ERROR", msg); }
};

class DatabaseMaintainer {
private:
    Logger logger;
    fs::path state_file;
    int retention_days;

public:
    DatabaseMaintainer() : state_file(DB_DIR / "maintainer_state.json"), retention_days(3) {}

    json load_state() {
        if (fs::exists(state_file)) {
            std::ifstream f(state_file);
            if (f.is_open()) {
                json j;
                f >> j;
                return j;
            }
        }
        return {
            {"last_check", nullptr},
            {"last_backup", nullptr},
            {"last_tree_update", nullptr},
            {"file_hashes", json::object()}
        };
    }

    void save_state(const json& state) {
        std::ofstream f(state_file);
        if (f.is_open()) {
            f << state.dump(2);
        }
    }

    std::string get_file_hash(const fs::path& filepath) {
        std::ifstream file(filepath, std::ios::binary);
        if (!file.is_open()) {
            return "";
        }

        MD5_CTX md5_ctx;
        MD5_Init(&md5_ctx);

        char buffer[4096];
        while (file.read(buffer, sizeof(buffer))) {
            MD5_Update(&md5_ctx, buffer, sizeof(buffer));
        }
        MD5_Update(&md5_ctx, buffer, file.gcount());

        unsigned char digest[MD5_DIGEST_LENGTH];
        MD5_Final(digest, &md5_ctx);

        std::ostringstream oss;
        for (int i = 0; i < MD5_DIGEST_LENGTH; ++i) {
            oss << std::hex << std::setw(2) << std::setfill('0') << static_cast<int>(digest[i]);
        }
        return oss.str();
    }

    std::string run_tree_command() {
        // Versuche zuerst den systemweiten tree-Befehl
        FILE* pipe = popen("tree -a -L 6 /workspace/.openclaw/workspace", "r");
        if (pipe) {
            std::ostringstream oss;
            char buffer[4096];
            while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
                oss << buffer;
            }
            int status = pclose(pipe);
            if (status == 0) {
                logger.info("tree -a -L 6 erfolgreich ausgeführt");
                return oss.str();
            } else {
                logger.warn("tree command fehlgeschlagen, fallback to Python implementation");
                return python_tree();
            }
        } else {
            logger.warn("tree command nicht gefunden, verwende Python Implementation");
            return python_tree();
        }
    }

    std::string python_tree() {
        try {
            std::vector<std::string> lines;
            int max_depth = 6;

            std::function<void(const fs::path&, const std::string&, int)> walk;
            walk = [&](const fs::path& dir_path, const std::string& prefix, int depth) {
                if (depth > max_depth) return;
                
                try {
                    std::vector<fs::directory_entry> entries;
                    for (const auto& entry : fs::directory_iterator(dir_path)) {
                        entries.push_back(entry);
                    }
                    std::sort(entries.begin(), entries.end(), 
                              [](const fs::directory_entry& a, const fs::directory_entry& b) {
                                  return a.path().filename().string() < b.path().filename().string();
                              });

                    for (size_t i = 0; i < entries.size(); ++i) {
                        const auto& entry = entries[i];
                        bool is_last = (i == entries.size() - 1);
                        std::string connector = is_last ? "└── " : "├── ";
                        lines.push_back(prefix + connector + entry.path().filename().string());
                        
                        if (entry.is_directory() && depth < max_depth) {
                            std::string extension = is_last ? "    " : "│   ";
                            walk(entry.path(), prefix + extension, depth + 1);
                        }
                    }
                } catch (const fs::filesystem_error&) {
                    lines.push_back(prefix + "└── [Permission Denied]");
                }
            };

            lines.push_back(WORKSPACE.filename().string());
            walk(WORKSPACE, "", 0);
            
            std::ostringstream oss;
            for (const auto& line : lines) {
                oss << line << "\n";
            }
            return oss.str();
        } catch (const std::exception& e) {
            logger.error("Python tree implementation failed: " + std::string(e.what()));
            return "Error generating tree: " + std::string(e.what());
        }
    }

    bool update_tree_file(const std::string& tree_output) {
        if (tree_output.empty()) {
            return false;
        }

        fs::path tree_file = IMPORTANT_DIR / "openclaw-tree.txt";
        
        // Header mit Timestamp
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        std::tm tm = *std::localtime(&time_t);
        std::ostringstream oss;
        oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%S");
        
        std::string header = "# OpenClaw Workspace Tree\n"
                             "# Generiert: " + oss.str() + "\n"
                             "# Befehl: tree -a -L 6 " + WORKSPACE.string() + "\n"
                             "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        std::ofstream f(tree_file);
        if (f.is_open()) {
            f << header << tree_output;
            logger.info("openclaw-tree.txt aktualisiert: " + tree_file.string());
            return true;
        } else {
            logger.error("Fehler beim Schreiben von openclaw-tree.txt");
            return false;
        }
    }

    std::vector<json> scan_documentations() {
        std::vector<json> docs;
        
        for (const auto& entry : fs::recursive_directory_iterator(WORKSPACE)) {
            if (entry.is_regular_file() && entry.path().extension() == ".md") {
                std::string path_str = fs::relative(entry.path(), WORKSPACE).string();
                if (path_str.find("db/backups") == std::string::npos && 
                    path_str.find("node_modules") == std::string::npos) {
                    docs.push_back({
                        {"path", path_str},
                        {"hash", get_file_hash(entry.path())},
                        {"mtime", std::chrono::duration_cast<std::chrono::seconds>(
                                    entry.last_write_time().time_since_epoch()).count()}
                    });
                }
            }
        }
        
        return docs;
    }

    std::pair<std::vector<std::string>, std::map<std::string, std::string>> check_for_changes() {
        json state = load_state();
        std::vector<json> current_docs = scan_documentations();
        
        std::vector<std::string> changes;
        std::map<std::string, std::string> current_hashes;
        
        for (const auto& doc : current_docs) {
            std::string path = doc["path"];
            std::string hash = doc["hash"];
            current_hashes[path] = hash;
            
            if (!state["file_hashes"].contains(path)) {
                changes.push_back("NEW: " + path);
            } else if (state["file_hashes"][path] != hash) {
                changes.push_back("CHANGED: " + path);
            }
        }
        
        // Prüfe auf gelöschte Dateien
        for (const auto& [old_path, _] : state["file_hashes"].items()) {
            if (current_hashes.find(old_path) == current_hashes.end()) {
                changes.push_back("DELETED: " + old_path);
            }
        }
        
        return std::make_pair(changes, current_hashes);
    }

    bool update_databases() {
        try {
            // Update docs.db
            std::string cmd = "python3 " + (WORKSPACE / "scripts" / "update_docs_db.py").string();
            int result = std::system(cmd.c_str());
            
            if (result == 0) {
                logger.info("docs.db aktualisiert");
                return true;
            } else {
                logger.error("DB-Update fehlgeschlagen");
                return false;
            }
        } catch (const std::exception& e) {
            logger.error("DB-Update Exception: " + std::string(e.what()));
            return false;
        }
    }

    bool update_tree_db_v2() {
        try {
            std::string cmd = "python3 " + (WORKSPACE / "scripts" / "tree_indexer_v2.py").string();
            int result = std::system(cmd.c_str());
            
            if (result == 0) {
                logger.info("tree.db v2 aktualisiert");
                return true;
            } else {
                logger.error("Tree-DB v2 fehlgeschlagen");
                return false;
            }
        } catch (const std::exception& e) {
            logger.error("Tree-DB v2 Exception: " + std::string(e.what()));
            return false;
        }
    }

    std::string create_backup() {
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        std::tm tm = *std::localtime(&time_t);
        std::ostringstream oss;
        oss << std::put_time(&tm, "%Y-%m-%d_%H-%M");
        std::string timestamp = oss.str();
        
        for (const std::string& db_name : {"docs.db", "tree.db"}) {
            fs::path source = DB_DIR / db_name;
            if (fs::exists(source)) {
                std::string backup_name = timestamp + "_" + db_name + ".bak";
                fs::path backup_path = BACKUP_DIR / backup_name;
                fs::copy_file(source, backup_path);
                logger.info("Backup erstellt: " + backup_name);
            }
        }
        
        return timestamp;
    }

    void cleanup_old_backups() {
        auto now = std::chrono::system_clock::now();
        auto cutoff = now - std::chrono::hours(24 * retention_days);
        int deleted = 0;
        
        for (const std::string& db_name : {"docs.db", "tree.db"}) {
            for (const auto& entry : fs::directory_iterator(BACKUP_DIR)) {
                std::string filename = entry.path().filename().string();
                if (filename.find("_" + db_name + ".bak") != std::string::npos) {
                    try {
                        // Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                        size_t pos = filename.find('_');
                        if (pos != std::string::npos) {
                            std::string date_part = filename.substr(0, pos);
                            std::string time_part = filename.substr(pos+1, 5); // HH-MM
                            
                            std::tm tm = {};
                            std::istringstream iss(date_part + " " + time_part);
                            iss >> std::get_time(&tm, "%Y-%m-%d %H-%M");
                            
                            if (iss.fail()) {
                                logger.warn("Konnte Backup-Datum nicht parsen: " + filename);
                                continue;
                            }
                            
                            auto backup_time = std::chrono::system_clock::from_time_t(std::mktime(&tm));
                            if (backup_time < cutoff) {
                                fs::remove(entry.path());
                                deleted++;
                                logger.info("Altes Backup gelöscht: " + filename);
                            }
                        }
                    } catch (...) {
                        logger.warn("Konnte Backup-Datum nicht parsen: " + filename);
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

    void run_cycle() {
        logger.info("============================================================");
        logger.info("DB MAINTAINER CYCLE START");
        logger.info("============================================================");
        
        json state = load_state();
        
        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.info("Führe tree -a -L 8 aus...");
        std::string tree_output = run_tree_command();
        if (!tree_output.empty()) {
            update_tree_file(tree_output);
            auto now = std::chrono::system_clock::now();
            auto time_t = std::chrono::system_clock::to_time_t(now);
            std::tm tm = *std::localtime(&time_t);
            std::ostringstream oss;
            oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%S");
            state["last_tree_update"] = oss.str();
        }
        
        // 2. tree.db aktualisieren (intern v2)
        logger.info("Aktualisiere tree.db v2...");
        update_tree_db_v2();
        
        // 3. Änderungen prüfen
        logger.info("Prüfe auf Dokumentations-Änderungen...");
        auto [changes, current_hashes] = check_for_changes();
        
        if (!changes.empty()) {
            logger.info(std::to_string(changes.size()) + " Änderungen gefunden:");
            for (size_t i = 0; i < std::min(size_t(10), changes.size()); ++i) {
                logger.info("  - " + changes[i]);
            }
            if (changes.size() > 10) {
                logger.info("  ... und " + std::to_string(changes.size()-10) + " weitere");
            }
            
            // 4. docs.db aktualisieren
            logger.info("Aktualisiere docs.db...");
            if (update_databases()) {
                auto now = std::chrono::system_clock::now();
                auto time_t = std::chrono::system_clock::to_time_t(now);
                std::tm tm = *std::localtime(&time_t);
                std::ostringstream oss;
                oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%S");
                state["last_check"] = oss.str();
                
                state["file_hashes"] = json::object();
                for (const auto& [path, hash] : current_hashes) {
                    state["file_hashes"][path] = hash;
                }
            }
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }
        
        // 5. Prüfe ob Backup fällig (stündlich)
        bool do_backup = false;
        if (state.contains("last_backup") && !state["last_backup"].is_null()) {
            std::string last_backup_str = state["last_backup"];
            std::tm tm = {};
            std::istringstream iss(last_backup_str);
            iss >> std::get_time(&tm, "%Y-%m-%dT%H:%M:%S");
            if (!iss.fail()) {
                auto last_backup_time = std::chrono::system_clock::from_time_t(std::mktime(&tm));
                auto now = std::chrono::system_clock::now();
                auto diff = std::chrono::duration_cast<std::chrono::hours>(now - last_backup_time);
                do_backup = diff.count() >= 1;
            } else {
                do_backup = true;
            }
        } else {
            do_backup = true;
        }
        
        if (do_backup) {
            logger.info("Erstelle stündliches Backup...");
            std::string timestamp = create_backup();
            auto now = std::chrono::system_clock::now();
            auto time_t = std::chrono::system_clock::to_time_t(now);
            std::tm tm = *std::localtime(&time_t);
            std::ostringstream oss;
            oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%S");
            state["last_backup"] = oss.str();
            
            // 6. Alte Backups aufräumen (3 Tage Retention)
            logger.info("Räume alte Backups auf (3 Tage Retention)...");
            cleanup_old_backups();
        } else {
            logger.info("Backup nicht nötig (letztes < 1h)");
        }
        
        save_state(state);
        
        logger.info("============================================================");
        logger.info("DB MAINTAINER CYCLE END");
        logger.info("============================================================");
    }
};

void main_func() {
    DatabaseMaintainer maintainer;
    
    try {
        maintainer.run_cycle();
    } catch (const std::exception& e) {
        maintainer.logger.error("CRITICAL ERROR: " + std::string(e.what()));
        std::exit(1);
    }
}

int main() {
    // Verzeichnisse erstellen
    fs::create_directories(BACKUP_DIR);
    fs::create_directories(LOG_DIR);
    
    main_func();
    return 0;
}
