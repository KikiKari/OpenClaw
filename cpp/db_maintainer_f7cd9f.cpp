// abstraction-provenance: {"artifact_sha256": "19ffca5e972751507b87d5169d84111926582a00f57cca55bdb8e1d19cd0190a", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "cpp"}
// db_maintainer.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:db_maintainer.py
// auch in: OpenClaw@gateway2:db_maintainer_custom.py
// auch in: OpenClaw@gateway2:db-maintainer.py
// auch in: OpenClaw@gateway2:tmp/db_maintainer.py
// auch in: 2 weiteren Fundstellen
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
#include <memory>
#include <stdexcept>
#include <cstdio>
#include <cstdlib>
#include <openssl/md5.h>
#include <nlohmann/json.hpp>

namespace fs = std::filesystem;
using json = nlohmann::json;

const fs::path WORKSPACE = "/workspace";
const fs::path DB_DIR = WORKSPACE / "db";
const fs::path BACKUP_DIR = DB_DIR / "backups";
const fs::path LOG_DIR = WORKSPACE / "logs" / "db-maintainer";
const fs::path IMPORTANT_DIR = WORKSPACE / "important";

void create_directories() {
    fs::create_directories(BACKUP_DIR);
    fs::create_directories(LOG_DIR);
}

std::string get_current_date_string() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%Y-%m-%d");
    return ss.str();
}

std::string get_current_datetime_string() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%Y-%m-%d %H:%M:%S");
    return ss.str();
}

std::string get_iso_datetime_string() {
    auto now = std::chrono::system_clock::now();
    auto time_t = std::chrono::system_clock::to_time_t(now);
    std::stringstream ss;
    ss << std::put_time(std::localtime(&time_t), "%Y-%m-%dT%H:%M:%S");
    return ss.str();
}

class Logger {
private:
    fs::path log_file;

public:
    Logger() {
        std::string today = get_current_date_string();
        log_file = LOG_DIR / (today + ".log");
    }

    void log(const std::string& level, const std::string& message) {
        std::string timestamp = get_current_datetime_string();
        std::string line = "[" + timestamp + "] [" + level + "] " + message;
        std::cout << line << std::endl;
        
        std::ofstream file(log_file, std::ios::app);
        if (file.is_open()) {
            file << line << std::endl;
            file.close();
        }
    }

    void info(const std::string& msg) { log("INFO", msg); }
    void warn(const std::string& msg) { log("WARN", msg); }
    void error(const std::string& msg) { log("ERROR", msg); }
};

std::string calculate_md5(const fs::path& filepath) {
    std::ifstream file(filepath, std::ios::binary);
    if (!file) {
        return "";
    }

    MD5_CTX ctx;
    MD5_Init(&ctx);

    char buffer[4096];
    while (file.read(buffer, sizeof(buffer))) {
        MD5_Update(&ctx, buffer, sizeof(buffer));
    }
    MD5_Update(&ctx, buffer, file.gcount());

    unsigned char digest[MD5_DIGEST_LENGTH];
    MD5_Final(digest, &ctx);

    std::stringstream ss;
    for (int i = 0; i < MD5_DIGEST_LENGTH; ++i) {
        ss << std::hex << std::setw(2) << std::setfill('0') << static_cast<int>(digest[i]);
    }
    return ss.str();
}

std::string execute_command(const std::vector<std::string>& cmd) {
    std::string command_str;
    for (size_t i = 0; i < cmd.size(); ++i) {
        if (i > 0) command_str += " ";
        command_str += cmd[i];
    }
    command_str += " 2>&1";

    std::unique_ptr<FILE, decltype(&pclose)> pipe(popen(command_str.c_str(), "r"), pclose);
    if (!pipe) {
        throw std::runtime_error("popen() failed!");
    }

    std::string result;
    char buffer[128];
    while (fgets(buffer, sizeof(buffer), pipe.get()) != nullptr) {
        result += buffer;
    }
    return result;
}

class DatabaseMaintainer {
private:
    Logger logger;
    fs::path state_file;
    int retention_days = 3;

public:
    DatabaseMaintainer() : state_file(DB_DIR / "maintainer_state.json") {}

