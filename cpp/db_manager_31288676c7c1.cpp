// abstraction-provenance: {"artifact_sha256": "e23c61b7fb226dfbe44b00ce46f8a4753c4355803420fc8a6067eba1fbf1be06", "source_sha256": "62685d1bad45f2dffb79d4424a8a668a222d4008e157a9d6b51a3e2a1d1d204d", "target_language": "cpp"}
// db_manager.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:scripts/db_manager.py
// auch in: OpenClaw@gateway2:scripts/db_manager.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <map>
#include <set>
#include <fstream>
#include <sstream>
#include <filesystem>
#include <sqlite3.h>
#include <cstdlib>
#include <ctime>
#include <algorithm>
#include <iomanip>
#include <memory>

namespace fs = std::filesystem;

// ---------------------------------------------------------------------------
// Konfiguration
// ---------------------------------------------------------------------------

const fs::path WORKSPACE = []() {
    const char* env = std::getenv("OPENCLAW_WORKSPACE");
    return env ? fs::path(env) : fs::path("/home/openclaw/.openclaw/workspace");
}();
const fs::path DB_DIR = WORKSPACE / "db";

const std::set<std::string> DOCS_EXPORT_TABLES = {"documents", "categories", "symlinks", "skills"};
const std::set<std::string> TREE_EXPORT_TABLES = {"tree_entries", "tree_scans"};

// ---------------------------------------------------------------------------
// Logger (vereinfacht)
// ---------------------------------------------------------------------------

class Logger {
public:
    enum Level { INFO, ERROR };
    
    static void log(Level level, const std::string& message) {
        auto now = std::time(nullptr);
        auto tm = *std::localtime(&now);
        std::cout << std::put_time(&tm, "%Y-%m-%d %H:%M:%S") << " | ";
        switch(level) {
            case INFO: std::cout << "INFO    "; break;
            case ERROR: std::cout << "ERROR   "; break;
        }
        std::cout << "| db_manager | " << message << std::endl;
    }
};

#define LOG_INFO(msg) Logger::log(Logger::INFO, msg)
#define LOG_ERROR(msg) Logger::log(Logger::ERROR, msg)

// ---------------------------------------------------------------------------
// Hilfsfunktionen
// ---------------------------------------------------------------------------

std::string currentTime() {
    auto now = std::time(nullptr);
    auto tm = *std::localtime(&now);
    std::ostringstream oss;
    oss << std::put_time(&tm, "%Y-%m-%d %H:%M:%S");
    return oss.str();
}

// ---------------------------------------------------------------------------
// SQLite Exception
// ---------------------------------------------------------------------------

class SQLiteException : public std::exception {
private:
    std::string msg;
public:
    SQLiteException(const std::string& message) : msg(message) {}
    const char* what() const noexcept override { return msg.c_str(); }
};

// ---------------------------------------------------------------------------
// DocsDatabase
// ---------------------------------------------------------------------------

class DocsDatabase {
private:
    fs::path db_path;

    struct SQLiteConnection {
        sqlite3* conn;
        SQLiteConnection(const fs::path& path) {
            int rc = sqlite3_open(path.string().c_str(), &conn);
            if (rc != SQLITE_OK) {
                throw SQLiteException("Cannot open database: " + std::string(sqlite3_errmsg(conn)));
            }
            sqlite3_exec(conn, "PRAGMA foreign_keys = ON;", nullptr, nullptr, nullptr);
        }
        ~SQLiteConnection() {
            if (conn) sqlite3_close(conn);
        }
    };

public:
    DocsDatabase() : db_path(DB_DIR / "docs.db") {}

    void init_schema() {
        auto db = std::make_unique<SQLiteConnection>(db_path);

        const char* sql = R"(
            CREATE TABLE IF NOT EXISTS documents (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    NOT NULL,
                path        TEXT    NOT NULL,
                category    TEXT,
                description TEXT,
                type        TEXT    CHECK(type IN ('config', 'doc', 'guide', 'script', 'symlink')),
                has_symlink BOOLEAN DEFAULT FALSE,
                symlink_path TEXT,
                last_update TEXT,
                created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            );
            
            CREATE TABLE IF NOT EXISTS categories (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    UNIQUE NOT NULL,
                description TEXT,
                priority    INTEGER DEFAULT 0
            );
            
            CREATE TABLE IF NOT EXISTS symlinks (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    NOT NULL,
                target      TEXT    NOT NULL,
                source_path TEXT    NOT NULL,
                description TEXT,
                created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            );
            
            CREATE TABLE IF NOT EXISTS skills (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    NOT NULL,
                version     TEXT,
                status      TEXT    CHECK(status IN ('installed', 'local', 'published')),
                description TEXT,
                path        TEXT
            );
        )";

