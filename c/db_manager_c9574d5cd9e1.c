// abstraction-provenance: {"artifact_sha256": "1b8b73781d6f5722fe1cec314e1f43291e1226ef0a4ea7af104e1e4d60afd614", "source_sha256": "62685d1bad45f2dffb79d4424a8a668a222d4008e157a9d6b51a3e2a1d1d204d", "target_language": "c"}
// db_manager.py — portiert nach c
// Quelle: python, OpenClaw@gateway1:scripts/db_manager.py
// auch in: OpenClaw@gateway2:scripts/db_manager.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sqlite3.h>
#include <sys/stat.h>
#include <unistd.h>
#include <time.h>

#define MAX_PATH 1024
#define MAX_QUERY 2048

// Konfiguration
char* WORKSPACE = NULL;
char DB_DIR[MAX_PATH];

// Erlaubte Tabellennamen für Export-Methoden
const char* DOCS_EXPORT_TABLES[] = {"documents", "categories", "symlinks", "skills"};
const int DOCS_EXPORT_TABLES_COUNT = 4;
const char* TREE_EXPORT_TABLES[] = {"tree_entries", "tree_scans"};
const int TREE_EXPORT_TABLES_COUNT = 2;

// Logger
void log_message(const char* level, const char* format, ...) {
    time_t now;
    time(&now);
    char* time_str = ctime(&now);
    time_str[strlen(time_str)-1] = '\0';
    
    fprintf(stderr, "%s | %-8s | db_manager | ", time_str, level);
    va_list args;
    va_start(args, format);
    vfprintf(stderr, format, args);
    va_end(args);
    fprintf(stderr, "\n");
}

void log_info(const char* format, ...) {
    time_t now;
    time(&now);
    char* time_str = ctime(&now);
    time_str[strlen(time_str)-1] = '\0';
    
    fprintf(stderr, "%s | %-8s | db_manager | ", time_str, "INFO");
    va_list args;
    va_start(args, format);
    vfprintf(stderr, format, args);
    va_end(args);
    fprintf(stderr, "\n");
}

void log_error(const char* format, ...) {
    time_t now;
    time(&now);
    char* time_str = ctime(&now);
    time_str[strlen(time_str)-1] = '\0';
    
    fprintf(stderr, "%s | %-8s | db_manager | ", time_str, "ERROR");
    va_list args;
    va_start(args, format);
    vfprintf(stderr, format, args);
    va_end(args);
    fprintf(stderr, "\n");
}

// Hilfsfunktionen
int validate_table_name(const char* table, const char** allowed, int count) {
    for (int i = 0; i < count; i++) {
        if (strcmp(table, allowed[i]) == 0) {
            return 1;
        }
    }
    return 0;
}

// DocsDatabase
typedef struct {
    char db_path[MAX_PATH];
} DocsDatabase;

void docs_database_init(DocsDatabase* db) {
    snprintf(db->db_path, sizeof(db->db_path), "%s/docs.db", DB_DIR);
}

int docs_get_connection(DocsDatabase* db, sqlite3** conn) {
    int rc = sqlite3_open(db->db_path, conn);
    if (rc != SQLITE_OK) {
        log_error("Kann Datenbank nicht öffnen: %s", sqlite3_errmsg(*conn));
        return rc;
    }
    return SQLITE_OK;
}

void docs_close_connection(sqlite3* conn) {
    sqlite3_close(conn);
}

