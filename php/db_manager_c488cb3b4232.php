<?php
// abstraction-provenance: {"artifact_sha256": "3279f47918efe710e9296e88459b0c24aee6c1188c67a6c50de420017dc0b918", "source_sha256": "62685d1bad45f2dffb79d4424a8a668a222d4008e157a9d6b51a3e2a1d1d204d", "target_language": "php"}
// db_manager.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:scripts/db_manager.py
// auch in: OpenClaw@gateway2:scripts/db_manager.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
/**
 * Workspace Documentation Database Manager
 *
 * Erstellt und verwaltet docs.db und tree.db im Workspace-Datenbankverzeichnis.
 * Beide Datenbanken liegen unter $OPENCLAW_WORKSPACE/db/.
 *
 * Verwendung:
 *     php db_manager.php
 *
 * Konfiguration:
 *     OPENCLAW_WORKSPACE (Umgebungsvariable) — Standard: /home/openclaw/.openclaw/workspace
 */

// ---------------------------------------------------------------------------
// Konfiguration
// ---------------------------------------------------------------------------

$WORKSPACE = getenv('OPENCLAW_WORKSPACE') ?: '/home/openclaw/.openclaw/workspace';
$DB_DIR = $WORKSPACE . '/db';

// Erlaubte Tabellennamen für Export-Methoden (verhindert SQL-Injection)
$_DOCS_EXPORT_TABLES = ['documents', 'categories', 'symlinks', 'skills'];
$_TREE_EXPORT_TABLES = ['tree_entries', 'tree_scans'];

// ---------------------------------------------------------------------------
// Logger
// ---------------------------------------------------------------------------

class Logger {
    const LEVELS = ['INFO', 'WARNING', 'ERROR'];
    
    public static function log($level, $message, ...$args) {
        $timestamp = date('Y-m-d H:i:s');
        $formatted_message = vsprintf($message, $args);
        echo sprintf("%s | %-8s | db_manager | %s\n", $timestamp, $level, $formatted_message);
    }
    
    public static function info($message, ...$args) {
        self::log('INFO', $message, ...$args);
    }
    
    public static function warning($message, ...$args) {
        self::log('WARNING', $message, ...$args);
    }
    
    public static function error($message, ...$args) {
        self::log('ERROR', $message, ...$args);
    }
}

// ---------------------------------------------------------------------------
// DocsDatabase
// ---------------------------------------------------------------------------

class DocsDatabase {
    private $db_path;
    
    public function __construct() {
        global $DB_DIR;
        $this->db_path = $DB_DIR . '/docs.db';
    }
    
    private function getConnection() {
        try {
            $pdo = new PDO("sqlite:" . $this->db_path);
            $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
            return $pdo;
        } catch (PDOException $e) {
            throw new Exception("Fehler beim Öffnen der Datenbank: " . $e->getMessage());
        }
    }
    
