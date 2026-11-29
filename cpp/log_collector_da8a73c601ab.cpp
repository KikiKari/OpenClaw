// abstraction-provenance: {"artifact_sha256": "717616e095ea035ab8aaa358b5d15594c04bf7843ef24e003a6c3f858fb71a08", "source_sha256": "5081f9f0745ca8b2223c2de657aa97d48e58ccf61c24467e46c9d562803e34a6", "target_language": "cpp"}
// log_collector.py — portiert nach cpp
// Quelle: python, OpenClaw@gateway1:skills/log-collector/scripts/log_collector.py
// auch in: OpenClaw@gateway2:skills/log-collector/scripts/log_collector.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <memory>
#include <chrono>
#include <filesystem>
#include <sqlite3.h>
#include <cstdlib>
#include <cstdio>
#include <stdexcept>
#include <sstream>
#include <iomanip>
#include <thread>
#include <future>

namespace fs = std::filesystem;

const fs::path WORKSPACE = "/home/openclaw/.openclaw/workspace";
const fs::path DB_PATH = WORKSPACE / "db" / "logs.db";
const fs::path LOG_DIR = WORKSPACE / "logs" / "log-collector";

struct Node {
    std::string node_id;
    std::string vpn_ip;
    std::string tailscale_ip;
    std::string wireguard_ip;
};

struct LogEntry {
    std::string command;
    std::string output;
    std::string timestamp;
};

class Logger {
private:
    fs::path log_file;

    std::string get_timestamp() {
        auto now = std::chrono::system_clock::now();
        auto time_t = std::chrono::system_clock::to_time_t(now);
        auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
            now.time_since_epoch()) % 1000;

        std::stringstream ss;
        ss << std::put_time(std::localtime(&time_t), "%Y-%m-%dT%H:%M:%S");
        ss << '.' << std::setfill('0') << std::setw(3) << ms.count();
        return ss.str();
    }

public:
    Logger() {
        fs::create_directories(LOG_DIR);
        auto today = get_timestamp().substr(0, 10);
        log_file = LOG_DIR / (today + ".log");
    }

    void log(const std::string& level, const std::string& msg) {
        std::string line = "[" + get_timestamp() + "] [" + level + "] " + msg;
        std::cout << line << std::endl;
        
        std::ofstream file(log_file, std::ios::app);
        if (file.is_open()) {
            file << line << std::endl;
        }
    }

    void info(const std::string& msg) { log("INFO", msg); }
    void error(const std::string& msg) { log("ERROR", msg); }
};

class LogCollector {
private:
    std::unique_ptr<Logger> logger;
    sqlite3* conn;

    static int callback(void* data, int argc, char** argv, char** azColName) {
        // Dummy callback for SQL execution
        return 0;
    }

    void _init_schema() {
        sqlite3_stmt* stmt;
        const char* sql_check = "SELECT name FROM sqlite_master WHERE type='table'";
        int rc = sqlite3_prepare_v2(conn, sql_check, -1, &stmt, NULL);
        
        if (rc == SQLITE_OK) {
            rc = sqlite3_step(stmt);
            bool has_tables = (rc == SQLITE_ROW);
            sqlite3_finalize(stmt);
            
            if (!has_tables) {
                fs::path schema_path = WORKSPACE / "db" / "logs.db.schema.sql";
                if (fs::exists(schema_path)) {
                    std::ifstream schema_file(schema_path);
                    std::stringstream buffer;
                    buffer << schema_file.rdbuf();
                    std::string schema_sql = buffer.str();
                    
                    char* errMsg = nullptr;
                    rc = sqlite3_exec(conn, schema_sql.c_str(), callback, 0, &errMsg);
                    if (rc != SQLITE_OK) {
                        logger->error("Fehler beim Initialisieren des Schemas: " + std::string(errMsg));
                        sqlite3_free(errMsg);
                    }
                }
            }
        }
    }

    std::vector<Node> get_nodes() {
        std::vector<Node> nodes;
        sqlite3_stmt* stmt;
        const char* sql = "SELECT node_id, vpn_ip, tailscale_ip, wireguard_ip FROM nodes";
        
        int rc = sqlite3_prepare_v2(conn, sql, -1, &stmt, NULL);
        if (rc != SQLITE_OK) {
            logger->error("Fehler beim Abfragen der Nodes: " + std::string(sqlite3_errmsg(conn)));
            return nodes;
        }
        
        while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
            Node node;
            node.node_id = reinterpret_cast<const char*>(sqlite3_column_text(stmt, 0));
            node.vpn_ip = reinterpret_cast<const char*>(sqlite3_column_text(stmt, 1));
            node.tailscale_ip = reinterpret_cast<const char*>(sqlite3_column_text(stmt, 2));
            node.wireguard_ip = reinterpret_cast<const char*>(sqlite3_column_text(stmt, 3));
            nodes.push_back(node);
        }
        