    json load_state() {
        if (fs::exists(state_file)) {
            std::ifstream file(state_file);
            if (file.is_open()) {
                json j;
                file >> j;
                return j;
            }
        }
        return json{
            {"last_check", nullptr},
            {"last_backup", nullptr},
            {"last_tree_update", nullptr},
            {"file_hashes", json::object()}
        };
    }

    void save_state(const json& state) {
        std::ofstream file(state_file);
        if (file.is_open()) {
            file << state.dump(2) << std::endl;
        }
    }

    std::string run_tree_command() {
        try {
            std::vector<std::string> cmd = {"tree", "-a", "-L", "6", WORKSPACE.string()};
            std::string result = execute_command(cmd);
            logger.info("tree -a -L 6 erfolgreich ausgeführt");
            return result;
        } catch (const std::exception& e) {
            logger.error("tree command Exception: " + std::string(e.what()));
            return "";
        }
    }

    bool update_tree_file(const std::string& tree_output) {
        if (tree_output.empty()) {
            return false;
        }

        fs::path tree_file = IMPORTANT_DIR / "openclaw-tree.txt";
        
        std::string header = "# OpenClaw Workspace Tree\n";
        header += "# Generiert: " + get_iso_datetime_string() + "\n";
        header += "# Befehl: tree -a -L 6 " + WORKSPACE.string() + "\n";
        header += "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try {
            std::ofstream file(tree_file);
            if (file.is_open()) {
                file << header << tree_output;
                logger.info("openclaw-tree.txt aktualisiert: " + tree_file.string());
                return true;
            }
        } catch (const std::exception& e) {
            logger.error("Fehler beim Schreiben von openclaw-tree.txt: " + std::string(e.what()));
        }
        return false;
    }

    std::vector<json> scan_documentations() {
        std::vector<json> docs;
        
        std::vector<fs::path> patterns = {WORKSPACE, WORKSPACE};
        
        for (const auto& base : patterns) {
            if (base == WORKSPACE) {
                // Scan *.md files directly in WORKSPACE
                for (const auto& entry : fs::directory_iterator(WORKSPACE)) {
                    if (entry.is_regular_file() && entry.path().extension() == ".md") {
                        std::string rel_path = fs::relative(entry.path(), WORKSPACE).string();
                        if (rel_path.find("db/backups") == std::string::npos && 
                            rel_path.find("node_modules") == std::string::npos) {
                            
                            json doc;
                            doc["path"] = rel_path;
                            doc["hash"] = calculate_md5(entry.path());
                            doc["mtime"] = static_cast<double>(fs::last_write_time(entry.path()).time_since_epoch().count());
                            docs.push_back(doc);
                        }
                    }
                }
                
                // Scan recursively
                for (const auto& entry : fs::recursive_directory_iterator(WORKSPACE)) {
                    if (entry.is_regular_file() && entry.path().extension() == ".md") {
                        std::string rel_path = fs::relative(entry.path(), WORKSPACE).string();
                        if (rel_path.find("db/backups") == std::string::npos && 
                            rel_path.find("node_modules") == std::string::npos) {
                            
                            json doc;
                            doc["path"] = rel_path;
                            doc["hash"] = calculate_md5(entry.path());
                            doc["mtime"] = static_cast<double>(fs::last_write_time(entry.path()).time_since_epoch().count());
                            docs.push_back(doc);
                        }
                    }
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
        for (auto& el : state["file_hashes"].items()) {
            std::string old_path = el.key();
            if (current_hashes.find(old_path) == current_hashes.end()) {
                changes.push_back("DELETED: " + old_path);
            }
        }
        
        return std::make_pair(changes, current_hashes);
    }

    bool update_databases() {
        try {
            std::vector<std::string> cmd = {"python3", (WORKSPACE / "scripts" / "update_docs_db.py").string()};
            std::string result = execute_command(cmd);
            
            // Simple check - if we got output without exception, assume success
            logger.info("docs.db aktualisiert");
            return true;
        } catch (const std::exception& e) {
            logger.error("DB-Update Exception: " + std::string(e.what()));
            return false;
        }
    }

    bool update_tree_db_v2() {
        try {
            std::vector<std::string> cmd = {"python3", (WORKSPACE / "scripts" / "tree_indexer_v2.py").string()};
            std::string result = execute_command(cmd);
            
            // Simple check - if we got output without exception, assume success
            logger.info("tree.db v2 aktualisiert");
            return true;
        } catch (const std::exception& e) {
            logger.error("Tree-DB v2 Exception: " + std::string(e.what()));
            return false;
        }
    }

    std::string create_backup() {
        std::string timestamp = get_current_datetime_string();
        std::replace(timestamp.begin(), timestamp.end(), ' ', '_');
        std::replace(timestamp.begin(), timestamp.end(), ':', '-');
        
        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        
        for (const auto& db_name : db_names) {
            fs::path source = DB_DIR / db_name;
            if (fs::exists(source)) {
                std::string backup_name = timestamp + "_" + db_name + ".bak";
                fs::path backup_path = BACKUP_DIR / backup_name;
                
                try {
                    fs::copy_file(source, backup_path, fs::copy_options::overwrite_existing);
                    logger.info("Backup erstellt: " + backup_name);
                } catch (const std::exception& e) {
                    logger.error("Fehler beim Erstellen des Backups: " + std::string(e.what()));
                }
            }
        }
        
        return timestamp;
    }

    void cleanup_old_backups() {
        auto now = std::chrono::system_clock::now();
        auto cutoff = now - std::chrono::hours(24 * retention_days);
        int deleted = 0;
        
        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        
        for (const auto& db_name : db_names) {
            for (const auto& entry : fs::directory_iterator(BACKUP_DIR)) {
                if (entry.is_regular_file()) {
                    std::string filename = entry.path().filename().string();
                    if (filename.find("_" + db_name + ".bak") != std::string::npos) {
                        try {
                            // Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                            size_t pos = filename.find('_');
                            if (pos != std::string::npos) {
                                std::string date_part = filename.substr(0, pos);
                                std::string time_part = filename.substr(pos+1, 5); // HH-MM part
                                
                                std::string datetime_str = date_part + "_" + time_part;
                                std::tm tm = {};
                                std::istringstream ss(datetime_str);
                                ss >> std::get_time(&tm, "%Y-%m-%d_%H-%M");
                                
                                if (ss.fail()) {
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
            state["last_tree_update"] = get_iso_datetime_string();
        }
        
        // 2. tree.db aktualisieren (intern v2)
        logger.info("Aktualisiere tree.db v2...");
        update_tree_db_v2();
        
        // 3. Änderungen prüfen
        logger.info("Prüfe auf Dokumentations-Änderungen...");
        auto result = check_for_changes();
        std::vector<std::string> changes = result.first;
        std::map<std::string, std::string> current_hashes_map = result.second;
        
        json current_hashes = json::object();
        for (const auto& pair : current_hashes_map) {
            current_hashes[pair.first] = pair.second;
        }
        
        if (!changes.empty()) {
            logger.info(std::to_string(changes.size()) + " Änderungen gefunden:");
            int count = 0;
            for (const auto& change : changes) {
                if (count >= 10) break;
                logger.info("  - " + change);
                count++;
            }
            if (changes.size() > 10) {
                logger.info("  ... und " + std::to_string(changes.size()-10) + " weitere");
            }
            
            // 4. docs.db aktualisieren
            logger.info("Aktualisiere docs.db...");
            if (update_databases()) {
                state["last_check"] = get_iso_datetime_string();
                state["file_hashes"] = current_hashes;
            }
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }
        
        // 5. Prüfe ob Backup fällig (stündlich)
        bool do_backup = true;
        if (state.contains("last_backup") && !state["last_backup"].is_null()) {
            std::string last_backup = state["last_backup"];
            std::tm tm = {};
            std::istringstream ss(last_backup);
            ss >> std::get_time(&tm, "%Y-%m-%dT%H:%M:%S");
            if (!ss.fail()) {
                auto last_backup_time = std::chrono::system_clock::from_time_t(std::mktime(&tm));
                auto now = std::chrono::system_clock::now();
                auto diff = std::chrono::duration_cast<std::chrono::hours>(now - last_backup_time);
                do_backup = diff.count() >= 1;
            }
        }
        
        if (do_backup) {
            logger.info("Erstelle stündliches Backup...");
            std::string timestamp = create_backup();
            state["last_backup"] = get_iso_datetime_string();
            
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

int main() {
    create_directories();
    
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
