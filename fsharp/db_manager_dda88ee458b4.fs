// abstraction-provenance: {"artifact_sha256": "bc19ece323d1d5b815f4fc0ace9d8ffdb498133ea559eeba820e80f51a621225", "source_sha256": "62685d1bad45f2dffb79d4424a8a668a222d4008e157a9d6b51a3e2a1d1d204d", "target_language": "fsharp"}
// db_manager.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:scripts/db_manager.py
// auch in: OpenClaw@gateway2:scripts/db_manager.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Workspace Documentation Database Manager
//
// Erstellt und verwaltet docs.db und tree.db im Workspace-Datenbankverzeichnis.
// Beide Datenbanken liegen unter $OPENCLAW_WORKSPACE/db/.
//
// Verwendung:
//     dotnet run
//
// Konfiguration:
//     OPENCLAW_WORKSPACE (Umgebungsvariable) — Standard: /home/openclaw/.openclaw/workspace

open System
open System.Data.SQLite
open System.IO
open System.Collections.Generic
open Newtonsoft.Json

// ---------------------------------------------------------------------------
// Konfiguration
// ---------------------------------------------------------------------------

let WORKSPACE = 
    match Environment.GetEnvironmentVariable("OPENCLAW_WORKSPACE") with
    | null -> Path.Combine("/home/openclaw/.openclaw/workspace")
    | path -> path
    |> Path.GetFullPath

let DB_DIR = Path.Combine(WORKSPACE, "db")

// Erlaubte Tabellennamen für Export-Methoden (verhindert SQL-Injection)
let _DOCS_EXPORT_TABLES = set ["documents"; "categories"; "symlinks"; "skills"]
let _TREE_EXPORT_TABLES = set ["tree_entries"; "tree_scans"]

// ---------------------------------------------------------------------------
// Logger (vereinfacht)
// ---------------------------------------------------------------------------

type LogLevel = INFO | WARN | ERROR

let log (level: LogLevel) (msg: string) =
    let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
    let levelStr = match level with | INFO -> "INFO" | WARN -> "WARN" | ERROR -> "ERROR"
    printfn "%s | %-8s | db_manager | %s" timestamp levelStr msg

let logger = 
    { new obj() with
        member _.info msg = log INFO msg
        member _.warn msg = log WARN msg
        member _.error msg = log ERROR msg }

// ---------------------------------------------------------------------------
// Hilfsfunktionen
// ---------------------------------------------------------------------------