        char* errMsg = nullptr;
        int rc = sqlite3_exec(db->conn, sql, nullptr, nullptr, &errMsg);
        if (rc != SQLITE_OK) {
            std::string error = "SQL error: " + std::string(errMsg);
            sqlite3_free(errMsg);
            throw SQLiteException(error);
        }

        LOG_INFO("docs.db Schema initialisiert: " + db_path.string());
    }

    void populate_from_workspace() {
        auto db = std::make_unique<SQLiteConnection>(db_path);

        std::vector<std::tuple<std::string, std::string, int>> categories = {
            {"main", "Hauptverzeichnis Dateien", 1},
            {"memory", "Memory und Protokolle", 2},
            {"reports", "Berichte und Analysen", 3},
            {"cluster", "Cluster und Infrastruktur", 4},
            {"skills", "Installierte Skills", 5},
            {"websearch", "WebSearch Dokumentationen", 6},
            {"mcp", "MCP Integration", 7},
            {"links", "Symbolische Links", 8}
        };

        std::vector<std::tuple<std::string, std::string, std::string, std::string, std::string, bool, std::string, std::string>> docs = {
            {"AGENTS.md", "/", "main", "Agent-Konfiguration, Memory-Regeln", "config", false, "", "2026-04-11"},
            {"SOUL.md", "/", "main", "Agent-Persönlichkeit und Kernwahrheiten", "config", false, "", "2026-04-11"},
            {"IDENTITY.md", "/", "main", "Agent-Name und Eigenschaften", "config", false, "", "2026-04-11"},
            {"USER.md", "/", "main", "Benutzerinformationen", "config", false, "", "2026-04-11"},
            {"TOOLS.md", "/", "main", "Tool-spezifische Konfigurationen", "config", false, "", "2026-04-18"},
            {"MEMORY.md", "/", "main", "Langzeitspeicher, System-Konfiguration", "config", false, "", "2026-04-11"},
            {"DOCUMENTATION-INDEX.md", "/", "main", "Übersicht aller Dokumentationen", "doc", false, "", "2026-04-18"},
            {"WORKSPACE-INDEX.md", "/", "main", "Symlink zu DOCUMENTATION-INDEX.md", "symlink", true, "DOCUMENTATION-INDEX.md", "2026-04-18"},
            {"WEBSEARCH_README.md", "websearch/", "websearch", "Schnellstart Guide", "guide", true, "websearch/WEBSEARCH_README.md", "2026-04-18"},
            {"WEBSEARCH_MCP_GUIDE.md", "websearch/", "websearch", "Vollständige technische Dokumentation", "guide", true, "websearch/WEBSEARCH_MCP_GUIDE.md", "2026-04-18"},
            {"WEBSEARCH_CONFIG.md", "websearch/", "websearch", "Konfigurations-Referenz", "config", true, "websearch/WEBSEARCH_CONFIG.md", "2026-04-18"},
            {"WEBSEARCH_PRIORITY_CONFIG.md", "websearch/", "websearch", "Provider-Priorität", "config", true, "websearch/WEBSEARCH_PRIORITY_CONFIG.md", "2026-04-18"},
            {"WEBSEARCH_SCRIPTS.md", "websearch/", "websearch", "Automation & Scripting", "script", true, "websearch/WEBSEARCH_SCRIPTS.md", "2026-04-18"},
            {"WEBSEARCH_OPS.md", "websearch/", "websearch", "IT-Operations", "guide", true, "websearch/WEBSEARCH_OPS.md", "2026-04-18"},
            {"MCP_GUIDE.md", "mcp/", "mcp", "Symlink zu websearch/WEBSEARCH_MCP_GUIDE.md", "symlink", false, "websearch/WEBSEARCH_MCP_GUIDE.md", "2026-04-18"}
        };

        std::vector<std::tuple<std::string, std::string, std::string, std::string, std::string>> skills = {
            {"json-utils", "1.0.0", "installed", "JSON parsing and validation", "skills/json-utils/"},
            {"scripting-utils", "1.0.0", "installed", "Multi-language scripting support", "skills/scripting-utils/"},
            {"tiktok-live-mon", "1.0.0", "installed", "TikTok stream monitoring", "skills/tiktok-live-mon/"},
            {"cluster-management", "1.0.0", "installed", "Cluster topology management", "skills/cluster-management/"},
            {"worker-node", "-", "local", "Worker node configuration", "skills/worker-node/"},
            {"resource-manager", "-", "local", "Resource management", "skills/resource-manager/"},
            {"git-publish-agent", "1.0.0", "local", "Git publishing automation", "skills/git-publish-agent/"}
        };

        std::vector<std::tuple<std::string, std::string, std::string, std::string>> symlinks = {
            {"openclaw.env", "/home/openclaw/.config/openclaw/env", "/", "API-Keys Shortcut"},
            {"openclaw.json", "/home/openclaw/.openclaw/openclaw.json", "/", "Konfig Shortcut"},
            {"links/config/openclaw-env", "/home/openclaw/.config/openclaw/env", "links/config/", "API-Keys"},
            {"links/dotfiles/.tavily", "/home/openclaw/.tavily/", "links/dotfiles/", "Tavily Config"},
            {"links/dotfiles/.claude", "/home/openclaw/.claude/", "links/dotfiles/", "Claude Config"},
            {"links/dotfiles/.mcporter", "/home/openclaw/.mcporter/", "links/dotfiles/", "MCPorter Config"},
            {"links/dotfiles/.ssh", "/home/openclaw/.ssh/", "links/dotfiles/", "SSH Keys"}
        };

        sqlite3_stmt* stmt;
        
        // Insert categories
        const char* insert_category_sql = "INSERT OR IGNORE INTO categories (name, description, priority) VALUES (?, ?, ?)";
        sqlite3_prepare_v2(db->conn, insert_category_sql, -1, &stmt, nullptr);
        for (const auto& cat : categories) {
            sqlite3_bind_text(stmt, 1, std::get<0>(cat).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 2, std::get<1>(cat).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_int(stmt, 3, std::get<2>(cat));
            sqlite3_step(stmt);
            sqlite3_reset(stmt);
        }
        sqlite3_finalize(stmt);

        // Insert documents
        const char* insert_doc_sql = R"(
            INSERT OR REPLACE INTO documents 
            (name, path, category, description, type, has_symlink, symlink_path, last_update) 
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        )";
        sqlite3_prepare_v2(db->conn, insert_doc_sql, -1, &stmt, nullptr);
        for (const auto& doc : docs) {
            sqlite3_bind_text(stmt, 1, std::get<0>(doc).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 2, std::get<1>(doc).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 3, std::get<2>(doc).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 4, std::get<3>(doc).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 5, std::get<4>(doc).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_int(stmt, 6, std::get<5>(doc) ? 1 : 0);
            sqlite3_bind_text(stmt, 7, std::get<6>(doc).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 8, std::get<7>(doc).c_str(), -1, SQLITE_STATIC);
            sqlite3_step(stmt);
            sqlite3_reset(stmt);
        }
        sqlite3_finalize(stmt);

        // Insert skills
        const char* insert_skill_sql = "INSERT OR REPLACE INTO skills (name, version, status, description, path) VALUES (?, ?, ?, ?, ?)";
        sqlite3_prepare_v2(db->conn, insert_skill_sql, -1, &stmt, nullptr);
        for (const auto& skill : skills) {
            sqlite3_bind_text(stmt, 1, std::get<0>(skill).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 2, std::get<1>(skill).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 3, std::get<2>(skill).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 4, std::get<3>(skill).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 5, std::get<4>(skill).c_str(), -1, SQLITE_STATIC);
            sqlite3_step(stmt);
            sqlite3_reset(stmt);
        }
        sqlite3_finalize(stmt);

        // Insert symlinks
        const char* insert_symlink_sql = "INSERT OR REPLACE INTO symlinks (name, target, source_path, description) VALUES (?, ?, ?, ?)";
        sqlite3_prepare_v2(db->conn, insert_symlink_sql, -1, &stmt, nullptr);
        for (const auto& link : symlinks) {
            sqlite3_bind_text(stmt, 1, std::get<0>(link).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 2, std::get<1>(link).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 3, std::get<2>(link).c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 4, std::get<3>(link).c_str(), -1, SQLITE_STATIC);
            sqlite3_step(stmt);
            sqlite3_reset(stmt);
        }
        sqlite3_finalize(stmt);

        LOG_INFO("docs.db befüllt: " + std::to_string(docs.size()) + " Dokumente, " + 
                 std::to_string(skills.size()) + " Skills, " + std::to_string(symlinks.size()) + " Symlinks");
    }

    void validate_table_name(const std::string& table, const std::set<std::string>& allowed) {
        if (allowed.find(table) == allowed.end()) {
            std::string msg = "Ungültiger Tabellenname: '" + table + "'. Erlaubt: [";
            for (const auto& t : allowed) msg += "'" + t + "', ";
            if (!allowed.empty()) msg.pop_back(); msg.pop_back();
            msg += "]";
            throw std::invalid_argument(msg);
        }
    }

    fs::path export_csv(const std::string& table) {
        validate_table_name(table, DOCS_EXPORT_TABLES);

        auto db = std::make_unique<SQLiteConnection>(db_path);
        sqlite3_stmt* stmt;

        std::string query = "SELECT * FROM " + table;
        int rc = sqlite3_prepare_v2(db->conn, query.c_str(), -1, &stmt, nullptr);
        if (rc != SQLITE_OK) {
            throw SQLiteException("Failed to prepare statement: " + std::string(sqlite3_errmsg(db->conn)));
        }

        std::vector<std::vector<std::string>> rows;
        std::vector<std::string> column_names;
        int cols = sqlite3_column_count(stmt);

        for (int i = 0; i < cols; ++i) {
            column_names.push_back(sqlite3_column_name(stmt, i));
        }

        while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
            std::vector<std::string> row;
            for (int i = 0; i < cols; ++i) {
                const char* text = (const char*)sqlite3_column_text(stmt, i);
                row.push_back(text ? text : "");
            }
            rows.push_back(row);
        }
        sqlite3_finalize(stmt);

        if (rows.empty()) {
            LOG_INFO("Tabelle '" + table + "' ist leer — kein CSV erzeugt");
            return "";
        }

        fs::path csv_path = WORKSPACE / ("export_" + table + ".csv");
        std::ofstream file(csv_path);
        if (!file.is_open()) {
            throw std::runtime_error("Cannot open file for writing: " + csv_path.string());
        }

        for (size_t i = 0; i < column_names.size(); ++i) {
            file << column_names[i];
            if (i < column_names.size() - 1) file << ",";
        }
        file << "\n";

        for (const auto& row : rows) {
            for (size_t i = 0; i < row.size(); ++i) {
                file << row[i];
                if (i < row.size() - 1) file << ",";
            }
            file << "\n";
        }

        LOG_INFO("CSV exportiert: " + csv_path.string() + " (" + std::to_string(rows.size()) + " Zeilen)");
        return csv_path;
    }

    fs::path export_json(const std::string& table) {
        validate_table_name(table, DOCS_EXPORT_TABLES);

        auto db = std::make_unique<SQLiteConnection>(db_path);
        sqlite3_stmt* stmt;

        std::string query = "SELECT * FROM " + table;
        int rc = sqlite3_prepare_v2(db->conn, query.c_str(), -1, &stmt, nullptr);
        if (rc != SQLITE_OK) {
            throw SQLiteException("Failed to prepare statement: " + std::string(sqlite3_errmsg(db->conn)));
        }

        std::vector<std::map<std::string, std::string>> data;
        std::vector<std::string> column_names;
        int cols = sqlite3_column_count(stmt);

        for (int i = 0; i < cols; ++i) {
            column_names.push_back(sqlite3_column_name(stmt, i));
        }

        while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
            std::map<std::string, std::string> row_map;
            for (int i = 0; i < cols; ++i) {
                const char* text = (const char*)sqlite3_column_text(stmt, i);
                row_map[column_names[i]] = text ? text : "";
            }
            data.push_back(row_map);
        }
        sqlite3_finalize(stmt);

        if (data.empty()) {
            LOG_INFO("Tabelle '" + table + "' ist leer — kein JSON erzeugt");
            return "";
        }

        fs::path json_path = WORKSPACE / ("export_" + table + ".json");
        std::ofstream file(json_path);
        if (!file.is_open()) {
            throw std::runtime_error("Cannot open file for writing: " + json_path.string());
        }

        file << "[\n";
        for (size_t i = 0; i < data.size(); ++i) {
            file << "  {\n";
            size_t j = 0;
            for (const auto& pair : data[i]) {
                file << "    \"" << pair.first << "\": \"" << pair.second << "\"";
                if (++j < data[i].size()) file << ",";
                file << "\n";
            }
            file << "  }";
            if (i < data.size() - 1) file << ",";
            file << "\n";
        }
        file << "]\n";

        LOG_INFO("JSON exportiert: " + json_path.string() + " (" + std::to_string(data.size()) + " Einträge)");
        return json_path;
    }
};

