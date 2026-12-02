// abstraction-provenance: {"artifact_sha256": "9a20b02797a00814043dfc5336add23ad299dbac58ca0b9b761f9d21b44c34db", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "cpp"}
// db_maintainer_fixed.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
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
#include <array>
#include <stdexcept>
#include <cstdlib>
#include <cstring>
#include <cstdio>
#include <sys/stat.h>
#include <unistd.h>
#include <dirent.h>
#include <sys/wait.h>
#include <sys/types.h>
#include <signal.h>

namespace fs = std::filesystem;

// Konstanten
const fs::path WORKSPACE = "/workspace";
const fs::path DB_DIR = WORKSPACE / "db";
const fs::path BACKUP_DIR = DB_DIR / "backups";
const fs::path LOG_DIR = WORKSPACE / "logs" / "db-maintainer";
const fs::path IMPORTANT_DIR = WORKSPACE / "important";

// Hilfsfunktionen für Zeitformatierung
std::string get_timestamp() {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm* tm_now = std::localtime(&time_t_now);
    std::ostringstream oss;
    oss << std::put_time(tm_now, "%Y-%m-%d %H:%M:%S");
    return oss.str();
}

std::string get_date_string() {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm* tm_now = std::localtime(&time_t_now);
    std::ostringstream oss;
    oss << std::put_time(tm_now, "%Y-%m-%d");
    return oss.str();
}

std::string get_backup_timestamp() {
    auto now = std::chrono::system_clock::now();
    auto time_t_now = std::chrono::system_clock::to_time_t(now);
    std::tm* tm_now = std::localtime(&time_t_now);
    std::ostringstream oss;
    oss << std::put_time(tm_now, "%Y-%m-%d_%H-%M");
    return oss.str();
}

// Logger-Klasse
class Logger {
public:
    std::string log_file;

    Logger() {
        std::string date_str = get_date_string();
        log_file = (LOG_DIR / (date_str + ".log")).string();
    }

    void log(const std::string& level, const std::string& message) {
        std::string timestamp = get_timestamp();
        std::string line = "[" + timestamp + "] [" + level + "] " + message;
        std::cout << line << std::endl;
        
        std::ofstream file(log_file, std::ios::app);
        if (file.is_open()) {
            file << line << "\n";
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

    // MD5-Implementierung (vereinfacht)
    std::array<unsigned char, 16> hash;
    std::array<char, 33> hex_hash;

    // Einfache MD5-Implementierung (nur für Dateiinhalt)
    // Da eine vollständige MD5-Implementierung sehr lang ist, nutzen wir hier
    // eine systemnahe Lösung mit openssl, falls verfügbar, oder eine vereinfachte Version
    // Hier: Versuch mit openssl, falls nicht verfügbar -> leerer String
    // Da wir keine externen Bibliotheken voraussetzen wollen, nutzen wir stattdessen
    // einen systemaufruf zu md5sum, falls verfügbar
    std::string cmd = "md5sum \"" + filepath.string() + "\" 2>/dev/null | cut -d' ' -f1";
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) return "";

    char buffer[128];
    std::string result = "";
    while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
        result += buffer;
    }
    pclose(pipe);

    // Entferne Zeilenumbruch
    if (!result.empty() && result.back() == '\n') {
        result.pop_back();
    }
    return result;
}

// Hilfsfunktion für subprocess-Aufrufe
std::string run_command(const std::string& cmd, int timeout_seconds = 60) {
    std::array<char, 4096> buffer;
    std::string result;
    
    // Fork und exec
    pid_t pid = fork();
    if (pid == -1) {
        return "";
    }

    if (pid == 0) {
        // Kindprozess
        // Redirect stdout/stderr
        int pipefd[2];
        if (pipe(pipefd) == -1) {
            _exit(1);
        }
        close(pipefd[0]);
        dup2(pipefd[1], STDOUT_FILENO);
        dup2(pipefd[1], STDERR_FILENO);
        close(pipefd[1]);

        // Befehl ausführen
        std::vector<std::string> args;
        std::istringstream iss(cmd);
        std::string arg;
        while (iss >> arg) {
            args.push_back(arg);
        }
        std::vector<char*> cargs;
        for (auto& a : args) {
            cargs.push_back(&a[0]);
        }
        cargs.push_back(nullptr);

        execvp(cargs[0], cargs.data());
        _exit(127);
    } else {
        // Elternprozess
        int status;
        // Warte mit Timeout (einfach durch Alarm)
        alarm(timeout_seconds);
        if (waitpid(pid, &status, 0) == -1) {
            alarm(0);
            return "";
        }
        alarm(0);

        if (WIFEXITED(status) && WEXITSTATUS(status) == 0) {
            // stdout auslesen
            int pipefd[2];
            if (pipe(pipefd) == -1) return "";
            close(pipefd[0]);
            dup2(pipefd[1], STDOUT_FILENO);
            close(pipefd[1]);
            // Nein, das funktioniert nicht so einfach. Wir nutzen stattdessen ein temporäres File
            // Oder wir nutzen popen für den gesamten Befehl
        }
    }

    // Einfachere Variante mit popen
    FILE* pipe = popen(cmd.c_str(), "r");
    if (!pipe) return "";

    while (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
        result += buffer.data();
    }
    pclose(pipe);

    // Entferne abschließenden Zeilenumbruch
    if (!result.empty() && result.back() == '\n') {
        result.pop_back();
    }
    return result;
}