    public function initSchema() {
        $conn = $this->getConnection();
        
        $conn->exec("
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
            )
        ");
        
        $conn->exec("
            CREATE TABLE IF NOT EXISTS categories (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    UNIQUE NOT NULL,
                description TEXT,
                priority    INTEGER DEFAULT 0
            )
        ");
        
        $conn->exec("
            CREATE TABLE IF NOT EXISTS symlinks (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    NOT NULL,
                target      TEXT    NOT NULL,
                source_path TEXT    NOT NULL,
                description TEXT,
                created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ");
        
        $conn->exec("
            CREATE TABLE IF NOT EXISTS skills (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    NOT NULL,
                version     TEXT,
                status      TEXT    CHECK(status IN ('installed', 'local', 'published')),
                description TEXT,
                path        TEXT
            )
        ");
        
        Logger::info("docs.db Schema initialisiert: %s", $this->db_path);
        return $this;
    }
    
    public function populateFromWorkspace() {
        $categories = [
            ["main",      "Hauptverzeichnis Dateien",        1],
            ["memory",    "Memory und Protokolle",           2],
            ["reports",   "Berichte und Analysen",           3],
            ["cluster",   "Cluster und Infrastruktur",       4],
            ["skills",    "Installierte Skills",             5],
            ["websearch", "WebSearch Dokumentationen",       6],
            ["mcp",       "MCP Integration",                 7],
            ["links",     "Symbolische Links",               8],
        ];
        
        $docs = [
            ["AGENTS.md",             "/", "main", "Agent-Konfiguration, Memory-Regeln",      "config",  false, null,                          "2026-04-11"],
            ["SOUL.md",               "/", "main", "Agent-Persönlichkeit und Kernwahrheiten", "config",  false, null,                          "2026-04-11"],
            ["IDENTITY.md",           "/", "main", "Agent-Name und Eigenschaften",            "config",  false, null,                          "2026-04-11"],
            ["USER.md",               "/", "main", "Benutzerinformationen",                   "config",  false, null,                          "2026-04-11"],
            ["TOOLS.md",              "/", "main", "Tool-spezifische Konfigurationen",        "config",  false, null,                          "2026-04-18"],
            ["MEMORY.md",             "/", "main", "Langzeitspeicher, System-Konfiguration",  "config",  false, null,                          "2026-04-11"],
            ["DOCUMENTATION-INDEX.md","/", "main", "Übersicht aller Dokumentationen",         "doc",     false, null,                          "2026-04-18"],
            ["WORKSPACE-INDEX.md",    "/", "main", "Symlink zu DOCUMENTATION-INDEX.md",       "symlink", true,  "DOCUMENTATION-INDEX.md",      "2026-04-18"],
            ["WEBSEARCH_README.md",        "websearch/", "websearch", "Schnellstart Guide",                    "guide",  true, "websearch/WEBSEARCH_README.md",          "2026-04-18"],
            ["WEBSEARCH_MCP_GUIDE.md",     "websearch/", "websearch", "Vollständige technische Dokumentation", "guide",  true, "websearch/WEBSEARCH_MCP_GUIDE.md",       "2026-04-18"],
            ["WEBSEARCH_CONFIG.md",        "websearch/", "websearch", "Konfigurations-Referenz",               "config", true, "websearch/WEBSEARCH_CONFIG.md",          "2026-04-18"],
            ["WEBSEARCH_PRIORITY_CONFIG.md","websearch/","websearch", "Provider-Priorität",                    "config", true, "websearch/WEBSEARCH_PRIORITY_CONFIG.md", "2026-04-18"],
            ["WEBSEARCH_SCRIPTS.md",       "websearch/", "websearch", "Automation & Scripting",                "script", true, "websearch/WEBSEARCH_SCRIPTS.md",         "2026-04-18"],
            ["WEBSEARCH_OPS.md",           "websearch/", "websearch", "IT-Operations",                         "guide",  true, "websearch/WEBSEARCH_OPS.md",             "2026-04-18"],
            ["MCP_GUIDE.md",               "mcp/",       "mcp",       "Symlink zu websearch/WEBSEARCH_MCP_GUIDE.md","symlink",false,"websearch/WEBSEARCH_MCP_GUIDE.md",  "2026-04-18"],
        ];
        
        $skills = [
            ["json-utils",          "1.0.0", "installed", "JSON parsing and validation",      "skills/json-utils/"],
            ["scripting-utils",     "1.0.0", "installed", "Multi-language scripting support", "skills/scripting-utils/"],
            ["tiktok-live-mon",     "1.0.0", "installed", "TikTok stream monitoring",         "skills/tiktok-live-mon/"],
            ["cluster-management",  "1.0.0", "installed", "Cluster topology management",      "skills/cluster-management/"],
            ["worker-node",         "-",     "local",     "Worker node configuration",        "skills/worker-node/"],
            ["resource-manager",    "-",     "local",     "Resource management",              "skills/resource-manager/"],
            ["git-publish-agent",   "1.0.0", "local",     "Git publishing automation",        "skills/git-publish-agent/"],
        ];
        
        $symlinks = [
            ["openclaw.env",               "/home/openclaw/.config/openclaw/env",  "/",             "API-Keys Shortcut"],
            ["openclaw.json",              "/home/openclaw/.openclaw/openclaw.json","/",             "Konfig Shortcut"],
            ["links/config/openclaw-env",  "/home/openclaw/.config/openclaw/env",  "links/config/", "API-Keys"],
            ["links/dotfiles/.tavily",     "/home/openclaw/.tavily/",              "links/dotfiles/","Tavily Config"],
            ["links/dotfiles/.claude",     "/home/openclaw/.claude/",              "links/dotfiles/","Claude Config"],
            ["links/dotfiles/.mcporter",   "/home/openclaw/.mcporter/",            "links/dotfiles/","MCPorter Config"],
            ["links/dotfiles/.ssh",        "/home/openclaw/.ssh/",                 "links/dotfiles/","SSH Keys"],
        ];
        
        $conn = $this->getConnection();
        
        $stmt = $conn->prepare("INSERT OR IGNORE INTO categories (name, description, priority) VALUES (?,?,?)");
        foreach ($categories as $category) {
            $stmt->execute($category);
        }
        
        $stmt = $conn->prepare("
            INSERT OR REPLACE INTO documents
            (name, path, category, description, type, has_symlink, symlink_path, last_update)
            VALUES (?,?,?,?,?,?,?,?)
        ");
        foreach ($docs as $doc) {
            $stmt->execute($doc);
        }
        
        $stmt = $conn->prepare("INSERT OR REPLACE INTO skills (name, version, status, description, path) VALUES (?,?,?,?,?)");
        foreach ($skills as $skill) {
            $stmt->execute($skill);
        }
        
        $stmt = $conn->prepare("INSERT OR REPLACE INTO symlinks (name, target, source_path, description) VALUES (?,?,?,?)");
        foreach ($symlinks as $symlink) {
            $stmt->execute($symlink);
        }
        
        Logger::info(
            "docs.db befüllt: %d Dokumente, %d Skills, %d Symlinks",
            count($docs), count($skills), count($symlinks)
        );
        return $this;
    }
    
    private function validateTableName($table, $allowed) {
        if (!in_array($table, $allowed)) {
            throw new Exception(
                "Ungültiger Tabellenname: '$table'. Erlaubt: [" . implode(', ', $allowed) . "]"
            );
        }
    }
    
    public function exportCsv($table) {
        global $_DOCS_EXPORT_TABLES, $WORKSPACE;
        $this->validateTableName($table, $_DOCS_EXPORT_TABLES);
        
        $conn = $this->getConnection();
        $stmt = $conn->prepare("SELECT * FROM $table");
        $stmt->execute();
        $rows = $stmt->fetchAll();
        
        if (empty($rows)) {
            Logger::info("Tabelle '%s' ist leer — kein CSV erzeugt", $table);
            return null;
        }
        
        $column_names = array_keys($rows[0]);
        $csv_path = $WORKSPACE . "/export_{$table}.csv";
        
        $fh = fopen($csv_path, 'w');
        if (!$fh) {
            throw new Exception("Kann CSV-Datei nicht schreiben: $csv_path");
        }
        
        fputcsv($fh, $column_names);
        foreach ($rows as $row) {
            fputcsv($fh, array_values($row));
        }
        fclose($fh);
        
        Logger::info("CSV exportiert: %s (%d Zeilen)", $csv_path, count($rows));
        return $csv_path;
    }
    
    public function exportJson($table) {
        global $_DOCS_EXPORT_TABLES, $WORKSPACE;
        $this->validateTableName($table, $_DOCS_EXPORT_TABLES);
        
        $conn = $this->getConnection();
        $stmt = $conn->prepare("SELECT * FROM $table");
        $stmt->execute();
        $rows = $stmt->fetchAll();
        
        if (empty($rows)) {
            Logger::info("Tabelle '%s' ist leer — kein JSON erzeugt", $table);
            return null;
        }
        
        $json_path = $WORKSPACE . "/export_{$table}.json";
        file_put_contents($json_path, json_encode($rows, JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE));
        
        Logger::info("JSON exportiert: %s (%d Einträge)", $json_path, count($rows));
        return $json_path;
    }
}

// ---------------------------------------------------------------------------
// TreeDatabase
// ---------------------------------------------------------------------------

class TreeDatabase {
    private $db_path;
    
    public function __construct() {
        global $DB_DIR;
        $this->db_path = $DB_DIR . '/tree.db';
    }
    
    private function getConnection() {
        try {
            $pdo = new PDO("sqlite:" . $this->db_path);
            $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            $pdo->setAttribute(PDO::ATTR_DEFAULT_FETCH_MODE, PDO::FETCH_ASSOC);
            return $pdo;
        } catch (PDOException $e) {
            throw new Exception("Fehler beim Öffnen der Datenbank: " . $e->getMessage());
        }
    }
    
    public function initSchema() {
        $conn = $this->getConnection();
        
        $conn->exec("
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
            )
        ");
        
        $conn->exec("
            CREATE TABLE IF NOT EXISTS tree_scans (
                id             INTEGER PRIMARY KEY AUTOINCREMENT,
                root_path      TEXT    NOT NULL,
                max_depth      INTEGER,
                total_files    INTEGER,
                total_dirs     INTEGER,
                total_symlinks INTEGER,
                scanned_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ");
        
        Logger::info("tree.db Schema initialisiert: %s", $this->db_path);
        return $this;
    }
    
    public function addEntry($root_path, $relative_path, $name, $entry_type, $depth, $parent_path, $size = 0) {
        $conn = $this->getConnection();
        $stmt = $conn->prepare("
            INSERT INTO tree_entries
            (root_path, relative_path, name, type, depth, parent_path, size)
            VALUES (?,?,?,?,?,?,?)
        ");
        $stmt->execute([$root_path, $relative_path, $name, $entry_type, $depth, $parent_path, $size]);
    }
    
    public function exportCsv($root_path_filter = null) {
        global $WORKSPACE;
        $conn = $this->getConnection();
        
        if ($root_path_filter !== null) {
            $stmt = $conn->prepare("SELECT * FROM tree_entries WHERE root_path = ?");
            $stmt->execute([$root_path_filter]);
        } else {
            $stmt = $conn->prepare("SELECT * FROM tree_entries");
            $stmt->execute();
        }
        
        $rows = $stmt->fetchAll();
        
        if (empty($rows)) {
            Logger::info("Keine Tree-Einträge vorhanden — kein CSV erzeugt");
            return null;
        }
        
        $column_names = array_keys($rows[0]);
        $suffix = $root_path_filter !== null ? "_" . str_replace("/", "_", $root_path_filter) : "_all";
        $csv_path = $WORKSPACE . "/export_tree{$suffix}.csv";
        
        $fh = fopen($csv_path, 'w');
        if (!$fh) {
            throw new Exception("Kann CSV-Datei nicht schreiben: $csv_path");
        }
        
        fputcsv($fh, $column_names);
        foreach ($rows as $row) {
            fputcsv($fh, array_values($row));
        }
        fclose($fh);
        
        Logger::info("Tree-CSV exportiert: %s (%d Einträge)", $csv_path, count($rows));
        return $csv_path;
    }
}

// ---------------------------------------------------------------------------
// Einstiegspunkt
// ---------------------------------------------------------------------------

function main() {
    global $DB_DIR, $WORKSPACE;
    
    echo str_repeat("=", 60) . "\n";
    echo "WORKSPACE DATABASE MANAGER\n";
    echo str_repeat("=", 60) . "\n";
    
    // DB-Verzeichnis hier (nicht auf Modulebene) anlegen
    try {
        if (!is_dir($DB_DIR)) {
            mkdir($DB_DIR, 0777, true);
        }
        Logger::info("DB-Verzeichnis: %s", $DB_DIR);
    } catch (Exception $exc) {
        Logger::error("DB-Verzeichnis konnte nicht erstellt werden: %s", $exc->getMessage());
        exit(1);
    }
    
    // docs.db aufbauen
    $docs_db = new DocsDatabase();
    $docs_db->initSchema();
    $docs_db->populateFromWorkspace();
    
    // Exporte
    echo "\n--- Exporte docs.db ---\n";
    foreach (['documents', 'skills', 'symlinks'] as $table) {
        $docs_db->exportCsv($table);
    }
    $docs_db->exportJson('documents');
    
    // tree.db aufbauen (Daten kommen via tree.py)
    echo "\n--- tree.db Initialisierung ---\n";
    $tree_db = new TreeDatabase();
    $tree_db->initSchema();
    Logger::info("Tree-Daten werden via tree.py Script befüllt");
    
    echo "\n" . str_repeat("=", 60) . "\n";
    echo "DATENBANKEN BEREIT\n";
    echo str_repeat("=", 60) . "\n";
    echo "\nDatenbanken: $DB_DIR/\n";
    echo "Exporte:     $WORKSPACE/\n";
}

main();

?>
