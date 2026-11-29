// abstraction-provenance: {"artifact_sha256": "66799ec410d8d6cf0fb30feb1883213f44728f750460da16551abdf086eb2f20", "source_sha256": "62685d1bad45f2dffb79d4424a8a668a222d4008e157a9d6b51a3e2a1d1d204d", "target_language": "java"}
// db_manager.py — portiert nach java
// Quelle: python, OpenClaw@gateway1:scripts/db_manager.py
// auch in: OpenClaw@gateway2:scripts/db_manager.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

import java.io.*;
import java.nio.file.*;
import java.sql.*;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.*;
import java.util.logging.*;

public class DbManager {
    private static final Logger logger = Logger.getLogger(DbManager.class.getName());
    private static final String OPENCLAW_WORKSPACE = System.getenv().getOrDefault("OPENCLAW_WORKSPACE", "/home/openclaw/.openclaw/workspace");
    private static final Path WORKSPACE = Paths.get(OPENCLAW_WORKSPACE);
    private static final Path DB_DIR = WORKSPACE.resolve("db");

    private static final Set<String> DOCS_EXPORT_TABLES = Set.of("documents", "categories", "symlinks", "skills");
    private static final Set<String> TREE_EXPORT_TABLES = Set.of("tree_entries", "tree_scans");

    static {
        logger.setLevel(Level.INFO);
        ConsoleHandler handler = new ConsoleHandler();
        handler.setFormatter(new SimpleFormatter() {
            private final DateTimeFormatter dtf = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");
            @Override
            public String format(LogRecord record) {
                return String.format("%s | %-8s | %s | %s%n",
                        dtf.format(LocalDateTime.now()),
                        record.getLevel().getName(),
                        record.getLoggerName(),
                        record.getMessage());
            }
        });
        logger.addHandler(handler);
        logger.setUseParentHandlers(false);
    }

    public static void main(String[] args) {
        System.out.println("=".repeat(60));
        System.out.println("WORKSPACE DATABASE MANAGER");
        System.out.println("=".repeat(60));

        try {
            Files.createDirectories(DB_DIR);
            logger.info("DB-Verzeichnis: " + DB_DIR);
        } catch (IOException e) {
            logger.severe("DB-Verzeichnis konnte nicht erstellt werden: " + e.getMessage());
            System.exit(1);
        }

        DocsDatabase docsDb = new DocsDatabase();
        docsDb.initSchema();
        docsDb.populateFromWorkspace();

        System.out.println("\n--- Exporte docs.db ---");
        for (String table : Arrays.asList("documents", "skills", "symlinks")) {
            docsDb.exportCsv(table);
        }
        docsDb.exportJson("documents");

        System.out.println("\n--- tree.db Initialisierung ---");
        TreeDatabase treeDb = new TreeDatabase();
        treeDb.initSchema();
        logger.info("Tree-Daten werden via tree.py Script befüllt");

        System.out.println("\n" + "=".repeat(60));
        System.out.println("DATENBANKEN BEREIT");
        System.out.println("=".repeat(60));
        System.out.println("\nDatenbanken: " + DB_DIR + "/");
        System.out.println("Exporte:     " + WORKSPACE + "/");
    }

    private static class DocsDatabase {
        private final Path dbPath = DB_DIR.resolve("docs.db");

        public DocsDatabase initSchema() {
            String createDocuments = """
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
            """;

            String createCategories = """
                CREATE TABLE IF NOT EXISTS categories (
                    id          INTEGER PRIMARY KEY AUTOINCREMENT,
                    name        TEXT    UNIQUE NOT NULL,
                    description TEXT,
                    priority    INTEGER DEFAULT 0
                )
            """;

            String createSymlinks = """
                CREATE TABLE IF NOT EXISTS symlinks (
                    id          INTEGER PRIMARY KEY AUTOINCREMENT,
                    name        TEXT    NOT NULL,
                    target      TEXT    NOT NULL,
                    source_path TEXT    NOT NULL,
                    description TEXT,
                    created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            """;

            String createSkills = """
                CREATE TABLE IF NOT EXISTS skills (
                    id          INTEGER PRIMARY KEY AUTOINCREMENT,
                    name        TEXT    NOT NULL,
                    version     TEXT,
                    status      TEXT    CHECK(status IN ('installed', 'local', 'published')),
                    description TEXT,
                    path        TEXT
                )
            """;

            try (Connection conn = connect();
                 Statement stmt = conn.createStatement()) {
                stmt.execute(createDocuments);
                stmt.execute(createCategories);
                stmt.execute(createSymlinks);
                stmt.execute(createSkills);
                conn.commit();
            } catch (SQLException e) {
                throw new RuntimeException("Fehler bei der Schema-Erstellung", e);
            }

            logger.info("docs.db Schema initialisiert: " + dbPath);
            return this;
        }