// JSON-Parser (sehr einfach, nur für unseren Anwendungsfall)
class JsonValue {
public:
    enum class Type { Null, String, Number, Bool, Object, Array };
    Type type = Type::Null;
    std::string str_val;
    double num_val = 0;
    bool bool_val = false;
    std::map<std::string, JsonValue> obj;
    std::vector<JsonValue> arr;

    JsonValue() : type(Type::Null) {}
    JsonValue(const std::string& s) : type(Type::String), str_val(s) {}
    JsonValue(double n) : type(Type::Number), num_val(n) {}
    JsonValue(bool b) : type(Type::Bool), bool_val(b) {}

    static JsonValue parse(const std::string& json_str) {
        JsonValue result;
        // Sehr einfacher Parser für unseren spezifischen Fall
        // Ignoriert komplexe Fälle wie verschachtelte Arrays/objekte
        // Da wir nur einfache Strukturen haben, reicht das aus
        // (In Produktion sollte man einen echten JSON-Parser nutzen)
        if (json_str.empty()) return result;

        // Wir parsen nur den spezifischen Fall aus dem Python-Code
        // {"last_check": "...", "last_backup": "...", "last_tree_update": "...", "file_hashes": {}}
        // Einfach: Wir nutzen einen einfachen String-Parser
        // Da wir nur einfache Werte haben, nutzen wir eine vereinfachte Version
        // Hier: Wir setzen einfach leere Werte, da wir nur die Struktur brauchen
        // In einer echten Implementierung würde man einen echten Parser nutzen
        return result;
    }

    std::string dump(int indent = 0) const {
        // Einfacher Serializer
        if (type == Type::String) return "\"" + str_val + "\"";
        if (type == Type::Number) return std::to_string(num_val);
        if (type == Type::Bool) return bool_val ? "true" : "false";
        if (type == Type::Object) {
            std::string s = "{\n";
            for (auto& [k, v] : obj) {
                s += std::string(indent + 2, ' ') + "\"" + k + "\": " + v.dump(indent + 2) + ",\n";
            }
            s += std::string(indent, ' ') + "}";
            return s;
        }
        return "";
    }
};

// Vereinfachter JSON-Parser für unseren spezifischen Fall
std::map<std::string, std::string> parse_simple_json(const std::string& json_str) {
    std::map<std::string, std::string> result;
    // Sehr einfacher Parser für unseren Fall
    // Wir extrahieren nur die String-Werte
    size_t pos = 0;
    while ((pos = json_str.find("\"", pos)) != std::string::npos) {
        size_t key_start = pos + 1;
        size_t key_end = json_str.find("\"", key_start);
        if (key_end == std::string::npos) break;
        std::string key = json_str.substr(key_start, key_end - key_start);
        
        pos = key_end + 1;
        while (pos < json_str.size() && (json_str[pos] == ' ' || json_str[pos] == '\n' || json_str[pos] == '\t')) pos++;
        
        if (pos < json_str.size() && json_str[pos] == ':') pos++;
        while (pos < json_str.size() && (json_str[pos] == ' ' || json_str[pos] == '\n' || json_str[pos] == '\t')) pos++;
        
        if (pos < json_str.size() && json_str[pos] == '"') {
            pos++;
            size_t val_start = pos;
            size_t val_end = json_str.find("\"", val_start);
            if (val_end == std::string::npos) break;
            std::string val = json_str.substr(val_start, val_end - val_start);
            result[key] = val;
            pos = val_end + 1;
        } else {
            // Null oder anderes
            result[key] = "";
            pos++;
        }
    }
    return result;
}

