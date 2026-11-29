// abstraction-provenance: {"artifact_sha256": "edc618ad63619bb814065b0d5bce1c238d562f2e2c937726d686acd14c70718d", "source_sha256": "8d48f51942bb1c171bbd41e0696beb0722cb4b94d6596233f54b32928b645086", "target_language": "cpp"}
// db_maintainer.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:scripts/db_maintainer.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <map>
#include <filesystem>
#include <chrono>
#include <sstream>
#include <iomanip>
#include <cstdlib>
#include <cstring>
#include <algorithm>
#include <memory>
#include <stdexcept>

namespace fs = std::filesystem;
using json = nlohmann::json;

/**
 * Database Maintainer Sub-Agent
 * Automated database maintenance with 30min checks, hourly backups (3 days retention),
 * band tree command execution for important/openclaw-tree.txt
 */

class Logger {
public:
    Logger() {
        auto now = std::chrono::system_clock::now();
        auto today_time_t = std::chrono::system_clock::to_time_t(now);
        std::tm* tm_ptr = std::localtime(&today_time_t);
        char buffer[11];
        std::strftime(buffer, sizeof(buffer), "%Y-%m-%d", tm_ptr);
        log_file = LOG_DIR / (std::string(buffer) + ".log");
    }

    void log(const std::string& level, const std::string& message) {
        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm* tm_ptr = std::localtime(&time_t_now);
        char buffer[20];
        std::strftime(buffer, sizeof(buffer), "%Y-%m-%d %H:%M:%S", tm_ptr);
        std::string timestamp(buffer);

        std::string line = "[" + timestamp + "] [" + level + "] " + message;
        std::cout << line << std::endl;

        std::ofstream file(log_file, std::ios::app);
        if (file.is_open()) {
            file << line << std::endl;
        }
    }

    void info(const std::string& msg) { log("INFO", msg); }
    void warn(const std::string& msg) { log("WARN", msg); }
    void error(const std::string& msg) { log("ERROR", msg); }

private:
    fs::path log_file;
};

class DatabaseMaintainer {
public:
    DatabaseMaintainer() : logger(std::make_unique<Logger>()) {}