int docs_init_schema(DocsDatabase* db) {
    sqlite3* conn;
    int rc = docs_get_connection(db, &conn);
    if (rc != SQLITE_OK) return rc;
    
    char* errMsg = 0;
    const char* sql = 
        "CREATE TABLE IF NOT EXISTS documents ("
        "    id          INTEGER PRIMARY KEY AUTOINCREMENT,"
        "    name        TEXT    NOT NULL,"
        "    path        TEXT    NOT NULL,"
        "    category    TEXT,"
        "    description TEXT,"
        "    type        TEXT    CHECK(type IN ('config', 'doc', 'guide', 'script', 'symlink')),"
        "    has_symlink BOOLEAN DEFAULT FALSE,"
        "    symlink_path TEXT,"
        "    last_update TEXT,"
        "    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP"
        ");"
        "CREATE TABLE IF NOT EXISTS categories ("
        "    id          INTEGER PRIMARY KEY AUTOINCREMENT,"
        "    name        TEXT    UNIQUE NOT NULL,"
        "    description TEXT,"
        "    priority    INTEGER DEFAULT 0"
        ");"
        "CREATE TABLE IF NOT EXISTS symlinks ("
        "    id          INTEGER PRIMARY KEY AUTOINCREMENT,"
        "    name        TEXT    NOT NULL,"
        "    target      TEXT    NOT NULL,"
        "    source_path TEXT    NOT NULL,"
        "    description TEXT,"
        "    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP"
        ");"
        "CREATE TABLE IF NOT EXISTS skills ("
        "    id          INTEGER PRIMARY KEY AUTOINCREMENT,"
        "    name        TEXT    NOT NULL,"
        "    version     TEXT,"
        "    status      TEXT    CHECK(status IN ('installed', 'local', 'published')),"
        "    description TEXT,"
        "    path        TEXT"
        ");";
        
    rc = sqlite3_exec(conn, sql, 0, 0, &errMsg);
    if (rc != SQLITE_OK) {
        log_error("SQL Fehler: %s", errMsg);
        sqlite3_free(errMsg);
        docs_close_connection(conn);
        return rc;
    }
    
    docs_close_connection(conn);
    log_info("docs.db Schema initialisiert: %s", db->db_path);
    return SQLITE_OK;
}