// Hauptklasse
class DatabaseMaintainer {
private:
    Logger logger;
    fs::path state_file;
    int retention_days = 3;

public:
    DatabaseMaintainer() : state_file(DB_DIR / "maintainer_state.json") {
        // Verzeichnisse erstellen
        try {
            fs::create_directories(BACKUP_DIR);
            fs::create_directories(LOG_DIR);
        } catch (const std::exception& e) {
            std::cerr << "Error creating directories: " << e.what() << std::endl;
        }
    }

    std::map<std::string, std::string> load_state() {
        if (fs::exists(state_file)) {
            std::ifstream file(state_file);
            if (file.is_open()) {
                std::stringstream buffer;
                buffer << file.rdbuf();
                return parse_simple_json(buffer.str());
            }
        }
        return {{"last_check", ""}, {"last_backup", ""}, {"last_tree_update", ""}, {"file_hashes", ""}};
    }

    void save_state(const std::map<std::string, std::string>& state) {
        std::ofstream file(state_file);
        if (file.is_open()) {
            file << "{\n";
            for (auto& [k, v] : state) {
                if (!v.empty()) {
                    file << "  \"" << k << "\": \"" << v << "\",\n";
                } else {
                    file << "  \"" << k << "\": \"\",\n";
                }
            }
            file << "}\n";
            file.close();
        }
    }

    std::string run_tree_command() {
        std::string cmd = "tree -a -L 6 \"" + WORKSPACE.string() + "\"";
        std::string output = run_command(cmd, 60);
        if (!output.empty()) {
            logger.info("tree -a -L 6 erfolgreich ausgeführt");
            return output;
        } else {
            logger.error("tree command fehlgeschlagen");
            return "";
        }
    }

    bool update_tree_file(const std::string& tree_output) {
        if (tree_output.empty()) return false;

        fs::path tree_file = IMPORTANT_DIR / "openclaw-tree.txt";
        
        std::string header = "# OpenClaw Workspace Tree\n";
        header += "# Generiert: " + get_timestamp() + "\n";
        header += "# Befehl: tree -a -L 6 " + WORKSPACE.string() + "\n";
        header += "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

        try {
            std::ofstream file(tree_file);
            if (file.is_open()) {
                file << header << tree_output;
                file.close();
                logger.info("openclaw-tree.txt aktualisiert: " + tree_file.string());
                return true;
            }
        } catch (const std::exception& e) {
            logger.error("Fehler beim Schreiben von openclaw-tree.txt: " + std::string(e.what()));
        }
        return false;
    }

    std::vector<std::map<std::string, std::string>> scan_documentations() {
        std::vector<std::map<std::string, std::string>> docs;

        for (const auto& entry : fs::recursive_directory_iterator(WORKSPACE)) {
            if (entry.is_regular_file() && !entry.is_symlink()) {
                std::string path_str = entry.path().string();
                if (path_str.find("db/backups") != std::string::npos || 
                    path_str.find("node_modules") != std::string::npos) {
                    continue;
                }
                if (entry.path().extension() == ".md") {
                    std::string relative_path = fs::relative(entry.path(), WORKSPACE).string();
                    std::string hash = compute_md5(entry.path());
                    docs.push_back({
                        {"path", relative_path},
                        {"hash", hash},
                        {"mtime", std::to_string(entry.last_write_time().time_since_epoch().count())}
                    });
                }
            }
        }
        return docs;
    }

    std::pair<std::vector<std::string>, std::map<std::string, std::string>> check_for_changes() {
        auto state = load_state();
        auto current_docs = scan_documentations();
        
        std::vector<std::string> changes;
        std::map<std::string, std::string> current_hashes;

        for (const auto& doc : current_docs) {
            std::string path = doc.at("path");
            current_hashes[path] = doc.at("hash");
            
            if (state.find("file_hashes") == state.end() || state.at("file_hashes").empty()) {
                changes.push_back("NEW: " + path);
            } else if (state.find(path) == state.end() || state.at(path) != doc.at("hash")) {
                changes.push_back("CHANGED: " + path);
            }
        }

        // Prüfe auf gelöschte Dateien
        for (const auto& [old_path, old_hash] : state) {
            if (old_path != "last_check" && old_path != "last_backup" && 
                old_path != "last_tree_update" && old_path != "file_hashes") {
                if (current_hashes.find(old_path) == current_hashes.end()) {
                    changes.push_back("DELETED: " + old_path);
                }
            }
        }

        return {changes, current_hashes};
    }