        sqlite3_finalize(stmt);
        return nodes;
    }

    bool check_vpn(const std::string& ip) {
        std::string cmd = "ping -c 1 -W 3 " + ip + " >/dev/null 2>&1";
        int result = std::system(cmd.c_str());
        return WEXITSTATUS(result) == 0;
    }

    std::string execute_command(const std::string& cmd, int timeout_seconds = 30) {
        std::array<char, 128> buffer;
        std::string result;
        FILE* pipe = popen(cmd.c_str(), "r");
        
        if (!pipe) {
            throw std::runtime_error("popen() failed!");
        }
        
        auto start = std::chrono::steady_clock::now();
        while (true) {
            if (fgets(buffer.data(), buffer.size(), pipe) != nullptr) {
                result += buffer.data();
            } else {
                break;
            }
            
            auto now = std::chrono::steady_clock::now();
            auto elapsed = std::chrono::duration_cast<std::chrono::seconds>(now - start).count();
            if (elapsed >= timeout_seconds) {
                pclose(pipe);
                throw std::runtime_error("Command timeout");
            }
        }
        
        int return_code = pclose(pipe);
        if (return_code != 0) {
            throw std::runtime_error("Command failed with code: " + std::to_string(return_code));
        }
        
        return result;
    }

    void _log_ssh_connection(const std::string& node_id, const std::string& conn_type, 
                            bool success, const std::string& error) {
        const char* sql = "INSERT INTO ssh_connections (node_id, connection_type, success, error_message) "
                         "VALUES (?, ?, ?, ?)";
        sqlite3_stmt* stmt;
        int rc = sqlite3_prepare_v2(conn, sql, -1, &stmt, NULL);
        
        if (rc == SQLITE_OK) {
            sqlite3_bind_text(stmt, 1, node_id.c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 2, conn_type.c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_int(stmt, 3, success ? 1 : 0);
            sqlite3_bind_text(stmt, 4, error.c_str(), -1, SQLITE_STATIC);
            
            sqlite3_step(stmt);
            sqlite3_finalize(stmt);
        }
    }

    void _insert_logs(const std::string& node_id, const std::vector<LogEntry>& logs) {
        const char* sql = "INSERT INTO logs (node_id, log_type, source, content, severity, "
                         "collected_by, collection_method, retention_until) "
                         "VALUES (?, 'system', ?, ?, 'info', ?, 'ssh', datetime('now', '+30 days'))";
        sqlite3_stmt* stmt;
        int rc = sqlite3_prepare_v2(conn, sql, -1, &stmt, NULL);
        
        if (rc != SQLITE_OK) {
            logger->error("Fehler beim Vorbereiten des INSERT-Statements");
            return;
        }
        
        for (const auto& log_entry : logs) {
            std::string source = log_entry.command.substr(0, 50);
            std::string content = log_entry.output.substr(0, 10000);
            
            sqlite3_bind_text(stmt, 1, node_id.c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 2, source.c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 3, content.c_str(), -1, SQLITE_STATIC);
            sqlite3_bind_text(stmt, 4, "node1", -1, SQLITE_STATIC);
            
            sqlite3_step(stmt);
            sqlite3_reset(stmt);
        }
        
        sqlite3_finalize(stmt);
        logger->info(node_id + ": " + std::to_string(logs.size()) + " Log-Einträge gespeichert");
    }

    int cleanup_retention() {
        const char* sql = "DELETE FROM logs WHERE retention_until < datetime('now')";
        char* errMsg = nullptr;
        int rc = sqlite3_exec(conn, sql, callback, 0, &errMsg);
        
        if (rc != SQLITE_OK) {
            logger->error("Fehler beim Retention-Cleanup: " + std::string(errMsg));
            sqlite3_free(errMsg);
            return 0;
        }
        
        int deleted = sqlite3_changes(conn);
        logger->info("Retention-Cleanup: " + std::to_string(deleted) + " alte Logs gelöscht");
        return deleted;
    }

public:
    LogCollector() : conn(nullptr) {
        logger = std::make_unique<Logger>();
    }

    ~LogCollector() {
        if (conn) {
            sqlite3_close(conn);
        }
    }

    void connect_db() {
        int rc = sqlite3_open(DB_PATH.c_str(), &conn);
        if (rc) {
            logger->error("Kann Datenbank nicht öffnen: " + std::string(sqlite3_errmsg(conn)));
            sqlite3_close(conn);
            conn = nullptr;
            return;
        }
        
        _init_schema();
    }

    int ssh_connect_and_collect(const Node& node) {
        std::string node_id = node.node_id;
        std::string vpn_ip = node.vpn_ip.empty() ? 
                            (node.tailscale_ip.empty() ? node.wireguard_ip : node.tailscale_ip) : 
                            node.vpn_ip;
        
        if (vpn_ip.empty()) {
            logger->error(node_id + ": Keine VPN-IP konfiguriert");
            return -1;
        }
        
        // 1. VPN-Check
        logger->info(node_id + ": Prüfe VPN " + vpn_ip + "...");
        if (!check_vpn(vpn_ip)) {
            logger->error(node_id + ": VPN nicht erreichbar");
            _log_ssh_connection(node_id, "tailscale", false, "VPN unreachable");
            return -1;
        }
        
        // 2. SSH-Verbindung
        logger->info(node_id + ": Verbinde via SSH...");
        try {
            std::vector<std::string> log_commands = {
                "journalctl -n 500 --no-pager",
                "tail -n 200 /var/log/syslog 2>/dev/null || echo 'no syslog'",
                "tail -n 200 ~/.openclaw/logs/*.log 2>/dev/null || echo 'no openclaw logs'"
            };
            
            std::vector<LogEntry> logs_collected;
            for (const auto& cmd : log_commands) {
                try {
                    std::string full_cmd = "ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=no openclaw@" + 
                                         vpn_ip + " '" + cmd + "'";
                    std::string output = execute_command(full_cmd, 30);
                    
                    LogEntry entry;
                    entry.command = cmd;
                    entry.output = output;
                    entry.timestamp = ""; // In C++ wird das Timestamp-Feld nicht verwendet
                    logs_collected.push_back(entry);
                } catch (const std::exception& e) {
                    logger->error(node_id + ": Fehler bei Befehl '" + cmd + "': " + e.what());
                }
            }
            
            // Erfolg loggen
            _log_ssh_connection(node_id, "ssh", true, "");
            
            // In DB speichern
            _insert_logs(node_id, logs_collected);
            
            return static_cast<int>(logs_collected.size());
            
        } catch (const std::exception& e) {
            logger->error(node_id + ": SSH Fehler: " + e.what());
            _log_ssh_connection(node_id, "ssh", false, e.what());
            return -1;
        }
    }

    void run_collection_cycle() {
        logger->info("============================================================");
        logger->info("LOG COLLECTOR CYCLE START");
        logger->info("============================================================");
        
        connect_db();
        
        // 1. Nodes holen
        auto nodes = get_nodes();
        logger->info("Gefunden: " + std::to_string(nodes.size()) + " Nodes");
        
        // 2. Collection-Run starten
        const char* insert_run_sql = "INSERT INTO collection_runs (started_at, nodes_total) "
                                    "VALUES (datetime('now'), ?)";
        sqlite3_stmt* stmt;
        int rc = sqlite3_prepare_v2(conn, insert_run_sql, -1, &stmt, NULL);
        if (rc == SQLITE_OK) {
            sqlite3_bind_int(stmt, 1, static_cast<int>(nodes.size()));
            sqlite3_step(stmt);
            sqlite3_finalize(stmt);
        }
        
        // 3. Für jeden Node sammeln
        int success_count = 0;
        int failed_count = 0;
        int total_logs = 0;
        
        for (const auto& node : nodes) {
            if (node.node_id == "node1") {
                // Lokale Logs (Gateway selbst)
                logger->info("node1: Lokale Collection (Gateway)");
                success_count++;
            } else {
                // Remote-Node abfragen
                int result = ssh_connect_and_collect(node);
                if (result >= 0) {
                    success_count++;
                    total_logs += result;
                } else {
                    failed_count++;
                }
            }
        }
        
        // 4. Run abschließen
        const char* update_run_sql = "UPDATE collection_runs SET "
                                   "finished_at = datetime('now'), "
                                   "nodes_success = ?, "
                                   "nodes_failed = ?, "
                                   "logs_collected = ? "
                                   "WHERE run_id = (SELECT last_insert_rowid())";
        rc = sqlite3_prepare_v2(conn, update_run_sql, -1, &stmt, NULL);
        if (rc == SQLITE_OK) {
            sqlite3_bind_int(stmt, 1, success_count);
            sqlite3_bind_int(stmt, 2, failed_count);
            sqlite3_bind_int(stmt, 3, total_logs);
            sqlite3_step(stmt);
            sqlite3_finalize(stmt);
        }
        
        // 5. Retention-Cleanup
        logger->info("Retention-Cleanup (30 Tage)...");
        cleanup_retention();
        
        logger->info("============================================================");
        logger->info("SUMMARY: " + std::to_string(success_count) + " OK, " + 
                    std::to_string(failed_count) + " Failed, " + 
                    std::to_string(total_logs) + " Logs");
        logger->info("============================================================");
    }
};

void main_function() {
    std::cout << "============================================================" << std::endl;
    std::cout << "LOG COLLECTOR" << std::endl;
    std::cout << "============================================================" << std::endl;
    
    try {
        LogCollector collector;
        collector.run_collection_cycle();
    } catch (const std::exception& e) {
        std::cerr << "CRITICAL ERROR: " << e.what() << std::endl;
        exit(1);
    }
}

int main() {
    main_function();
    return 0;
}