int docs_populate_from_workspace(DocsDatabase* db) {
    sqlite3* conn;
    int rc = docs_get_connection(db, &conn);
    if (rc != SQLITE_OK) return rc;
    
    char* errMsg = 0;
    
    // Kategorien einfügen
    const char* categories_sql = 
        "INSERT OR IGNORE INTO categories (name, description, priority) VALUES "
        "('main', 'Hauptverzeichnis Dateien', 1),"
        "('memory', 'Memory und Protokolle', 2),"
        "('reports', 'Berichte und Analysen', 3),"
        "('cluster', 'Cluster und Infrastruktur', 4),"
        "('skills', 'Installierte Skills', 5),"
        "('websearch', 'WebSearch Dokumentationen', 6),"
        "('mcp', 'MCP Integration', 7),"
        "('links', 'Symbolische Links', 8);";
        
    rc = sqlite3_exec(conn, categories_sql, 0, 0, &errMsg);
    if (rc != SQLITE_OK) {
        log_error("Fehler beim Einfügen von Kategorien: %s", errMsg);
        sqlite3_free(errMsg);
        docs_close_connection(conn);
        return rc;
    }
    
    // Dokumente einfügen
    const char* docs_sql = 
        "INSERT OR REPLACE INTO documents "
        "(name, path, category, description, type, has_symlink, symlink_path, last_update) VALUES "
        "('AGENTS.md', '/', 'main', 'Agent-Konfiguration, Memory-Regeln', 'config', 0, NULL, '2026-04-11'),"
        "('SOUL.md', '/', 'main', 'Agent-Persönlichkeit und Kernwahrheiten', 'config', 0, NULL, '2026-04-11'),"
        "('IDENTITY.md', '/', 'main', 'Agent-Name und Eigenschaften', 'config', 0, NULL, '2026-04-11'),"
        "('USER.md', '/', 'main', 'Benutzerinformationen', 'config', 0, NULL, '2026-04-11'),"
        "('TOOLS.md', '/', 'main', 'Tool-spezifische Konfigurationen', 'config', 0, NULL, '2026-04-18'),"
        "('MEMORY.md', '/', 'main', 'Langzeitspeicher, System-Konfiguration', 'config', 0, NULL, '2026-04-11'),"
        "('DOCUMENTATION-INDEX.md', '/', 'main', 'Übersicht aller Dokumentationen', 'doc', 0, NULL, '2026-04-18'),"
        "('WORKSPACE-INDEX.md', '/', 'main', 'Symlink zu DOCUMENTATION-INDEX.md', 'symlink', 1, 'DOCUMENTATION-INDEX.md', '2026-04-18'),"
        "('WEBSEARCH_README.md', 'websearch/', 'websearch', 'Schnellstart Guide', 'guide', 1, 'websearch/WEBSEARCH_README.md', '2026-04-18'),"
        "('WEBSEARCH_MCP_GUIDE.md', 'websearch/', 'websearch', 'Vollständige technische Dokumentation', 'guide', 1, 'websearch/WEBSEARCH_MCP_GUIDE.md', '2026-04-18'),"
        "('WEBSEARCH_CONFIG.md', 'websearch/', 'websearch', 'Konfigurations-Referenz', 'config', 1, 'websearch/WEBSEARCH_CONFIG.md', '2026-04-18'),"
        "('WEBSEARCH_PRIORITY_CONFIG.md', 'websearch/', 'websearch', 'Provider-Priorität', 'config', 1, 'websearch/WEBSEARCH_PRIORITY_CONFIG.md', '2026-04-18'),"
        "('WEBSEARCH_SCRIPTS.md', 'websearch/', 'websearch', 'Automation & Scripting', 'script', 1, 'websearch/WEBSEARCH_SCRIPTS.md', '2026-04-18'),"
        "('WEBSEARCH_OPS.md', 'websearch/', 'websearch', 'IT-Operations', 'guide', 1, 'websearch/WEBSEARCH_OPS.md', '2026-04-18'),"
        "('MCP_GUIDE.md', 'mcp/', 'mcp', 'Symlink zu websearch/WEBSEARCH_MCP_GUIDE.md', 'symlink', 0, 'websearch/WEBSEARCH_MCP_GUIDE.md', '2026-04-18');";
        
    rc = sqlite3_exec(conn, docs_sql, 0, 0, &errMsg);
    if (rc != SQLITE_OK) {
        log_error("Fehler beim Einfügen von Dokumenten: %s", errMsg);
        sqlite3_free(errMsg);
        docs_close_connection(conn);
        return rc;
    }
    
    // Skills einfügen
    const char* skills_sql = 
        "INSERT OR REPLACE INTO skills (name, version, status, description, path) VALUES "
        "('json-utils', '1.0.0', 'installed', 'JSON parsing and validation', 'skills/json-utils/'),"
        "('scripting-utils', '1.0.0', 'installed', 'Multi-language scripting support', 'skills/scripting-utils/'),"
        "('tiktok-live-mon', '1.0.0', 'installed', 'TikTok stream monitoring', 'skills/tiktok-live-mon/'),"
        "('cluster-management', '1.0.0', 'installed', 'Cluster topology management', 'skills/cluster-management/'),"
        "('worker-node', '-', 'local', 'Worker node configuration', 'skills/worker-node/'),"
        "('resource-manager', '-', 'local', 'Resource management', 'skills/resource-manager/'),"
        "('git-publish-agent', '1.0.0', 'local', 'Git publishing automation', 'skills/git-publish-agent/');";
        
    rc = sqlite3_exec(conn, skills_sql, 0, 0, &errMsg);
    if (rc != SQLITE_OK) {
        log_error("Fehler beim Einfügen von Skills: %s", errMsg);
        sqlite3_free(errMsg);
        docs_close_connection(conn);
        return rc;
    }
    
    // Symlinks einfügen
    const char* symlinks_sql = 
        "INSERT OR REPLACE INTO symlinks (name, target, source_path, description) VALUES "
        "('openclaw.env', '/home/openclaw/.config/openclaw/env', '/', 'API-Keys Shortcut'),"
        "('openclaw.json', '/home/openclaw/.openclaw/openclaw.json', '/', 'Konfig Shortcut'),"
        "('links/config/openclaw-env', '/home/openclaw/.config/openclaw/env', 'links/config/', 'API-Keys'),"
        "('links/dotfiles/.tavily', '/home/openclaw/.tavily/', 'links/dotfiles/', 'Tavily Config'),"
        "('links/dotfiles/.claude', '/home/openclaw/.claude/', 'links/dotfiles/', 'Claude Config'),"
        "('links/dotfiles/.mcporter', '/home/openclaw/.mcporter/', 'links/dotfiles/', 'MCPorter Config'),"
        "('links/dotfiles/.ssh', '/home/openclaw/.ssh/', 'links/dotfiles/', 'SSH Keys');";
        
    rc = sqlite3_exec(conn, symlinks_sql, 0, 0, &errMsg);
    if (rc != SQLITE_OK) {
        log_error("Fehler beim Einfügen von Symlinks: %s", errMsg);
        sqlite3_free(errMsg);
        docs_close_connection(conn);
        return rc;
    }
    
    docs_close_connection(conn);
    log_info("docs.db befüllt: 15 Dokumente, 7 Skills, 7 Symlinks");
    return SQLITE_OK;
}