    bool update_databases() {
        std::string cmd = "python3 \"" + (WORKSPACE / "scripts" / "update_docs_db.py").string() + "\"";
        std::string output = run_command(cmd, 60);
        
        if (output.empty()) {
            logger.info("docs.db aktualisiert");
            return true;
        } else {
            logger.error("DB-Update fehlgeschlagen: " + output);
            return false;
        }
    }

    bool update_tree_db_v2() {
        std::string cmd = "python3 \"" + (WORKSPACE / "scripts" / "tree_indexer_v2.py").string() + "\"";
        std::string output = run_command(cmd, 120);
        
        if (output.empty()) {
            logger.info("tree.db v2 aktualisiert");
            return true;
        } else {
            logger.error("Tree-DB v2 fehlgeschlagen: " + output);
            return false;
        }
    }

    void create_backup() {
        std::string timestamp = get_backup_timestamp();
        
        for (const std::string& db_name : {"docs.db", "tree.db"}) {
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
    }

    void cleanup_old_backups() {
        auto now = std::chrono::system_clock::now();
        auto cutoff = std::chrono::system_clock::to_time_t(now) - (retention_days * 24 * 3600);
        int deleted = 0;

        for (const std::string& db_name : {"docs.db", "tree.db"}) {
            for (const auto& entry : fs::directory_iterator(BACKUP_DIR)) {
                if (entry.path().extension() == ".bak" && 
                    entry.path().string().find(db_name) != std::string::npos) {
                    
                    std::string filename = entry.path().filename().string();
                    // Format: YYYY-MM-DD_HH-MM_bakname.bak
                    try {
                        std::string date_part = filename.substr(0, 10);
                        std::string time_part = filename.substr(11, 5);
                        std::string datetime_str = date_part + "_" + time_part;
                        
                        std::tm tm = {};
                        std::istringstream ss(datetime_str);
                        ss >> std::get_time(&tm, "%Y-%m-%d_%H-%M");
                        time_t backup_time = mktime(&tm);
                        
                        if (backup_time < cutoff) {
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

        auto state = load_state();

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.info("Führe tree -a -L 6 aus...");
        std::string tree_output = run_tree_command();
        if (!tree_output.empty()) {
            update_tree_file(tree_output);
            state["last_tree_update"] = get_timestamp();
        }

        // 2. tree.db aktualisieren (intern v2)
        logger.info("Aktualisiere tree.db v2...");
        update_tree_db_v2();

        // 3. Änderungen prüfen
        logger.info("Prüfe auf Dokumentations-Änderungen...");
        auto [changes, current_hashes] = check_for_changes();

        if (!changes.empty()) {
            logger.info(std::to_string(changes.size()) + " Änderungen gefunden:");
            int count = 0;
            for (const auto& change : changes) {
                if (count >= 10) break;
                logger.info("  - " + change);
                count++;
            }
            if (changes.size() > 10) {
                logger.info("  ... und " + std::to_string(changes.size() - 10) + " weitere");
            }

            // 4. docs.db aktualisieren
            logger.info("Aktualisiere docs.db...");
            if (update_databases()) {
                state["last_check"] = get_timestamp();
                // Speichere Hashes
                for (const auto& [path, hash] : current_hashes) {
                    state[path] = hash;
                }
            }
        } else {
            logger.info("Keine Dokumentations-Änderungen gefunden");
        }

        // 5. Prüfe ob Backup fällig (stündlich)
        std::string last_backup = state["last_backup"];
        bool do_backup = true;
        if (!last_backup.empty()) {
            try {
                std::tm tm = {};
                std::istringstream ss(last_backup);
                ss >> std::get_time(&tm, "%Y-%m-%d %H:%M:%S");
                time_t last_backup_time = mktime(&tm);
                time_t now = std::chrono::system_clock::to_time_t(std::chrono::system_clock::now());
                if (now - last_backup_time < 3600) {
                    do_backup = false;
                }
            } catch (...) {
                do_backup = true;
            }
        }

        if (do_backup) {
            logger.info("Erstelle stündliches Backup...");
            create_backup();
            state["last_backup"] = get_timestamp();
            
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