        public DocsDatabase populateFromWorkspace() {
            List<Object[]> categories = Arrays.asList(
                new Object[]{"main", "Hauptverzeichnis Dateien", 1},
                new Object[]{"memory", "Memory und Protokolle", 2},
                new Object[]{"reports", "Berichte und Analysen", 3},
                new Object[]{"cluster", "Cluster und Infrastruktur", 4},
                new Object[]{"skills", "Installierte Skills", 5},
                new Object[]{"websearch", "WebSearch Dokumentationen", 6},
                new Object[]{"mcp", "MCP Integration", 7},
                new Object[]{"links", "Symbolische Links", 8}
            );

            List<Object[]> docs = Arrays.asList(
                new Object[]{"AGENTS.md", "/", "main", "Agent-Konfiguration, Memory-Regeln", "config", false, null, "2026-04-11"},
                new Object[]{"SOUL.md", "/", "main", "Agent-Persönlichkeit und Kernwahrheiten", "config", false, null, "2026-04-11"},
                new Object[]{"IDENTITY.md", "/", "main", "Agent-Name und Eigenschaften", "config", false, null, "2026-04-11"},
                new Object[]{"USER.md", "/", "main", "Benutzerinformationen", "config", false, null, "2026-04-11"},
                new Object[]{"TOOLS.md", "/", "main", "Tool-spezifische Konfigurationen", "config", false, null, "2026-04-18"},
                new Object[]{"MEMORY.md", "/", "main", "Langzeitspeicher, System-Konfiguration", "config", false, null, "2026-04-11"},
                new Object[]{"DOCUMENTATION-INDEX.md", "/", "main", "Übersicht aller Dokumentationen", "doc", false, null, "2026-04-18"},
                new Object[]{"WORKSPACE-INDEX.md", "/", "main", "Symlink zu DOCUMENTATION-INDEX.md", "symlink", true, "DOCUMENTATION-INDEX.md", "2026-04-18"},
                new Object[]{"WEBSEARCH_README.md", "websearch/", "websearch", "Schnellstart Guide", "guide", true, "websearch/WEBSEARCH_README.md", "2026-04-18"},
                new Object[]{"WEBSEARCH_MCP_GUIDE.md", "websearch/", "websearch", "Vollständige technische Dokumentation", "guide", true, "websearch/WEBSEARCH_MCP_GUIDE.md", "2026-04-18"},
                new Object[]{"WEBSEARCH_CONFIG.md", "websearch/", "websearch", "Konfigurations-Referenz", "config", true, "websearch/WEBSEARCH_CONFIG.md", "2026-04-18"},
                new Object[]{"WEBSEARCH_PRIORITY_CONFIG.md", "websearch/", "websearch", "Provider-Priorität", "config", true, "websearch/WEBSEARCH_PRIORITY_CONFIG.md", "2026-04-18"},
                new Object[]{"WEBSEARCH_SCRIPTS.md", "websearch/", "websearch", "Automation & Scripting", "script", true, "websearch/WEBSEARCH_SCRIPTS.md", "2026-04-18"},
                new Object[]{"WEBSEARCH_OPS.md", "websearch/", "websearch", "IT-Operations", "guide", true, "websearch/WEBSEARCH_OPS.md", "2026-04-18"},
                new Object[]{"MCP_GUIDE.md", "mcp/", "mcp", "Symlink zu websearch/WEBSEARCH_MCP_GUIDE.md", "symlink", false, "websearch/WEBSEARCH_MCP_GUIDE.md", "2026-04-18"}
            );

            List<Object[]> skills = Arrays.asList(
                new Object[]{"json-utils", "1.0.0", "installed", "JSON parsing and validation", "skills/json-utils/"},
                new Object[]{"scripting-utils", "1.0.0", "installed", "Multi-language scripting support", "skills/scripting-utils/"},
                new Object[]{"tiktok-live-mon", "1.0.0", "installed", "TikTok stream monitoring", "skills/tiktok-live-mon/"},
                new Object[]{"cluster-management", "1.0.0", "installed", "Cluster topology management", "skills/cluster-management/"},
                new Object[]{"worker-node", "-", "local", "Worker node configuration", "skills/worker-node/"},
                new Object[]{"resource-manager", "-", "local", "Resource management", "skills/resource-manager/"},
                new Object[]{"git-publish-agent", "1.0.0", "local", "Git publishing automation", "skills/git-publish-agent/"}
            );

            List<Object[]> symlinks = Arrays.asList(
                new Object[]{"openclaw.env", "/home/openclaw/.config/openclaw/env", "/", "API-Keys Shortcut"},
                new Object[]{"openclaw.json", "/home/openclaw/.openclaw/openclaw.json", "/", "Konfig Shortcut"},
                new Object[]{"links/config/openclaw-env", "/home/openclaw/.config/openclaw/env", "links/config/", "API-Keys"},
                new Object[]{"links/dotfiles/.tavily", "/home/openclaw/.tavily/", "links/dotfiles/", "Tavily Config"},
                new Object[]{"links/dotfiles/.claude", "/home/openclaw/.claude/", "links/dotfiles/", "Claude Config"},
                new Object[]{"links/dotfiles/.mcporter", "/home/openclaw/.mcporter/", "links/dotfiles/", "MCPorter Config"},
                new Object[]{"links/dotfiles/.ssh", "/home/openclaw/.ssh/", "links/dotfiles/", "SSH Keys"}
            );

            try (Connection conn = connect()) {
                PreparedStatement stmtCat = conn.prepareStatement(
                    "INSERT OR IGNORE INTO categories (name, description, priority) VALUES (?,?,?)"
                );
                for (Object[] row : categories) {
                    for (int i = 0; i < row.length; i++) {
                        stmtCat.setObject(i + 1, row[i]);
                    }
                    stmtCat.addBatch();
                }
                stmtCat.executeBatch();

                PreparedStatement stmtDoc = conn.prepareStatement(
                    "INSERT OR REPLACE INTO documents (name, path, category, description, type, has_symlink, symlink_path, last_update) VALUES (?,?,?,?,?,?,?,?)"
                );
                for (Object[] row : docs) {
                    for (int i = 0; i < row.length; i++) {
                        stmtDoc.setObject(i + 1, row[i]);
                    }
                    stmtDoc.addBatch();
                }
                stmtDoc.executeBatch();

                PreparedStatement stmtSkill = conn.prepareStatement(
                    "INSERT OR REPLACE INTO skills (name, version, status, description, path) VALUES (?,?,?,?,?)"
                );
                for (Object[] row : skills) {
                    for (int i = 0; i < row.length; i++) {
                        stmtSkill.setObject(i + 1, row[i]);
                    }
                    stmtSkill.addBatch();
                }
                stmtSkill.executeBatch();

                PreparedStatement stmtSym = conn.prepareStatement(
                    "INSERT OR REPLACE INTO symlinks (name, target, source_path, description) VALUES (?,?,?,?)"
                );
                for (Object[] row : symlinks) {
                    for (int i = 0; i < row.length; i++) {
                        stmtSym.setObject(i + 1, row[i]);
                    }
                    stmtSym.addBatch();
                }
                stmtSym.executeBatch();

                conn.commit();
            } catch (SQLException e) {
                throw new RuntimeException("Fehler beim Einfügen der Daten", e);
            }

            logger.info(String.format("docs.db befüllt: %d Dokumente, %d Skills, %d Symlinks", docs.size(), skills.size(), symlinks.size()));
            return this;
        }

