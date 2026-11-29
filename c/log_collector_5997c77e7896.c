// abstraction-provenance: {"artifact_sha256": "8df46f3bad107f25df68b2d5067d1ceb094968540aa8be8d3a9a82498627b55b", "source_sha256": "5081f9f0745ca8b2223c2de657aa97d48e58ccf61c24467e46c9d562803e34a6", "target_language": "c"}
// log_collector.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:skills/log-collector/scripts/log_collector.py
// auch in: OpenClaw@gateway2:skills/log-collector/scripts/log_collector.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sqlite3.h>
#include <time.h>
#include <sys/stat.h>
#include <unistd.h>
#include <sys/wait.h>

#define WORKSPACE "/home/openclaw/.openclaw/workspace"
#define DB_PATH WORKSPACE "/db/logs.db"
#define LOG_DIR WORKSPACE "/logs/log-collector"

typedef struct {
    char log_file[256];
} Logger;

typedef struct {
    Logger logger;
    sqlite3* conn;
} LogCollector;

void init_logger(Logger* logger) {
    time_t now = time(NULL);
    struct tm* local = localtime(&now);
    strftime(logger->log_file, sizeof(logger->log_file), "%Y-%m-%d", local);
    
    char full_path[512];
    snprintf(full_path, sizeof(full_path), "%s/%s.log", LOG_DIR, logger->log_file);
    strcpy(logger->log_file, full_path);
}

void log_message(Logger* logger, const char* level, const char* msg) {
    time_t rawtime;
    struct tm* timeinfo;
    char buffer[80];
    
    time(&rawtime);
    timeinfo = localtime(&rawtime);
    strftime(buffer, sizeof(buffer), "%Y-%m-%dT%H:%M:%S", timeinfo);
    
    char line[1024];
    snprintf(line, sizeof(line), "[%s] [%s] %s\n", buffer, level, msg);
    printf("%s", line);
    
    FILE* f = fopen(logger->log_file, "a");
    if (f) {
        fputs(line, f);
        fclose(f);
    }
}

void info(Logger* logger, const char* msg) {
    log_message(logger, "INFO", msg);
}

void error(Logger* logger, const char* msg) {
    log_message(logger, "ERROR", msg);
}

int create_directory(const char* path) {
    char tmp[256];
    char* p = NULL;
    size_t len;
    
    snprintf(tmp, sizeof(tmp), "%s", path);
    len = strlen(tmp);
    if (tmp[len - 1] == '/') tmp[len - 1] = 0;
    for (p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    return mkdir(tmp, 0755);
}

int connect_db(LogCollector* collector) {
    int rc = sqlite3_open(DB_PATH, &collector->conn);
    if (rc != SQLITE_OK) {
        fprintf(stderr, "Cannot open database: %s\n", sqlite3_errmsg(collector->conn));
        sqlite3_close(collector->conn);
        return 1;
    }
    sqlite3_stmt* stmt;
    rc = sqlite3_prepare_v2(collector->conn, "SELECT name FROM sqlite_master WHERE type='table'", -1, &stmt, NULL);
    if (rc == SQLITE_OK) {
        int has_tables = 0;
        while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
            has_tables = 1;
            break;
        }
        sqlite3_finalize(stmt);
        
        if (!has_tables) {
            char schema_path[256];
            snprintf(schema_path, sizeof(schema_path), "%s/db/logs.db.schema.sql", WORKSPACE);
            FILE* f = fopen(schema_path, "r");
            if (f) {
                fseek(f, 0, SEEK_END);
                long fsize = ftell(f);
                fseek(f, 0, SEEK_SET);
                
                char* schema_sql = malloc(fsize + 1);
                fread(schema_sql, 1, fsize, f);
                schema_sql[fsize] = 0;
                fclose(f);
                
                char* errmsg;
                rc = sqlite3_exec(collector->conn, schema_sql, 0, 0, &errmsg);
                if (rc != SQLITE_OK) {
                    fprintf(stderr, "SQL error: %s\n", errmsg);
                    sqlite3_free(errmsg);
                }
                free(schema_sql);
            }
        }
    }
    return 0;
}

int get_nodes_count(sqlite3* conn) {
    sqlite3_stmt* stmt;
    int count = 0;
    int rc = sqlite3_prepare_v2(conn, "SELECT COUNT(*) FROM nodes", -1, &stmt, NULL);
    if (rc == SQLITE_OK && sqlite3_step(stmt) == SQLITE_ROW) {
        count = sqlite3_column_int(stmt, 0);
    }
    sqlite3_finalize(stmt);
    return count;
}