int docs_export_csv(DocsDatabase* db, const char* table) {
    if (!validate_table_name(table, DOCS_EXPORT_TABLES, DOCS_EXPORT_TABLES_COUNT)) {
        log_error("Ungültiger Tabellenname: '%s'", table);
        return SQLITE_ERROR;
    }
    
    sqlite3* conn;
    int rc = docs_get_connection(db, &conn);
    if (rc != SQLITE_OK) return rc;
    
    char query[MAX_QUERY];
    snprintf(query, sizeof(query), "SELECT * FROM %s", table);
    
    sqlite3_stmt* stmt;
    rc = sqlite3_prepare_v2(conn, query, -1, &stmt, NULL);
    if (rc != SQLITE_OK) {
        log_error("Fehler bei der Abfrage: %s", sqlite3_errmsg(conn));
        docs_close_connection(conn);
        return rc;
    }
    
    // Spaltennamen abrufen
    int cols = sqlite3_column_count(stmt);
    if (cols == 0) {
        log_info("Tabelle '%s' ist leer — kein CSV erzeugt", table);
        sqlite3_finalize(stmt);
        docs_close_connection(conn);
        return SQLITE_OK;
    }
    
    // CSV-Datei öffnen
    char csv_path[MAX_PATH];
    snprintf(csv_path, sizeof(csv_path), "%s/export_%s.csv", WORKSPACE, table);
    FILE* fp = fopen(csv_path, "w");
    if (!fp) {
        log_error("Kann CSV-Datei nicht öffnen: %s", csv_path);
        sqlite3_finalize(stmt);
        docs_close_connection(conn);
        return SQLITE_ERROR;
    }
    
    // Header schreiben
    for (int i = 0; i < cols; i++) {
        fprintf(fp, "%s%s", sqlite3_column_name(stmt, i), (i < cols-1) ? "," : "\n");
    }
    
    // Daten schreiben
    int row_count = 0;
    while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
        for (int i = 0; i < cols; i++) {
            const char* value = (const char*)sqlite3_column_text(stmt, i);
            fprintf(fp, "\"%s\"%s", value ? value : "", (i < cols-1) ? "," : "\n");
        }
        row_count++;
    }
    
    fclose(fp);
    sqlite3_finalize(stmt);
    docs_close_connection(conn);
    
    log_info("CSV exportiert: %s (%d Zeilen)", csv_path, row_count);
    return SQLITE_OK;
}

int docs_export_json(DocsDatabase* db, const char* table) {
    if (!validate_table_name(table, DOCS_EXPORT_TABLES, DOCS_EXPORT_TABLES_COUNT)) {
        log_error("Ungültiger Tabellenname: '%s'", table);
        return SQLITE_ERROR;
    }
    
    sqlite3* conn;
    int rc = docs_get_connection(db, &conn);
    if (rc != SQLITE_OK) return rc;
    
    char query[MAX_QUERY];
    snprintf(query, sizeof(query), "SELECT * FROM %s", table);
    
    sqlite3_stmt* stmt;
    rc = sqlite3_prepare_v2(conn, query, -1, &stmt, NULL);
    if (rc != SQLITE_OK) {
        log_error("Fehler bei der Abfrage: %s", sqlite3_errmsg(conn));
        docs_close_connection(conn);
        return rc;
    }
    
    // JSON-Datei öffnen
    char json_path[MAX_PATH];
    snprintf(json_path, sizeof(json_path), "%s/export_%s.json", WORKSPACE, table);
    FILE* fp = fopen(json_path, "w");
    if (!fp) {
        log_error("Kann JSON-Datei nicht öffnen: %s", json_path);
        sqlite3_finalize(stmt);
        docs_close_connection(conn);
        return SQLITE_ERROR;
    }
    
    fprintf(fp, "[\n");
    
    // Daten schreiben
    int first_row = 1;
    int row_count = 0;
    int cols = sqlite3_column_count(stmt);
    
    while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
        if (!first_row) fprintf(fp, ",\n");
        first_row = 0;
        
        fprintf(fp, "  {\n");
        for (int i = 0; i < cols; i++) {
            const char* col_name = sqlite3_column_name(stmt, i);
            const char* value = (const char*)sqlite3_column_text(stmt, i);
            fprintf(fp, "    \"%s\": \"%s\"", col_name, value ? value : "");
            if (i < cols-1) fprintf(fp, ",");
            fprintf(fp, "\n");
        }
        fprintf(fp, "  }");
        row_count++;
    }
    
    fprintf(fp, "\n]\n");
    fclose(fp);
    sqlite3_finalize(stmt);
    docs_close_connection(conn);
    
    log_info("JSON exportiert: %s (%d Einträge)", json_path, row_count);
    return SQLITE_OK;
}