        public Path exportCsv(String table) {
            validateTableName(table, DOCS_EXPORT_TABLES);

            List<String> columnNames;
            List<Map<String, Object>> rows;
            try (Connection conn = connect();
                 PreparedStatement stmt = conn.prepareStatement("SELECT * FROM " + table);
                 ResultSet rs = stmt.executeQuery()) {

                ResultSetMetaData metaData = rs.getMetaData();
                int columnCount = metaData.getColumnCount();
                columnNames = new ArrayList<>();
                for (int i = 1; i <= columnCount; i++) {
                    columnNames.add(metaData.getColumnName(i));
                }

                rows = new ArrayList<>();
                while (rs.next()) {
                    Map<String, Object> row = new LinkedHashMap<>();
                    for (String col : columnNames) {
                        row.put(col, rs.getObject(col));
                    }
                    rows.add(row);
                }
            } catch (SQLException e) {
                throw new RuntimeException("Datenbankfehler beim Export", e);
            }

            if (rows.isEmpty()) {
                logger.info("Tabelle '" + table + "' ist leer — kein CSV erzeugt");
                return null;
            }

            Path csvPath = WORKSPACE.resolve("export_" + table + ".csv");
            try (PrintWriter writer = new PrintWriter(Files.newBufferedWriter(csvPath, StandardCharsets.UTF_8))) {
                CSVWriter csvWriter = new CSVWriter(writer);
                csvWriter.writeRow(columnNames);
                for (Map<String, Object> row : rows) {
                    List<String> values = new ArrayList<>();
                    for (String col : columnNames) {
                        Object val = row.get(col);
                        values.add(val != null ? val.toString() : "");
                    }
                    csvWriter.writeRow(values);
                }
            } catch (IOException e) {
                throw new RuntimeException("Schreibfehler beim CSV-Export", e);
            }

            logger.info("CSV exportiert: " + csvPath + " (" + rows.size() + " Zeilen)");
            return csvPath;
        }