    void run_cycle() {
        logger->info("============================================================");
        logger->info("DB MAINTAINER CYCLE START");
        logger->info("============================================================");

        auto state = load_state();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger->info("Führe tree -a -L 8 aus...");
        std::string tree_output = run_tree_command();
        if (!tree_output.empty()) {
            update_tree_file(tree_output);
            state["last_tree_update"] = get_current_iso_time();
        }

        // 2. tree.db aktualisieren (intern v2)
        logger->info("Aktualisiere tree.db v2...");
        update_tree_db_v2();

        // 3. Änderungen prüfen
        logger->info("Prüfe auf Dokumentations-Änderungen...");
        std::pair<std::vector<std::string>, std::map<std::string, std::string>> changes_result = check_for_changes();
        std::vector<std::string> changes = changes_result.first;
        std::map<std::string, std::string> current_hashes = changes_result.second;

        if (!changes.empty()) {
            logger->info(std::to_string(changes.size()) + " Änderungen gefunden:");
            int count = 0;
            for (const auto& change : changes) {
                if (++count <= 10) {
                    logger->info("  - " + change);
                } else {
                    break;
                }
            }
            if (changes.size() > 10) {
                logger->info("  ... und " + std::to_string(changes.size()-10) + " weitere");
            }

            // 4. docs.db aktualisieren
            logger->info("Aktualisiere docs.db...");
            if (update_databases()) {
                state["last_check"] = get_current_iso_time();
                state["file_hashes"] = json::object();
                for (const auto& pair : current_hashes) {
                    state["file_hashes"][pair.first] = pair.second;
                }
            }
        } else {
            logger->info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        bool do_backup = true;
        if (state.contains("last_backup") && !state["last_backup"].is_null()) {
            std::string last_backup_str = state["last_backup"];
            auto last_backup_time = parse_iso_time(last_backup_str);
            auto now = std::chrono::system_clock::now();
            auto diff = std::chrono::duration_cast<std::chrono::hours>(now - last_backup_time);
            do_backup = diff.count() >= 1;
        }

        if (do_backup) {
            logger->info("Erstelle stündliches Backup...");
            std::string timestamp = create_backup();
            state["last_backup"] = get_current_iso_time();

            // 6. Alte Backups aufräumen (3 Tage Retention)
            logger->info("Räume alte Backups auf (3 Tage Retention)...");
            cleanup_old_backups();
        } else {
            logger->info("Backup nicht nötig (letztes < 1h)");
        }

        save_state(state);

        logger->info("============================================================");
        logger->info("DB MAINTAINER CYCLE END");
        logger->info("============================================================");
    }

private:
    std::unique_ptr<Logger> logger;
    fs::path state_file = DB_DIR / "maintainer_state.json";
    int retention_days = 3; // 3 Tage Backup-Aufbewahrung

    static std::string get_current_iso_time() {
        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm* tm_ptr = std::localtime(&time_t_now);
        char buffer[25];
        std::strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%S", tm_ptr);
        return std::string(buffer);
    }

    static std::chrono::system_clock::time_point parse_iso_time(const std::string& iso_time) {
        std::tm tm = {};
        std::istringstream ss(iso_time);
        ss >> std::get_time(&tm, "%Y-%m-%dT%H:%M:%S");
        if (ss.fail()) {
            throw std::runtime_error("Failed to parse time string");
        }
        return std::chrono::system_clock::from_time_t(std::mktime(&tm));
    }

    json load_state() {
        if (fs::exists(state_file)) {
            std::ifstream file(state_file);
            if (file.is_open()) {
                json j;
                file >> j;
                return j;
            }
        }
        json state;
        state["last_check"] = nullptr;
        state["last_backup"] = nullptr;
        state["last_tree_update"] = nullptr;
        state["file_hashes"] = json::object();
        return state;
    }

    void save_state(const json& state) {
        std::ofstream file(state_file);
        if (file.is_open()) {
            file << state.dump(2) << std::endl;
        }
    }

    std::string get_file_hash(const fs::path& filepath) {
        try {
            std::ifstream file(filepath, std::ios::binary);
            if (!file.is_open()) return "";

            // Simple hash implementation using djb2 algorithm
            unsigned long hash = 5381;
            int c;
            while ((c = file.get()) != EOF) {
                hash = ((hash << 5) + hash) + c; /* hash * 33 + c */
            }
            return std::to_string(hash);
        } catch (...) {
            return "";
        }
    }

    std::string python_tree_fallback(int max_depth = 8) {
        std::ostringstream oss;
        oss << WORKSPACE.string() << "\n";

        std::function<void(const fs::path&, const std::string&, int)> walk =
            [&](const fs::path& dirpath, const std::string& prefix, int depth) {
                if (depth > max_depth) return;
                try {
                    std::vector<fs::directory_entry> entries;
                    for (const auto& entry : fs::directory_iterator(dirpath)) {
                        entries.push_back(entry);
                    }
                    std::sort(entries.begin(), entries.end(),
                              [](const fs::directory_entry& a, const fs::directory_entry& b) {
                                  bool a_is_dir = a.is_directory();
                                  bool b_is_dir = b.is_directory();
                                  if (a_is_dir != b_is_dir) return a_is_dir;
                                  return a.path().filename() < b.path().filename();
                              });

                    for (size_t i = 0; i < entries.size(); ++i) {
                        const auto& entry = entries[i];
                        std::string connector = (i == entries.size() - 1) ? "└── " : "├── ";
                        oss << prefix << connector << entry.path().filename().string() << "\n";
                        if (entry.is_directory() && !fs::is_symlink(entry.symlink_status())) {
                            std::string extension = (i == entries.size() - 1) ? "    " : "│   ";
                            walk(entry.path(), prefix + extension, depth + 1);
                        }
                    }
                } catch (...) {
                    // Ignore permission errors or other OS issues
                }
            };

        walk(WORKSPACE, "", 1);
        return oss.str();
    }

    std::string run_tree_command() {
        try {
#ifdef _WIN32
            std::string cmd = "tree /a /f \"" + WORKSPACE.string() + "\"";
#else
            std::string cmd = "tree -a -L 8 \"" + WORKSPACE.string() + "\"";
#endif
            FILE* pipe = popen(cmd.c_str(), "r");
            if (!pipe) {
                logger->warn("tree-Binary nicht installiert – nutze Python-Fallback");
                return python_tree_fallback();
            }

            char buffer[128];
            std::string result;
            while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
                result += buffer;
            }
            int status = pclose(pipe);

            if (status == 0) {
                logger->info("tree -a -L 8 erfolgreich ausgeführt");
                return result;
            } else {
                logger->warn("tree command fehlgeschlagen – nutze Python-Fallback");
                return python_tree_fallback();
            }
        } catch (...) {
            logger->error("tree command Exception");
            return "";
        }
    }