char** get_node_ips(sqlite3* conn, int* count) {
    sqlite3_stmt* stmt;
    int rc = sqlite3_prepare_v2(conn, "SELECT COALESCE(vpn_ip, tailscale_ip, wireguard_ip) FROM nodes WHERE COALESCE(vpn_ip, tailscale_ip, wireguard_ip) IS NOT NULL", -1, &stmt, NULL);
    char** ips = NULL;
    *count = 0;
    
    if (rc == SQLITE_OK) {
        int capacity = 10;
        ips = malloc(capacity * sizeof(char*));
        
        while (sqlite3_step(stmt) == SQLITE_ROW) {
            if (*count >= capacity) {
                capacity *= 2;
                ips = realloc(ips, capacity * sizeof(char*));
            }
            const char* ip = (const char*)sqlite3_column_text(stmt, 0);
            if (ip) {
                ips[*count] = malloc(strlen(ip) + 1);
                strcpy(ips[*count], ip);
                (*count)++;
            }
        }
        sqlite3_finalize(stmt);
    }
    return ips;
}

int ping_host(const char* ip) {
    char command[256];
    snprintf(command, sizeof(command), "ping -c 1 -W 3 %s >/dev/null 2>&1", ip);
    return system(command) == 0;
}

int execute_command(const char* command, char** output) {
    FILE* fp = popen(command, "r");
    if (!fp) return -1;
    
    char buffer[1024];
    size_t total_size = 0;
    size_t alloc_size = 1024;
    *output = malloc(alloc_size);
    (*output)[0] = '\0';
    
    while (fgets(buffer, sizeof(buffer), fp) != NULL) {
        size_t len = strlen(buffer);
        if (total_size + len >= alloc_size) {
            alloc_size *= 2;
            *output = realloc(*output, alloc_size);
        }
        strcat(*output, buffer);
        total_size += len;
    }
    
    int status = pclose(fp);
    return WEXITSTATUS(status);
}

void log_ssh_connection(sqlite3* conn, const char* node_id, const char* conn_type, int success, const char* error_msg) {
    sqlite3_stmt* stmt;
    const char* sql = "INSERT INTO ssh_connections (node_id, connection_type, success, error_message) VALUES (?, ?, ?, ?)";
    int rc = sqlite3_prepare_v2(conn, sql, -1, &stmt, NULL);
    if (rc == SQLITE_OK) {
        sqlite3_bind_text(stmt, 1, node_id, -1, SQLITE_STATIC);
        sqlite3_bind_text(stmt, 2, conn_type, -1, SQLITE_STATIC);
        sqlite3_bind_int(stmt, 3, success);
        sqlite3_bind_text(stmt, 4, error_msg, -1, SQLITE_STATIC);
        sqlite3_step(stmt);
        sqlite3_finalize(stmt);
    }
}

void insert_logs(sqlite3* conn, const char* node_id, const char* command, const char* output, Logger* logger) {
    time_t now = time(NULL);
    struct tm* tm_info = localtime(&now);
    char retention_date[32];
    tm_info->tm_mday += 30;
    mktime(tm_info);
    strftime(retention_date, sizeof(retention_date), "%Y-%m-%d", tm_info);
    
    sqlite3_stmt* stmt;
    const char* sql = "INSERT INTO logs (node_id, log_type, source, content, severity, collected_by, collection_method, retention_until) VALUES (?, 'system', ?, ?, 'info', ?, 'ssh', ?)";
    int rc = sqlite3_prepare_v2(conn, sql, -1, &stmt, NULL);
    if (rc == SQLITE_OK) {
        sqlite3_bind_text(stmt, 1, node_id, -1, SQLITE_STATIC);
        
        char source_cmd[51];
        strncpy(source_cmd, command, 50);
        source_cmd[50] = '\0';
        sqlite3_bind_text(stmt, 2, source_cmd, -1, SQLITE_STATIC);
        
        char content[10001];
        strncpy(content, output, 10000);
        content[10000] = '\0';
        sqlite3_bind_text(stmt, 3, content, -1, SQLITE_STATIC);
        
        sqlite3_bind_text(stmt, 4, "node1", -1, SQLITE_STATIC);
        sqlite3_bind_text(stmt, 5, retention_date, -1, SQLITE_STATIC);
        
        sqlite3_step(stmt);
        sqlite3_finalize(stmt);
    }
}