        public Path exportJson(String table) {
            validateTableName(table, DOCS_EXPORT_TABLES);

            List<Map<String, Object>> rows;
            try (Connection conn = connect();
                 PreparedStatement stmt = conn.prepareStatement("SELECT * FROM " + table);
                 ResultSet rs = stmt.executeQuery()) {

                rows = new ArrayList<>();
                ResultSetMetaData metaData = rs.getMetaData();
                int columnCount = metaData.getColumnCount();
                List<String> columnNames = new ArrayList<>();
                for (int i = 1; i <= columnCount; i++) {
                    columnNames.add(metaData.getColumnName(i));
                }

                while (rs.next()) {
                    Map<String, Object> row = new LinkedHashMap<>();
                    for (String col : columnNames) {
                        Object val = rs.getObject(col);
                        row.put(col, val != null ? val.toString() : null);
                    }
                    rows.add(row);
                }
            } catch (SQLException e) {
                throw new RuntimeException("Datenbankfehler beim Export", e);
            }

            if (rows.isEmpty()) {
                logger.info("Tabelle '" + table + "' ist leer — kein JSON erzeugt");
                return null;
            }

            Path jsonPath = WORKSPACE.resolve("export_" + table + ".json");
            try (FileWriter writer = new FileWriter(jsonPath.toFile(), StandardCharsets.UTF_8)) {
                Gson gson = new GsonBuilder().setPrettyPrinting().create();
                gson.toJson(rows, writer);
            } catch (IOException e) {
                throw new RuntimeException("Schreibfehler beim JSON-Export", e);
            }

            logger.info("JSON exportiert: " + jsonPath + " (" + rows.size() + " Einträge)");
            return jsonPath;
        }

        private void validateTableName(String table, Set<String> allowed) {
            if (!allowed.contains(table)) {
                throw new IllegalArgumentException(
                    "Ungültiger Tabellenname: '" + table + "'. Erlaubt: " + allowed.stream().sorted().toList()
                );
            }
        }

        private Connection connect() throws SQLException {
            return DriverManager.getConnection("jdbc:sqlite:" + dbPath);
        }
    }

    private static class TreeDatabase {
        private final Path dbPath = DB_DIR.resolve("tree.db");

        public TreeDatabase initSchema() {
            String createTreeEntries = """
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
            """;

            String createTreeScans = """
                CREATE TABLE IF NOT EXISTS tree_scans (
                    id             INTEGER PRIMARY KEY AUTOINCREMENT,
                    root_path      TEXT    NOT NULL,
                    max_depth      INTEGER,
                    total_files    INTEGER,
                    total_dirs     INTEGER,
                    total_symlinks INTEGER,
                    scanned_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP
                )
            """;

            try (Connection conn = connect();
                 Statement stmt = conn.createStatement()) {
                stmt.execute(createTreeEntries);
                stmt.execute(createTreeScans);
                conn.commit();
            } catch (SQLException e) {
                throw new RuntimeException("Fehler bei der Schema-Erstellung", e);
            }

            logger.info("tree.db Schema initialisiert: " + dbPath);
            return this;
        }