let inline using (disposable: #IDisposable) (f: _ -> _) = 
    try f disposable
    finally 
        if not (isNull disposable) then disposable.Dispose()

let executeNonQuery (conn: SQLiteConnection) (sql: string) (parameters: obj[]) =
    use cmd = new SQLiteCommand(sql, conn)
    if parameters <> null then
        parameters |> Array.iter (fun p -> cmd.Parameters.Add(p) |> ignore)
    cmd.ExecuteNonQuery() |> ignore

let executeQuery (conn: SQLiteConnection) (sql: string) (parameters: obj[]) =
    use cmd = new SQLiteCommand(sql, conn)
    if parameters <> null then
        parameters |> Array.iter (fun p -> cmd.Parameters.Add(p) |> ignore)
    use reader = cmd.ExecuteReader()
    let results = ResizeArray<Dictionary<string, obj>>()
    while reader.Read() do
        let row = Dictionary<string, obj>()
        for i = 0 to reader.FieldCount - 1 do
            row.[reader.GetName(i)] <- reader.GetValue(i)
        results.Add(row)
    results

// ---------------------------------------------------------------------------
// DocsDatabase
// ---------------------------------------------------------------------------

type DocsDatabase(dbPath: string) =
    new() = DocsDatabase(Path.Combine(DB_DIR, "docs.db"))

    let getConnectionString() = sprintf "Data Source=%s;Version=3;" dbPath

    member _.InitSchema() =
        use conn = new SQLiteConnection(getConnectionString())
        conn.Open()

        // documents
        executeNonQuery conn """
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
        """ null

        // categories
        executeNonQuery conn """
            CREATE TABLE IF NOT EXISTS categories (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    UNIQUE NOT NULL,
                description TEXT,
                priority    INTEGER DEFAULT 0
            )
        """ null

        // symlinks
        executeNonQuery conn """
            CREATE TABLE IF NOT EXISTS symlinks (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    NOT NULL,
                target      TEXT    NOT NULL,
                source_path TEXT    NOT NULL,
                description TEXT,
                created_at  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        """ null

        // skills
        executeNonQuery conn """
            CREATE TABLE IF NOT EXISTS skills (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                name        TEXT    NOT NULL,
                version     TEXT,
                status      TEXT    CHECK(status IN ('installed', 'local', 'published')),
                description TEXT,
                path        TEXT
            )
        """ null

        logger.info (sprintf "docs.db Schema initialisiert: %s" dbPath)
        ()

    member _.PopulateFromWorkspace() =
        use conn = new SQLiteConnection(getConnectionString())
        conn.Open()

        let categories = [
            ("main",      "Hauptverzeichnis Dateien",        1)
            ("memory",    "Memory und Protokolle",           2)
            ("reports",   "Berichte und Analysen",           3)
            ("cluster",   "Cluster und Infrastruktur",       4)
            ("skills",    "Installierte Skills",             5)
            ("websearch", "WebSearch Dokumentationen",       6)
            ("mcp",       "MCP Integration",                 7)
            ("links",     "Symbolische Links",               8)
        ]

        let docs = [
            ("AGENTS.md",             "/", "main", "Agent-Konfiguration, Memory-Regeln",      "config",  false, null,                          "2026-04-11")
            ("SOUL.md",               "/", "main", "Agent-Persönlichkeit und Kernwahrheiten", "config",  false, null,                          "2026-04-11")
            ("IDENTITY.md",           "/", "main", "Agent-Name und Eigenschaften",            "config",  false, null,                          "2026-04-11")
            ("USER.md",               "/", "main", "Benutzerinformationen",                   "config",  false, null,                          "2026-04-11")
            ("TOOLS.md",              "/", "main", "Tool-spezifische Konfigurationen",        "config",  false, null,                          "2026-04-18")
            ("MEMORY.md",             "/", "main", "Langzeitspeicher, System-Konfiguration",  "config",  false, null,                          "2026-04-11")
            ("DOCUMENTATION-INDEX.md","/", "main", "Übersicht aller Dokumentationen",         "doc",     false, null,                          "2026-04-18")
            ("WORKSPACE-INDEX.md",    "/", "main", "Symlink zu DOCUMENTATION-INDEX.md",       "symlink", true,  "DOCUMENTATION-INDEX.md",      "2026-04-18")
            ("WEBSEARCH_README.md",        "websearch/", "websearch", "Schnellstart Guide",                    "guide",  true, "websearch/WEBSEARCH_README.md",          "2026-04-18")
            ("WEBSEARCH_MCP_GUIDE.md",     "websearch/", "websearch", "Vollständige technische Dokumentation", "guide",  true, "websearch/WEBSEARCH_MCP_GUIDE.md",       "2026-04-18")
            ("WEBSEARCH_CONFIG.md",        "websearch/", "websearch", "Konfigurations-Referenz",               "config", true, "websearch/WEBSEARCH_CONFIG.md",          "2026-04-18")
            ("WEBSEARCH_PRIORITY_CONFIG.md","websearch/","websearch", "Provider-Priorität",                    "config", true, "websearch/WEBSEARCH_PRIORITY_CONFIG.md", "2026-04-18")
            ("WEBSEARCH_SCRIPTS.md",       "websearch/", "websearch", "Automation & Scripting",                "script", true, "websearch/WEBSEARCH_SCRIPTS.md",         "2026-04-18")
            ("WEBSEARCH_OPS.md",           "websearch/", "websearch", "IT-Operations",                         "guide",  true, "websearch/WEBSEARCH_OPS.md",             "2026-04-18")
            ("MCP_GUIDE.md",               "mcp/",       "mcp",       "Symlink zu websearch/WEBSEARCH_MCP_GUIDE.md","symlink",false,"websearch/WEBSEARCH_MCP_GUIDE.md",  "2026-04-18")
        ]

        let skills = [
            ("json-utils",          "1.0.0", "installed", "JSON parsing and validation",      "skills/json-utils/")
            ("scripting-utils",     "1.0.0", "installed", "Multi-language scripting support", "skills/scripting-utils/")
            ("tiktok-live-mon",     "1.0.0", "installed", "TikTok stream monitoring",         "skills/tiktok-live-mon/")
            ("cluster-management",  "1.0.0", "installed", "Cluster topology management",      "skills/cluster-management/")
            ("worker-node",         "-",     "local",     "Worker node configuration",        "skills/worker-node/")
            ("resource-manager",    "-",     "local",     "Resource management",              "skills/resource-manager/")
            ("git-publish-agent",   "1.0.0", "local",     "Git publishing automation",        "skills/git-publish-agent/")
        ]

        let symlinks = [
            ("openclaw.env",               "/home/openclaw/.config/openclaw/env",  "/",             "API-Keys Shortcut")
            ("openclaw.json",              "/home/openclaw/.openclaw/openclaw.json","/",             "Konfig Shortcut")
            ("links/config/openclaw-env",  "/home/openclaw/.config/openclaw/env",  "links/config/", "API-Keys")
            ("links/dotfiles/.tavily",     "/home/openclaw/.tavily/",              "links/dotfiles/","Tavily Config")
            ("links/dotfiles/.claude",     "/home/openclaw/.claude/",              "links/dotfiles/","Claude Config")
            ("links/dotfiles/.mcporter",   "/home/openclaw/.mcporter/",            "links/dotfiles/","MCPorter Config")
            ("links/dotfiles/.ssh",        "/home/openclaw/.ssh/",                 "links/dotfiles/","SSH Keys")
        ]

        // Insert categories
        for (name, desc, prio) in categories do
            executeNonQuery conn "INSERT OR IGNORE INTO categories (name, description, priority) VALUES (@name, @desc, @prio)" 
                [| box name; box desc; box prio |]

        // Insert documents
        for (name, path, cat, desc, typ, hasSym, symPath, lastUpd) in docs do
            executeNonQuery conn """
                INSERT OR REPLACE INTO documents 
                (name, path, category, description, type, has_symlink, symlink_path, last_update) 
                VALUES (@name, @path, @cat, @desc, @typ, @hasSym, @symPath, @lastUpd)
            """ [| box name; box path; box cat; box desc; box typ; box hasSym; box (defaultArg symPath DBNull.Value); box lastUpd |]

        // Insert skills
        for (name, ver, stat, desc, p) in skills do
            executeNonQuery conn """
                INSERT OR REPLACE INTO skills 
                (name, version, status, description, path) 
                VALUES (@name, @ver, @stat, @desc, @path)
            """ [| box name; box ver; box stat; box desc; box p |]

        // Insert symlinks
        for (name, target, srcPath, desc) in symlinks do
            executeNonQuery conn """
                INSERT OR REPLACE INTO symlinks 
                (name, target, source_path, description) 
                VALUES (@name, @target, @srcPath, @desc)
            """ [| box name; box target; box srcPath; box desc |]

        logger.info (sprintf "docs.db befüllt: %d Dokumente, %d Skills, %d Symlinks" docs.Length skills.Length symlinks.Length)

    member private _.ValidateTableName(table: string, allowed: Set<string>) =
        if not (allowed.Contains(table)) then
            let allowedList = allowed |> Set.toList |> List.sort
            failwith (sprintf "Ungültiger Tabellenname: '%s'. Erlaubt: %A" table allowedList)

    member _.ExportCsv(table: string) =
        let connStr = getConnectionString()
        use conn = new SQLiteConnection(connStr)
        conn.Open()

        _.ValidateTableName(table, _DOCS_EXPORT_TABLES)

        let results = executeQuery conn (sprintf "SELECT * FROM %s" table) null
        
        if results.Count = 0 then
            logger.info (sprintf "Tabelle '%s' ist leer — kein CSV erzeugt" table)
            None
        else
            let csvPath = Path.Combine(WORKSPACE, sprintf "export_%s.csv" table)
            use writer = new StreamWriter(csvPath, false, Text.Encoding.UTF8)
            
            // Header
            let headers = results.[0].Keys |> Seq.toArray
            writer.WriteLine(String.Join(",", headers))
            
            // Data
            for row in results do
                let values = headers |> Array.map (fun h -> 
                    match row.TryGetValue(h) with
                    | (true, v) when v = null || (v :? DBNull) -> ""
                    | (true, v) -> v.ToString().Replace("\"", "\"\"")
                    | _ -> "")
                writer.WriteLine(String.Join(",", values |> Array.map (fun v -> sprintf "\"%s\"" v)))
            
            logger.info (sprintf "CSV exportiert: %s (%d Zeilen)" csvPath results.Count)
            Some(Path.GetFullPath(csvPath))

    member _.ExportJson(table: string) =
        let connStr = getConnectionString()
        use conn = new SQLiteConnection(connStr)
        conn.Open()

        _.ValidateTableName(table, _DOCS_EXPORT_TABLES)

        let results = executeQuery conn (sprintf "SELECT * FROM %s" table) null
        
        if results.Count = 0 then
            logger.info (sprintf "Tabelle '%s' ist leer — kein JSON erzeugt" table)
            None
        else
            let jsonPath = Path.Combine(WORKSPACE, sprintf "export_%s.json" table)
            let jsonData = JsonConvert.SerializeObject(results, Formatting.Indented)
            File.WriteAllText(jsonPath, jsonData, Text.Encoding.UTF8)
            
            logger.info (sprintf "JSON exportiert: %s (%d Einträge)" jsonPath results.Count)
            Some(Path.GetFullPath(jsonPath))

// ---------------------------------------------------------------------------
// TreeDatabase
// ---------------------------------------------------------------------------

type TreeDatabase(dbPath: string) =
    new() = TreeDatabase(Path.Combine(DB_DIR, "tree.db"))

    let getConnectionString() = sprintf "Data Source=%s;Version=3;" dbPath

    member _.InitSchema() =
        use conn = new SQLiteConnection(getConnectionString())
        conn.Open()

        // tree_entries
        executeNonQuery conn """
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
        """ null

        // tree_scans
        executeNonQuery conn """
            CREATE TABLE IF NOT EXISTS tree_scans (
                id             INTEGER PRIMARY KEY AUTOINCREMENT,
                root_path      TEXT    NOT NULL,
                max_depth      INTEGER,
                total_files    INTEGER,
                total_dirs     INTEGER,
                total_symlinks INTEGER,
                scanned_at     TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        """ null

        logger.info (sprintf "tree.db Schema initialisiert: %s" dbPath)

    member _.AddEntry(rootPath: string, relativePath: string, name: string, entryType: string, depth: int, parentPath: string, size: int) =
        use conn = new SQLiteConnection(getConnectionString())
        conn.Open()

        executeNonQuery conn """
            INSERT INTO tree_entries
            (root_path, relative_path, name, type, depth, parent_path, size)
            VALUES (@rootPath, @relativePath, @name, @entryType, @depth, @parentPath, @size)
        """ [| box rootPath; box relativePath; box name; box entryType; box depth; box parentPath; box size |]

    member _.ExportCsv(?rootPathFilter: string) =
        let connStr = getConnectionString()
        use conn = new SQLiteConnection(connStr)
        conn.Open()

        let sql, parameters = 
            match rootPathFilter with
            | Some filter -> "SELECT * FROM tree_entries WHERE root_path = @filter", [| box filter |]
            | None -> "SELECT * FROM tree_entries", null

        let results = executeQuery conn sql parameters
        
        if results.Count = 0 then
            logger.info "Keine Tree-Einträge vorhanden — kein CSV erzeugt"
            None
        else
            let suffix = 
                match rootPathFilter with
                | Some filter -> "_" + (filter.Replace("/", "_"))
                | None -> "_all"
            
            let csvPath = Path.Combine(WORKSPACE, sprintf "export_tree%s.csv" suffix)
            use writer = new StreamWriter(csvPath, false, Text.Encoding.UTF8)
            
            // Header
            let headers = results.[0].Keys |> Seq.toArray
            writer.WriteLine(String.Join(",", headers))
            
            // Data
            for row in results do
                let values = headers |> Array.map (fun h -> 
                    match row.TryGetValue(h) with
                    | (true, v) when v = null || (v :? DBNull) -> ""
                    | (true, v) -> v.ToString().Replace("\"", "\"\"")
                    | _ -> "")
                writer.WriteLine(String.Join(",", values |> Array.map (fun v -> sprintf "\"%s\"" v)))
            
            logger.info (sprintf "Tree-CSV exportiert: %s (%d Einträge)" csvPath results.Count)
            Some(Path.GetFullPath(csvPath))

// ---------------------------------------------------------------------------
// Einstiegspunkt
// ---------------------------------------------------------------------------

[<EntryPoint>]
let main argv =
    printfn "%s" ("=" + String.replicate 59 "=")
    printfn "WORKSPACE DATABASE MANAGER"
    printfn "%s" ("=" + String.replicate 59 "=")

    // DB-Verzeichnis hier (nicht auf Modulebene) anlegen
    try
        Directory.CreateDirectory(DB_DIR) |> ignore
        logger.info (sprintf "DB-Verzeichnis: %s" DB_DIR)
    with
    | ex ->
        logger.error (sprintf "DB-Verzeichnis konnte nicht erstellt werden: %s" ex.Message)
        exit 1

    // docs.db aufbauen
    let docsDb = DocsDatabase()
    docsDb.InitSchema()
    docsDb.PopulateFromWorkspace()

    // Exporte
    printfn "\n--- Exporte docs.db ---"
    for table in ["documents"; "skills"; "symlinks"] do
        docsDb.ExportCsv(table) |> ignore
    docsDb.ExportJson("documents") |> ignore

    // tree.db aufbauen (Daten kommen via tree.py Script)
    printfn "\n--- tree.db Initialisierung ---"
    let treeDb = TreeDatabase()
    treeDb.InitSchema()
    logger.info "Tree-Daten werden via tree.py Script befüllt"

    printfn "\n%s" ("=" + String.replicate 59 "=")
    printfn "DATENBANKEN BEREIT"
    printfn "%s" ("=" + String.replicate 59 "=")
    printfn "\nDatenbanken: %s/" DB_DIR
    printfn "Exporte:     %s/" WORKSPACE

    0