int collect_from_node(LogCollector* collector, const char* node_id, const char* vpn_ip) {
    if (!vpn_ip) {
        error(&collector->logger, "Keine VPN-IP konfiguriert");
        return 0;
    }
    
    char message[256];
    snprintf(message, sizeof(message), "%s: Prüfe VPN %s...", node_id, vpn_ip);
    info(&collector->logger, message);
    
    if (!ping_host(vpn_ip)) {
        error(&collector->logger, "VPN nicht erreichbar");
        log_ssh_connection(collector->conn, node_id, "tailscale", 0, "VPN unreachable");
        return 0;
    }
    
    info(&collector->logger, "Verbinde via SSH...");
    
    const char* commands[] = {
        "journalctl -n 500 --no-pager",
        "tail -n 200 /var/log/syslog 2>/dev/null || echo 'no syslog'",
        "tail -n 200 ~/.openclaw/logs/*.log 2>/dev/null || echo 'no openclaw logs'",
        NULL
    };
    
    int log_count = 0;
    for (int i = 0; commands[i]; i++) {
        char ssh_cmd[512];
        snprintf(ssh_cmd, sizeof(ssh_cmd), "ssh -o ConnectTimeout=10 -o StrictHostKeyChecking=no openclaw@%s \"%s\"", vpn_ip, commands[i]);
        
        char* output = NULL;
        int result = execute_command(ssh_cmd, &output);
        if (result == 0 && output) {
            insert_logs(collector->conn, node_id, commands[i], output, &collector->logger);
            log_count++;
        }
        if (output) free(output);
    }
    
    log_ssh_connection(collector->conn, node_id, "ssh", 1, NULL);
    snprintf(message, sizeof(message), "%s: %d Log-Einträge gespeichert", node_id, log_count);
    info(&collector->logger, message);
    
    return log_count;
}

int cleanup_retention(sqlite3* conn, Logger* logger) {
    sqlite3_stmt* stmt;
    const char* sql = "DELETE FROM logs WHERE retention_until < date('now')";
    int rc = sqlite3_prepare_v2(conn, sql, -1, &stmt, NULL);
    int deleted = 0;
    if (rc == SQLITE_OK) {
        sqlite3_step(stmt);
        deleted = sqlite3_changes(conn);
        sqlite3_finalize(stmt);
    }
    
    char message[128];
    snprintf(message, sizeof(message), "Retention-Cleanup: %d alte Logs gelöscht", deleted);
    info(logger, message);
    return deleted;
}

void run_collection_cycle(LogCollector* collector) {
    puts("============================================================");
    puts("LOG COLLECTOR CYCLE START");
    puts("============================================================");
    
    connect_db(collector);
    
    int node_count = get_nodes_count(collector->conn);
    char message[128];
    snprintf(message, sizeof(message), "Gefunden: %d Nodes", node_count);
    info(&collector->logger, message);
    
    sqlite3_stmt* stmt;
    const char* sql_insert_run = "INSERT INTO collection_runs (started_at, nodes_total) VALUES (datetime('now'), ?)";
    sqlite3_prepare_v2(collector->conn, sql_insert_run, -1, &stmt, NULL);
    sqlite3_bind_int(stmt, 1, node_count);
    sqlite3_step(stmt);
    sqlite3_int64 run_id = sqlite3_last_insert_rowid(collector->conn);
    sqlite3_finalize(stmt);
    
    int success_count = 0;
    int failed_count = 0;
    int total_logs = 0;
    
    // Lokale Logs (Gateway selbst)
    info(&collector->logger, "node1: Lokale Collection (Gateway)");
    success_count++;
    
    // Remote-Nodes abfragen
    int ip_count;
    char** ips = get_node_ips(collector->conn, &ip_count);
    for (int i = 0; i < ip_count; i++) {
        char node_id[64];
        snprintf(node_id, sizeof(node_id), "remote_%d", i+1);
        int result = collect_from_node(collector, node_id, ips[i]);
        if (result > 0) {
            success_count++;
            total_logs += result;
        } else {
            failed_count++;
        }
        free(ips[i]);
    }
    if (ips) free(ips);
    
    const char* sql_update_run = "UPDATE collection_runs SET finished_at = datetime('now'), nodes_success = ?, nodes_failed = ?, logs_collected = ? WHERE run_id = ?";
    sqlite3_prepare_v2(collector->conn, sql_update_run, -1, &stmt, NULL);
    sqlite3_bind_int(stmt, 1, success_count);
    sqlite3_bind_int(stmt, 2, failed_count);
    sqlite3_bind_int(stmt, 3, total_logs);
    sqlite3_bind_int64(stmt, 4, run_id);
    sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    
    info(&collector->logger, "Retention-Cleanup (30 Tage)...");
    cleanup_retention(collector->conn, &collector->logger);
    
    puts("============================================================");
    snprintf(message, sizeof(message), "SUMMARY: %d OK, %d Failed, %d Logs", success_count, failed_count, total_logs);
    puts(message);
    puts("============================================================");
}

int main() {
    puts("============================================================");
    puts("LOG COLLECTOR");
    puts("============================================================");
    
    create_directory(LOG_DIR);
    
    LogCollector collector;
    init_logger(&collector.logger);
    
    run_collection_cycle(&collector);
    
    if (collector.conn) {
        sqlite3_close(collector.conn);
    }
    
    return 0;
}