        public void addEntry(String rootPath, String relativePath, String name, String entryType, int depth, String parentPath, int size) {
            String sql = """
                INSERT INTO tree_entries (root_path, relative_path, name, type, depth, parent_path, size)
                VALUES (?,?,?,?,?,?,?)
            """;
            try (Connection conn = connect();
                 PreparedStatement stmt = conn.prepareStatement(sql)) {
                stmt.setString(1, rootPath);
                stmt.setString(2, relativePath);
                stmt.setString(3, name);
                stmt.setString(4, entryType);
                stmt.setInt(5, depth);
                stmt.setString(6, parentPath);
                stmt.setInt(7, size);
                stmt.executeUpdate();
                conn.commit();
            } catch (SQLException e) {
                throw new RuntimeException("Fehler beim Einfügen des Eintrags", e);
            }
        }

        public Path exportCsv(String rootPathFilter) {
            String sql;
            List<Object> params = new ArrayList<>();
            if (rootPathFilter != null) {
                sql = "SELECT * FROM tree_entries WHERE root_path = ?";
                params.add(rootPathFilter);
            } else {
                sql = "SELECT * FROM tree_entries";
            }

            List<String> columnNames;
            List<Map<String, Object>> rows;
            try (Connection conn = connect();
                 PreparedStatement stmt = conn.prepareStatement(sql)) {
                for (int i = 0; i < params.size(); i++) {
                    stmt.setObject(i + 1, params.get(i));
                }
                try (ResultSet rs = stmt.executeQuery()) {
                    ResultSetMetaData metaData = rs.getMetaData();
                    int columnCount = metaData.getColumnCount();
                    columnNames = new ArrayList<>();
                    for (int i = 1; i <= columnCount; i++) {
                        columnNames.add(metaData.getColumnName(i));
                    }

                    rows = new ArrayList<>();
                    while (rs.next()) {
                        Map<String, Object> row = new LinkedHashMap<>();
                        for (String col : columnNames) {
                            row.put(col, rs.getObject(col));
                        }
                        rows.add(row);
                    }
                }
            } catch (SQLException e) {
                throw new RuntimeException("Datenbankfehler beim Export", e);
            }

            if (rows.isEmpty()) {
                logger.info("Keine Tree-Einträge vorhanden — kein CSV erzeugt");
                return null;
            }

            String suffix = rootPathFilter != null ? "_" + rootPathFilter.replace("/", "_") : "_all";
            Path csvPath = WORKSPACE.resolve("export_tree" + suffix + ".csv");
            try (PrintWriter writer = new PrintWriter(Files.newBufferedWriter(csvPath, StandardCharsets.UTF_8))) {
                CSVWriter csvWriter = new CSVWriter(writer);
                csvWriter.writeRow(columnNames);
                for (Map<String, Object> row : rows) {
                    List<String> values = new ArrayList<>();
                    for (String col : columnNames) {
                        Object val = row.get(col);
                        values.add(val != null ? val.toString() : "");
                    }
                    csvWriter.writeRow(values);
                }
            } catch (IOException e) {
                throw new RuntimeException("Schreibfehler beim CSV-Export", e);
            }

            logger.info("Tree-CSV exportiert: " + csvPath + " (" + rows.size() + " Einträge)");
            return csvPath;
        }

        private Connection connect() throws SQLException {
            return DriverManager.getConnection("jdbc:sqlite:" + dbPath);
        }
    }

    private static class CSVWriter {
        private final PrintWriter writer;

        public CSVWriter(PrintWriter writer) {
            this.writer = writer;
        }

        public void writeRow(List<String> values) {
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < values.size(); i++) {
                if (i > 0) sb.append(",");
                String value = values.get(i);
                if (value.contains(",") || value.contains("\"") || value.contains("\n")) {
                    value = "\"" + value.replace("\"", "\"\"") + "\"";
                }
                sb.append(value);
            }
            writer.println(sb.toString());
        }
    }
}