    bool update_tree_file(const std::string& tree_output) {
        if (tree_output.empty()) {
            return false;
        }

        fs::path tree_file = IMPORTANT_DIR / "openclaw-tree.txt";

        // Header mit Timestamp
        std::string header = "# OpenClaw Workspace Tree\n"
                             "# Generiert: " + get_current_iso_time() + "\n"
                             "# Befehl: tree -a -L 8 " + WORKSPACE.string() + "\n"
                             "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try {
            std::ofstream file(tree_file);
            if (file.is_open()) {
                file << header;
                file << tree_output;
                logger->info("openclaw-tree.txt aktualisiert: " + tree_file.string());
                return true;
            }
        } catch (...) {
            logger->error("Fehler beim Schreiben von openclaw-tree.txt");
            return false;
        }
        return false;
    }

    std::vector<std::map<std::string, std::string>> scan_documentations() {
        std::vector<std::map<std::string, std::string>> docs;

        std::vector<std::string> patterns = {"*.md"};
        for (const auto& pattern : patterns) {
            for (const auto& entry : fs::recursive_directory_iterator(WORKSPACE)) {
                if (entry.is_regular_file() && entry.path().extension() == ".md") {
                    std::string path_str = entry.path().string();
                    if (path_str.find("db/backups") == std::string::npos &&
                        path_str.find("node_modules") == std::string::npos) {
                        
                        std::map<std::string, std::string> doc_info;
                        doc_info["path"] = fs::relative(entry.path(), WORKSPACE).string();
                        doc_info["hash"] = get_file_hash(entry.path());
                        doc_info["mtime"] = std::to_string(entry.last_write_time().time_since_epoch().count());
                        docs.push_back(doc_info);
                    }
                }
            }
        }

        return docs;
    }

    std::pair<std::vector<std::string>, std::map<std::string, std::string>> check_for_changes() {
        json state = load_state();
        std::vector<std::map<std::string, std::string>> current_docs = scan_documentations();

        std::vector<std::string> changes;
        std::map<std::string, std::string> current_hashes;

        for (const auto& doc : current_docs) {
            std::string path = doc.at("path");
            std::string hash = doc.at("hash");
            current_hashes[path] = hash;

            if (!state["file_hashes"].contains(path)) {
                changes.push_back("NEW: " + path);
            } else if (state["file_hashes"][path] != hash) {
                changes.push_back("CHANGED: " + path);
            }
        }

        // Prüfe auf gelöschte Dateien
        for (auto it = state["file_hashes"].begin(); it != state["file_hashes"].end(); ++it) {
            std::string old_path = it.key();
            if (current_hashes.find(old_path) == current_hashes.end()) {
                changes.push_back("DELETED: " + old_path);
            }
        }

        return std::make_pair(changes, current_hashes);
    }

    bool update_databases() {
        try {
            std::string script_path = (WORKSPACE / "scripts" / "update_docs_db.py").string();
            std::string cmd = "python3 \"" + script_path + "\"";
            int result = system(cmd.c_str());

            if (result == 0) {
                logger->info("docs.db aktualisiert");
                return true;
            } else {
                logger->error("DB-Update fehlgeschlagen");
                return false;
            }
        } catch (...) {
            logger->error("DB-Update Exception");
            return false;
        }
    }

    bool update_tree_db_v2() {
        try {
            std::string script_path = (WORKSPACE / "scripts" / "tree_indexer_v2.py").string();
            std::string cmd = "python3 \"" + script_path + "\"";
            int result = system(cmd.c_str());

            if (result == 0) {
                logger->info("tree.db v2 aktualisiert");
                return true;
            } else {
                logger->error("Tree-DB v2 fehlgeschlagen");
                return false;
            }
        } catch (...) {
            logger->error("Tree-DB v2 Exception");
            return false;
        }
    }

    std::string create_backup() {
        auto now = std::chrono::system_clock::now();
        auto time_t_now = std::chrono::system_clock::to_time_t(now);
        std::tm* tm_ptr = std::localtime(&time_t_now);
        char buffer[20];
        std::strftime(buffer, sizeof(buffer), "%Y-%m-%d_%H-%M", tm_ptr);
        std::string timestamp(buffer);

        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        for (const auto& db_name : db_names) {
            fs::path source = DB_DIR / db_name;
            if (fs::exists(source)) {
                std::string backup_name = timestamp + "_" + db_name + ".bak";
                fs::path backup_path = BACKUP_DIR / backup_name;
                fs::copy_file(source, backup_path, fs::copy_options::overwrite_existing);
                logger->info("Backup erstellt: " + backup_name);
            }
        }

        return timestamp;
    }

    void cleanup_old_backups() {
        auto cutoff = std::chrono::system_clock::now() - std::chrono::hours(retention_days * 24);
        int deleted = 0;

        std::vector<std::string> db_names = {"docs.db", "tree.db"};
        for (const auto& db_name : db_names) {
            for (const auto& entry : fs::directory_iterator(BACKUP_DIR)) {
                std::string filename = entry.path().filename().string();
                if (filename.find("_" + db_name + ".bak") != std::string::npos) {
                    try {
                        // Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
                        size_t underscore_pos = filename.find('_');
                        if (underscore_pos != std::string::npos) {
                            std::string date_part = filename.substr(0, underscore_pos);
                            std::string time_part = filename.substr(underscore_pos+1, 5); // HH-MM part
                            
                            std::string combined = date_part + "_" + time_part;
                            std::tm tm = {};
                            std::istringstream ss(combined);
                            ss >> std::get_time(&tm, "%Y-%m-%d_%H-%M");
                            if (!ss.fail()) {
                                auto backup_time = std::chrono::system_clock::from_time_t(std::mktime(&tm));
                                
                                if (backup_time < cutoff) {
                                    fs::remove(entry.path());
                                    deleted++;
                                    logger->info("Altes Backup gelöscht: " + filename);
                                }
                            }
                        }
                    } catch (...) {
                        logger->warn("Konnte Backup-Datum nicht parsen: " + filename);
                    }
                }
            }
        }

        if (deleted == 0) {
            logger->info("Keine alten Backups zum Löschen");
        } else {
            logger->info(std::to_string(deleted) + " alte Backups gelöscht (< 3 Tage)");
        }
    }
};

void main_func() {
    auto maintainer = std::make_unique<DatabaseMaintainer>();

    try {
        maintainer->run_cycle();
    } catch (const std::exception& e) {
        maintainer->logger->error("CRITICAL ERROR: " + std::string(e.what()));
        exit(1);
    }
}

int main() {
    main_func();
    return 0;
}