// ---------------------------------------------------------------------------
// TreeDatabase
// ---------------------------------------------------------------------------

class TreeDatabase {
private:
    fs::path db_path;

    struct SQLiteConnection {
        sqlite3* conn;
        SQLiteConnection(const fs::path& path) {
            int rc = sqlite3_open(path.string().c_str(), &conn);
            if (rc != SQLITE_OK) {
                throw SQLiteException("Cannot open database: " + std::string(sqlite3_errmsg(conn)));
            }
            sqlite3_exec(conn, "PRAGMA foreign_keys = ON;", nullptr, nullptr, nullptr);
        }
        ~SQLiteConnection() {
            if (conn) sqlite3_close(conn);
        }
    };

public:
    TreeDatabase() : db_path(DB_DIR / "tree.db") {}

    void init_schema() {
        auto db = std::make_unique<SQLiteConnection>(db_path);

        const char* sql = R"(
            CREATE TABLE IF NOT EXISTS tree_entries (
                id            INTEGER PRIMARY KEY AUTOINCREMENT,
                root_path     TEXT    NOT NULL,
                relative_path TEXT    NOT NULL,
                name          TEXT    NOT NULL,
                type          TEXT    CHECK(type IN ('file', 'directory', 'symlink')),
                depth         INTEGER,
                parent_path   TEXT,
                size          INTEGER,
                created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            );
            
            CREATE TABLE IF NOT EXISTS tree_scans (
                id             INTEGER PRIMARY KEY AUTOINCREMENT,
                root_path      TEXT    NOT NULL,
                max_depth      INTEGER,
                total_files    INTEGER,
                total_dirs     INTEGER,
                total_symlinks INTEGER,
                scanned_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            );
        )";