// TreeDatabase
typedef struct {
    char db_path[MAX_PATH];
} TreeDatabase;

void tree_database_init(TreeDatabase* db) {
    snprintf(db->db_path, sizeof(db->db_path), "%s/tree.db", DB_DIR);
}

int tree_get_connection(TreeDatabase* db, sqlite3** conn) {
    int rc = sqlite3_open(db->db_path, conn);
    if (rc != SQLITE_OK) {
        log_error("Kann Datenbank nicht öffnen: %s", sqlite3_errmsg(*conn));
        return rc;
    }
    return SQLITE_OK;
}

void tree_close_connection(sqlite3* conn) {
    sqlite3_close(conn);
}

int tree_init_schema(TreeDatabase* db) {
    sqlite3* conn;
    int rc = tree_get_connection(db, &conn);
    if (rc != SQLITE_OK) return rc;
    
    char* errMsg = 0;
    const char* sql = 
        "CREATE TABLE IF NOT EXISTS tree_entries ("
        "    id            INTEGER PRIMARY KEY AUTOINCREMENT,"
        "    root_path     TEXT    NOT NULL,"
        "    relative_path TEXT    NOT NULL,"
        "    name          TEXT    NOT NULL,"
        "    type          TEXT    CHECK(type IN ('file', 'directory', 'symlink')),"
        "    depth         INTEGER,"
        "    parent_path   TEXT,"
        "    size          INTEGER,"
        "    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP"
        ");"
        "CREATE TABLE IF NOT EXISTS tree_scans ("
        "    id             INTEGER PRIMARY KEY AUTOINCREMENT,"
        "    root_path      TEXT    NOT NULL,"
        "    max_depth      INTEGER,"
        "    total_files    INTEGER,"
        "    total_dirs     INTEGER,"
        "    total_symlinks INTEGER,"
        "    scanned_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP"
        ");";
        
    rc = sqlite3_exec(conn, sql, 0, 0, &errMsg);
    if (rc != SQLITE_OK) {
        log_error("SQL Fehler: %s", errMsg);
        sqlite3_free(errMsg);
        tree_close_connection(conn);
        return rc;
    }
    
    tree_close_connection(conn);
    log_info("tree.db Schema initialisiert: %s", db->db_path);
    return SQLITE_OK;
}

int tree_add_entry(TreeDatabase* db, const char* root_path, const char* relative_path, 
                   const char* name, const char* entry_type, int depth, 
                   const char* parent_path, int size) {
    sqlite3* conn;
    int rc = tree_get_connection(db, &conn);
    if (rc != SQLITE_OK) return rc;
    
    char* errMsg = 0;
    char query[MAX_QUERY];
    snprintf(query, sizeof(query), 
        "INSERT INTO tree_entries "
        "(root_path, relative_path, name, type, depth, parent_path, size) "
        "VALUES ('%s', '%s', '%s', '%s', %d, '%s', %d)",
        root_path, relative_path, name, entry_type, depth, parent_path, size);
        
    rc = sqlite3_exec(conn, query, 0, 0, &errMsg);
    if (rc != SQLITE_OK) {
        log_error("Fehler beim Einfügen: %s", errMsg);
        sqlite3_free(errMsg);
        tree_close_connection(conn);
        return rc;
    }
    
    tree_close_connection(conn);
    return SQLITE_OK;
}