        char* errMsg = nullptr;
        int rc = sqlite3_exec(db->conn, sql, nullptr, nullptr, &errMsg);
        if (rc != SQLITE_OK) {
            std::string error = "SQL error: " + std::string(errMsg);
            sqlite3_free(errMsg);
            throw SQLiteException(error);
        }

        LOG_INFO("tree.db Schema initialisiert: " + db_path.string());
    }

    void add_entry(
        const std::string& root_path,
        const std::string& relative_path,
        const std::string& name,
        const std::string& entry_type,
        int depth,
        const std::string& parent_path,
        int size = 0
    ) {
        auto db = std::make_unique<SQLiteConnection>(db_path);

        const char* sql = R"(
            INSERT INTO tree_entries
            (root_path, relative_path, name, type, depth, parent_path, size)
            VALUES (?, ?, ?, ?, ?, ?, ?)
        )";

        sqlite3_stmt* stmt;
        sqlite3_prepare_v2(db->conn, sql, -1, &stmt, nullptr);
        sqlite3_bind_text(stmt, 1, root_path.c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_text(stmt, 2, relative_path.c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_text(stmt, 3, name.c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_text(stmt, 4, entry_type.c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_int(stmt, 5, depth);
        sqlite3_bind_text(stmt, 6, parent_path.c_str(), -1, SQLITE_STATIC);
        sqlite3_bind_int(stmt, 7, size);

        int rc = sqlite3_step(stmt);
        if (rc != SQLITE_DONE) {
            std::string error = "SQL error: " + std::string(sqlite3_errmsg(db->conn));
            sqlite3_finalize(stmt);
            throw SQLiteException(error);
        }

        sqlite3_finalize(stmt);
    }

    fs::path export_csv(const std::string& root_path_filter = "") {
        auto db = std::make_unique<SQLiteConnection>(db_path);
        sqlite3_stmt* stmt;

        std::string query;
        if (!root_path_filter.empty()) {
            query = "SELECT * FROM tree_entries WHERE root_path = ?";
        } else {
            query = "SELECT * FROM tree_entries";
        }

        int rc = sqlite3_prepare_v2(db->conn, query.c_str(), -1, &stmt, nullptr);
        if (rc != SQLITE_OK) {
            throw SQLiteException("Failed to prepare statement: " + std::string(sqlite3_errmsg(db->conn)));
        }

        if (!root_path_filter.empty()) {
            sqlite3_bind_text(stmt, 1, root_path_filter.c_str(), -1, SQLITE_STATIC);
        }

        std::vector<std::vector<std::string>> rows;
        std::vector<std::string> column_names;
        int cols = sqlite3_column_count(stmt);

        for (int i = 0; i < cols; ++i) {
            column_names.push_back(sqlite3_column_name(stmt, i));
        }

        while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
            std::vector<std::string> row;
            for (int i = 0; i < cols; ++i) {
                const char* text = (const char*)sqlite3_column_text(stmt, i);
                row.push_back(text ? text : "");
            }
            rows.push_back(row);
        }
        sqlite3_finalize(stmt);

        if (rows.empty()) {
            LOG_INFO("Keine Tree-Einträge vorhanden — kein CSV erzeugt");
            return "";
        }

        std::string suffix = root_path_filter.empty() ? "_all" : "_" + root_path_filter;
        std::replace(suffix.begin(), suffix.end(), '/', '_');
        fs::path csv_path = WORKSPACE / ("export_tree" + suffix + ".csv");
        std::ofstream file(csv_path);
        if (!file.is_open()) {
            throw std::runtime_error("Cannot open file for writing: " + csv_path.string());
        }

        for (size_t i = 0; i < column_names.size(); ++i) {
            file << column_names[i];
            if (i < column_names.size() - 1) file << ",";
        }
        file << "\n";

        for (const auto& row : rows) {
            for (size_t i = 0; i < row.size(); ++i) {
                file << row[i];
                if (i < row.size() - 1) file << ",";
            }
            file << "\n";
        }

        LOG_INFO("Tree-CSV exportiert: " + csv_path.string() + " (" + std::to_string(rows.size()) + " Einträge)");
        return csv_path;
    }
};

// ---------------------------------------------------------------------------
// Hauptprogramm
// ---------------------------------------------------------------------------

void main_function() {
    std::cout << "============================================================\n";
    std::cout << "WORKSPACE DATABASE MANAGER\n";
    std::cout << "============================================================\n";

    try {
        fs::create_directories(DB_DIR);
        LOG_INFO("DB-Verzeichnis: " + DB_DIR.string());
    } catch (const std::exception& e) {
        LOG_ERROR("DB-Verzeichnis konnte nicht erstellt werden: " + std::string(e.what()));
        std::exit(1);
    }

    // docs.db aufbauen
    DocsDatabase docs_db;
    docs_db.init_schema();
    docs_db.populate_from_workspace();

    // Exporte
    std::cout << "\n--- Exporte docs.db ---\n";
    for (const auto& table : {"documents", "skills", "symlinks"}) {
        docs_db.export_csv(table);
    }
    docs_db.export_json("documents");

    // tree.db aufbauen (Daten kommen via tree.py)
    std::cout << "\n--- tree.db Initialisierung ---\n";
    TreeDatabase tree_db;
    tree_db.init_schema();
    LOG_INFO("Tree-Daten werden via tree.py Script befüllt");

    std::cout << "\n============================================================\n";
    std::cout << "DATENBANKEN BEREIT\n";
    std::cout << "============================================================\n";
    std::cout << "\nDatenbanken: " << DB_DIR.string() << "/\n";
    std::cout << "Exporte:     " << WORKSPACE.string() << "/\n";
}

int main() {
    main_function();
    return 0;
}