int tree_export_csv(TreeDatabase* db, const char* root_path_filter) {
    sqlite3* conn;
    int rc = tree_get_connection(db, &conn);
    if (rc != SQLITE_OK) return rc;
    
    char query[MAX_QUERY];
    if (root_path_filter) {
        snprintf(query, sizeof(query), 
            "SELECT * FROM tree_entries WHERE root_path = '%s'", root_path_filter);
    } else {
        snprintf(query, sizeof(query), "SELECT * FROM tree_entries");
    }
    
    sqlite3_stmt* stmt;
    rc = sqlite3_prepare_v2(conn, query, -1, &stmt, NULL);
    if (rc != SQLITE_OK) {
        log_error("Fehler bei der Abfrage: %s", sqlite3_errmsg(conn));
        tree_close_connection(conn);
        return rc;
    }
    
    // Spaltennamen abrufen
    int cols = sqlite3_column_count(stmt);
    if (cols == 0) {
        log_info("Keine Tree-Einträge vorhanden — kein CSV erzeugt");
        sqlite3_finalize(stmt);
        tree_close_connection(conn);
        return SQLITE_OK;
    }
    
    // CSV-Datei öffnen
    char csv_path[MAX_PATH];
    if (root_path_filter) {
        char filtered_path[MAX_PATH];
        strcpy(filtered_path, root_path_filter);
        for (int i = 0; filtered_path[i]; i++) {
            if (filtered_path[i] == '/') filtered_path[i] = '_';
        }
        snprintf(csv_path, sizeof(csv_path), "%s/export_tree_%s.csv", WORKSPACE, filtered_path);
    } else {
        snprintf(csv_path, sizeof(csv_path), "%s/export_tree_all.csv", WORKSPACE);
    }
    
    FILE* fp = fopen(csv_path, "w");
    if (!fp) {
        log_error("Kann CSV-Datei nicht öffnen: %s", csv_path);
        sqlite3_finalize(stmt);
        tree_close_connection(conn);
        return SQLITE_ERROR;
    }
    
    // Header schreiben
    for (int i = 0; i < cols; i++) {
        fprintf(fp, "%s%s", sqlite3_column_name(stmt, i), (i < cols-1) ? "," : "\n");
    }
    
    // Daten schreiben
    int row_count = 0;
    while ((rc = sqlite3_step(stmt)) == SQLITE_ROW) {
        for (int i = 0; i < cols; i++) {
            const char* value = (const char*)sqlite3_column_text(stmt, i);
            fprintf(fp, "\"%s\"%s", value ? value : "", (i < cols-1) ? "," : "\n");
        }
        row_count++;
    }
    
    fclose(fp);
    sqlite3_finalize(stmt);
    tree_close_connection(conn);
    
    log_info("Tree-CSV exportiert: %s (%d Einträge)", csv_path, row_count);
    return SQLITE_OK;
}

// Hauptfunktion
int main() {
    printf("============================================================\n");
    printf("WORKSPACE DATABASE MANAGER\n");
    printf("============================================================\n");
    
    // Workspace-Pfad setzen
    char* workspace_env = getenv("OPENCLAW_WORKSPACE");
    if (workspace_env) {
        WORKSPACE = workspace_env;
    } else {
        WORKSPACE = "/home/openclaw/.openclaw/workspace";
    }
    
    snprintf(DB_DIR, sizeof(DB_DIR), "%s/db", WORKSPACE);
    
    // DB-Verzeichnis erstellen
    struct stat st = {0};
    if (stat(DB_DIR, &st) == -1) {
        if (mkdir(DB_DIR, 0700) == -1) {
            log_error("DB-Verzeichnis konnte nicht erstellt werden: %s", DB_DIR);
            return 1;
        }
    }
    log_info("DB-Verzeichnis: %s", DB_DIR);
    
    // docs.db aufbauen
    DocsDatabase docs_db;
    docs_database_init(&docs_db);
    docs_init_schema(&docs_db);
    docs_populate_from_workspace(&docs_db);
    
    // Exporte
    printf("\n--- Exporte docs.db ---\n");
    docs_export_csv(&docs_db, "documents");
    docs_export_csv(&docs_db, "skills");
    docs_export_csv(&docs_db, "symlinks");
    docs_export_json(&docs_db, "documents");
    
    // tree.db aufbauen
    printf("\n--- tree.db Initialisierung ---\n");
    TreeDatabase tree_db;
    tree_database_init(&tree_db);
    tree_init_schema(&tree_db);
    log_info("Tree-Daten werden via tree.py Script befüllt");
    
    printf("\n============================================================\n");
    printf("DATENBANKEN BEREIT\n");
    printf("============================================================\n");
    printf("\nDatenbanken: %s/\n", DB_DIR);
    printf("Exporte:     %s/\n", WORKSPACE);
    
    return 0;
}
