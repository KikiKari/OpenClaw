#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "e0fd8cd20a239b9cd8a6fa29c2b086fe20881866bec6508a43ec5970c0d50f2b", "source_sha256": "62685d1bad45f2dffb79d4424a8a668a222d4008e157a9d6b51a3e2a1d1d204d", "target_language": "powershell"}
# db_manager.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:scripts/db_manager.py
# auch in: OpenClaw@gateway2:scripts/db_manager.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Workspace Documentation Database Manager

Erstellt und verwaltet docs.db und tree.db im Workspace-Datenbankverzeichnis.
Beide Datenbanken liegen unter $env:OPENCLAW_WORKSPACE/db/.

.VERWENDUNG
    pwsh -File db_manager.ps1

.KONFIGURATION
    OPENCLAW_WORKSPACE (Umgebungsvariable) — Standard: /home/openclaw/.openclaw/workspace
#>

# ---------------------------------------------------------------------------
# Konfiguration
# ---------------------------------------------------------------------------

$global:WORKSPACE = if ($env:OPENCLAW_WORKSPACE) { [System.IO.Path]::GetFullPath($env:OPENCLAW_WORKSPACE) } else { "/home/openclaw/.openclaw/workspace" }
$global:DB_DIR = Join-Path $global:WORKSPACE "db"

# Erlaubte Tabellennamen für Export-Methoden (verhindert SQL-Injection)
$script:_DOCS_EXPORT_TABLES = @("documents", "categories", "symlinks", "skills")
$script:_TREE_EXPORT_TABLES = @("tree_entries", "tree_scans")

# ---------------------------------------------------------------------------
# Logger
# ---------------------------------------------------------------------------

$script:LoggerLevel = "INFO"
function Write-Log {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Message,
        [ValidateSet("DEBUG", "INFO", "WARNING", "ERROR")]
        [string]$Level = "INFO"
    )
    if (@("DEBUG", "INFO", "WARNING", "ERROR").IndexOf($Level) -ge @("DEBUG", "INFO", "WARNING", "ERROR").IndexOf($script:LoggerLevel)) {
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        Write-Host "$timestamp | $Level`8s | db_manager | $Message"
    }
}

# ---------------------------------------------------------------------------
# Hilfsfunktionen
# ---------------------------------------------------------------------------

function Use-DatabaseConnection {
    param(
        [Parameter(Mandatory=$true)]
        [string]$DatabasePath,
        [Parameter(Mandatory=$true)]
        [scriptblock]$Command
    )
    $connection = $null
    try {
        $connection = New-Object System.Data.SQLite.SQLiteConnection("Data Source=$DatabasePath;Version=3;")
        $connection.Open()
        # Row-Faktor: Zugriff per Spaltenname
        $commandObj = New-Object System.Data.SQLite.SQLiteCommand($connection)
        $commandObj.AddRowUpdated({ param($sender, $event) $event.Row.SetValues($event.Row.ItemArray) })
        & $Command $commandObj
    }
    catch {
        Write-Log "Datenbankfehler: $_" -Level "ERROR"
        throw $_
    }
    finally {
        if ($connection -and $connection.State -eq "Open") {
            $connection.Close()
        }
    }
}

# ---------------------------------------------------------------------------
# DocsDatabase
# ---------------------------------------------------------------------------

class DocsDatabase {
    hidden [string]$dbPath

    DocsDatabase() {
        $this.dbPath = Join-Path $global:DB_DIR "docs.db"
    }

    [void] InitSchema() {
        $createTables = @"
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
"@
        Use-DatabaseConnection -DatabasePath $this.dbPath -Command {
            param($cmd)
            $cmd.CommandText = $createTables
            $cmd.ExecuteNonQuery() | Out-Null
        }
        Write-Log "docs.db Schema initialisiert: $($this.dbPath)"
    }

    [DocsDatabase] PopulateFromWorkspace() {
        $categories = @(
            @("main", "Hauptverzeichnis Dateien", 1),
            @("memory", "Memory und Protokolle", 2),
            @("reports", "Berichte und Analysen", 3),
            @("cluster", "Cluster und Infrastruktur", 4),
            @("skills", "Installierte Skills", 5),
            @("websearch", "WebSearch Dokumentationen", 6),
            @("mcp", "MCP Integration", 7),
            @("links", "Symbolische Links", 8)
        )

        $docs = @(
            @("AGENTS.md", "/", "main", "Agent-Konfiguration, Memory-Regeln", "config", $false, $null, "2026-04-11"),
            @("SOUL.md", "/", "main", "Agent-Persönlichkeit und Kernwahrheiten", "config", $false, $null, "2026-04-11"),
            @("IDENTITY.md", "/", "main", "Agent-Name und Eigenschaften", "config", $false, $null, "2026-04-11"),
            @("USER.md", "/", "main", "Benutzerinformationen", "config", $false, $null, "2026-04-11"),
            @("TOOLS.md", "/", "main", "Tool-spezifische Konfigurationen", "config", $false, $null, "2026-04-18"),
            @("MEMORY.md", "/", "main", "Langzeitspeicher, System-Konfiguration", "config", $false, $null, "2026-04-11"),
            @("DOCUMENTATION-INDEX.md", "/", "main", "Übersicht aller Dokumentationen", "doc", $false, $null, "2026-04-18"),
            @("WORKSPACE-INDEX.md", "/", "main", "Symlink zu DOCUMENTATION-INDEX.md", "symlink", $true, "DOCUMENTATION-INDEX.md", "2026-04-18"),
            @("WEBSEARCH_README.md", "websearch/", "websearch", "Schnellstart Guide", "guide", $true, "websearch/WEBSEARCH_README.md", "2026-04-18"),
            @("WEBSEARCH_MCP_GUIDE.md", "websearch/", "websearch", "Vollständige technische Dokumentation", "guide", $true, "websearch/WEBSEARCH_MCP_GUIDE.md", "2026-04-18"),
            @("WEBSEARCH_CONFIG.md", "websearch/", "websearch", "Konfigurations-Referenz", "config", $true, "websearch/WEBSEARCH_CONFIG.md", "2026-04-18"),
            @("WEBSEARCH_PRIORITY_CONFIG.md", "websearch/", "websearch", "Provider-Priorität", "config", $true, "websearch/WEBSEARCH_PRIORITY_CONFIG.md", "2026-04-18"),
            @("WEBSEARCH_SCRIPTS.md", "websearch/", "websearch", "Automation & Scripting", "script", $true, "websearch/WEBSEARCH_SCRIPTS.md", "2026-04-18"),
            @("WEBSEARCH_OPS.md", "websearch/", "websearch", "IT-Operations", "guide", $true, "websearch/WEBSEARCH_OPS.md", "2026-04-18"),
            @("MCP_GUIDE.md", "mcp/", "mcp", "Symlink zu websearch/WEBSEARCH_MCP_GUIDE.md", "symlink", $false, "websearch/WEBSEARCH_MCP_GUIDE.md", "2026-04-18")
        )

        $skills = @(
            @("json-utils", "1.0.0", "installed", "JSON parsing and validation", "skills/json-utils/"),
            @("scripting-utils", "1.0.0", "installed", "Multi-language scripting support", "skills/scripting-utils/"),
            @("tiktok-live-mon", "1.0.0", "installed", "TikTok stream monitoring", "skills/tiktok-live-mon/"),
            @("cluster-management", "1.0.0", "installed", "Cluster topology management", "skills/cluster-management/"),
            @("worker-node", "-", "local", "Worker node configuration", "skills/worker-node/"),
            @("resource-manager", "-", "local", "Resource management", "skills/resource-manager/"),
            @("git-publish-agent", "1.0.0", "local", "Git publishing automation", "skills/git-publish-agent/")
        )

        $symlinks = @(
            @("openclaw.env", "/home/openclaw/.config/openclaw/env", "/", "API-Keys Shortcut"),
            @("openclaw.json", "/home/openclaw/.openclaw/openclaw.json", "/", "Konfig Shortcut"),
            @("links/config/openclaw-env", "/home/openclaw/.config/openclaw/env", "links/config/", "API-Keys"),
            @("links/dotfiles/.tavily", "/home/openclaw/.tavily/", "links/dotfiles/", "Tavily Config"),
            @("links/dotfiles/.claude", "/home/openclaw/.claude/", "links/dotfiles/", "Claude Config"),
            @("links/dotfiles/.mcporter", "/home/openclaw/.mcporter/", "links/dotfiles/", "MCPorter Config"),
            @("links/dotfiles/.ssh", "/home/openclaw/.ssh/", "links/dotfiles/", "SSH Keys")
        )

        Use-DatabaseConnection -DatabasePath $this.dbPath -Command {
            param($cmd)
            $cmd.CommandText = "INSERT OR IGNORE INTO categories (name, description, priority) VALUES (@name, @desc, @prio)"
            $cmd.Parameters.Add("@name", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@desc", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@prio", [System.Data.DbType]::Int32) | Out-Null
            foreach ($row in $categories) {
                $cmd.Parameters["@name"].Value = $row[0]
                $cmd.Parameters["@desc"].Value = $row[1]
                $cmd.Parameters["@prio"].Value = $row[2]
                $cmd.ExecuteNonQuery() | Out-Null
            }

            $cmd.CommandText = "INSERT OR REPLACE INTO documents (name, path, category, description, type, has_symlink, symlink_path, last_update) VALUES (@name, @path, @cat, @desc, @type, @hasSym, @symPath, @lastUpd)"
            $cmd.Parameters.Clear()
            $cmd.Parameters.Add("@name", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@path", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@cat", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@desc", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@type", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@hasSym", [System.Data.DbType]::Boolean) | Out-Null
            $cmd.Parameters.Add("@symPath", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@lastUpd", [System.Data.DbType]::String) | Out-Null
            foreach ($row in $docs) {
                $cmd.Parameters["@name"].Value = $row[0]
                $cmd.Parameters["@path"].Value = $row[1]
                $cmd.Parameters["@cat"].Value = $row[2]
                $cmd.Parameters["@desc"].Value = $row[3]
                $cmd.Parameters["@type"].Value = $row[4]
                $cmd.Parameters["@hasSym"].Value = $row[5]
                $cmd.Parameters["@symPath"].Value = $row[6]
                $cmd.Parameters["@lastUpd"].Value = $row[7]
                $cmd.ExecuteNonQuery() | Out-Null
            }

            $cmd.CommandText = "INSERT OR REPLACE INTO skills (name, version, status, description, path) VALUES (@name, @ver, @status, @desc, @path)"
            $cmd.Parameters.Clear()
            $cmd.Parameters.Add("@name", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@ver", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@status", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@desc", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@path", [System.Data.DbType]::String) | Out-Null
            foreach ($row in $skills) {
                $cmd.Parameters["@name"].Value = $row[0]
                $cmd.Parameters["@ver"].Value = $row[1]
                $cmd.Parameters["@status"].Value = $row[2]
                $cmd.Parameters["@desc"].Value = $row[3]
                $cmd.Parameters["@path"].Value = $row[4]
                $cmd.ExecuteNonQuery() | Out-Null
            }

            $cmd.CommandText = "INSERT OR REPLACE INTO symlinks (name, target, source_path, description) VALUES (@name, @target, @source, @desc)"
            $cmd.Parameters.Clear()
            $cmd.Parameters.Add("@name", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@target", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@source", [System.Data.DbType]::String) | Out-Null
            $cmd.Parameters.Add("@desc", [System.Data.DbType]::String) | Out-Null
            foreach ($row in $symlinks) {
                $cmd.Parameters["@name"].Value = $row[0]
                $cmd.Parameters["@target"].Value = $row[1]
                $cmd.Parameters["@source"].Value = $row[2]
                $cmd.Parameters["@desc"].Value = $row[3]
                $cmd.ExecuteNonQuery() | Out-Null
            }
        }

        Write-Log "docs.db befüllt: $($docs.Count) Dokumente, $($skills.Count) Skills, $($symlinks.Count) Symlinks"
        return $this
    }

    hidden [void] ValidateTableName([string]$table, [string[]]$allowed) {
        if ($table -notin $allowed) {
            $allowedSorted = $allowed | Sort-Object
            throw "Ungültiger Tabellenname: '$table'. Erlaubt: $allowedSorted"
        }
    }

    [System.IO.FileInfo] ExportCsv([string]$table) {
        $this.ValidateTableName($table, $script:_DOCS_EXPORT_TABLES)

        $rows = @()
        $columns = @()
        Use-DatabaseConnection -DatabasePath $this.dbPath -Command {
            param($cmd)
            $cmd.CommandText = "SELECT * FROM [$table]"
            $reader = $cmd.ExecuteReader()
            $schema = $reader.GetSchemaTable()
            $columns = $schema.Rows | ForEach-Object { $_.ColumnName }
            while ($reader.Read()) {
                $row = @()
                for ($i = 0; $i -lt $reader.FieldCount; $i++) {
                    $row += $reader.GetValue($i)
                }
                $rows += ,$row
            }
            $reader.Close()
        }

        if ($rows.Count -eq 0) {
            Write-Log "Tabelle '$table' ist leer — kein CSV erzeugt"
            return $null
        }

        $csvPath = Join-Path $global:WORKSPACE "export_$table.csv"
        $header = $columns -join ","
        $lines = @($header)
        foreach ($row in $rows) {
            $escaped = $row | ForEach-Object {
                if ($_ -eq $null) { "" }
                elseif ($_ -is [string] -and ($_ -match ',' -or $_ -match '"' -or $_ -match "`n")) { """$($_ -replace '"', '""')""" }
                else { $_ }
            }
            $lines += ($escaped -join ",")
        }
        $lines | Out-File -FilePath $csvPath -Encoding utf8 -Force

        Write-Log "CSV exportiert: $csvPath ($($rows.Count) Zeilen)"
        return Get-Item $csvPath
    }

    [System.IO.FileInfo] ExportJson([string]$table) {
        $this.ValidateTableName($table, $script:_DOCS_EXPORT_TABLES)

        $rows = @()
        Use-DatabaseConnection -DatabasePath $this.dbPath -Command {
            param($cmd)
            $cmd.CommandText = "SELECT * FROM [$table]"
            $reader = $cmd.ExecuteReader()
            $schema = $reader.GetSchemaTable()
            $columns = $schema.Rows | ForEach-Object { $_.ColumnName }
            while ($reader.Read()) {
                $obj = @{}
                for ($i = 0; $i -lt $reader.FieldCount; $i++) {
                    $colName = $columns[$i]
                    $value = $reader.GetValue($i)
                    if ($value -eq [DBNull]::Value) { $value = $null }
                    $obj[$colName] = $value
                }
                $rows += $obj
            }
            $reader.Close()
        }

        if ($rows.Count -eq 0) {
            Write-Log "Tabelle '$table' ist leer — kein JSON erzeugt"
            return $null
        }

        $jsonPath = Join-Path $global:WORKSPACE "export_$table.json"
        $json = $rows | ConvertTo-Json -Depth 2 -Compress:$false
        # Ensure ASCII is not forced and use UTF8
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
        [System.IO.File]::WriteAllBytes($jsonPath, $bytes)

        Write-Log "JSON exportiert: $jsonPath ($($rows.Count) Einträge)"
        return Get-Item $jsonPath
    }
}

# ---------------------------------------------------------------------------
# TreeDatabase
# ---------------------------------------------------------------------------

class TreeDatabase {
    hidden [string]$dbPath

    TreeDatabase() {
        $this.dbPath = Join-Path $global:DB_DIR "tree.db"
    }

    [void] InitSchema() {
        $createTables = @"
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
"@
        Use-DatabaseConnection -DatabasePath $this.dbPath -Command {
            param($cmd)
            $cmd.CommandText = $createTables
            $cmd.ExecuteNonQuery() | Out-Null
        }
        Write-Log "tree.db Schema initialisiert: $($this.dbPath)"
    }

    [void] AddEntry(
        [string]$rootPath,
        [string]$relativePath,
        [string]$name,
        [string]$entryType,
        [int]$depth,
        [string]$parentPath,
        [int]$size = 0
    ) {
        Use-DatabaseConnection -DatabasePath $this.dbPath -Command {
            param($cmd)
            $cmd.CommandText = "INSERT INTO tree_entries (root_path, relative_path, name, type, depth, parent_path, size) VALUES (@root, @rel, @name, @type, @depth, @parent, @size)"
            $cmd.Parameters.Add("@root", [System.Data.DbType]::String).Value = $rootPath
            $cmd.Parameters.Add("@rel", [System.Data.DbType]::String).Value = $relativePath
            $cmd.Parameters.Add("@name", [System.Data.DbType]::String).Value = $name
            $cmd.Parameters.Add("@type", [System.Data.DbType]::String).Value = $entryType
            $cmd.Parameters.Add("@depth", [System.Data.DbType]::Int32).Value = $depth
            $cmd.Parameters.Add("@parent", [System.Data.DbType]::String).Value = $parentPath
            $cmd.Parameters.Add("@size", [System.Data.DbType]::Int64).Value = $size
            $cmd.ExecuteNonQuery() | Out-Null
        }
    }

    [System.IO.FileInfo] ExportCsv([string]$rootPathFilter = $null) {
        $rows = @()
        $columns = @()
        Use-DatabaseConnection -DatabasePath $this.dbPath -Command {
            param($cmd)
            if ($rootPathFilter) {
                $cmd.CommandText = "SELECT * FROM tree_entries WHERE root_path = @root"
                $cmd.Parameters.Add("@root", [System.Data.DbType]::String).Value = $rootPathFilter
            } else {
                $cmd.CommandText = "SELECT * FROM tree_entries"
            }
            $reader = $cmd.ExecuteReader()
            $schema = $reader.GetSchemaTable()
            $columns = $schema.Rows | ForEach-Object { $_.ColumnName }
            while ($reader.Read()) {
                $row = @()
                for ($i = 0; $i -lt $reader.FieldCount; $i++) {
                    $row += $reader.GetValue($i)
                }
                $rows += ,$row
            }
            $reader.Close()
        }

        if ($rows.Count -eq 0) {
            Write-Log "Keine Tree-Einträge vorhanden — kein CSV erzeugt"
            return $null
        }

        $suffix = if ($rootPathFilter) { "_$($rootPathFilter -replace '/', '_')" } else { "_all" }
        $csvPath = Join-Path $global:WORKSPACE "export_tree$suffix.csv"
        $header = $columns -join ","
        $lines = @($header)
        foreach ($row in $rows) {
            $escaped = $row | ForEach-Object {
                if ($_ -eq $null) { "" }
                elseif ($_ -is [string] -and ($_ -match ',' -or $_ -match '"' -or $_ -match "`n")) { """$($_ -replace '"', '""')""" }
                else { $_ }
            }
            $lines += ($escaped -join ",")
        }
        $lines | Out-File -FilePath $csvPath -Encoding utf8 -Force

        Write-Log "Tree-CSV exportiert: $csvPath ($($rows.Count) Einträge)"
        return Get-Item $csvPath
    }
}

# ---------------------------------------------------------------------------
# Einstiegspunkt
# ---------------------------------------------------------------------------

function main {
    Write-Host "=" * 60
    Write-Host "WORKSPACE DATABASE MANAGER"
    Write-Host "=" * 60

    # DB-Verzeichnis anlegen
    try {
        if (-not (Test-Path $global:DB_DIR)) {
            New-Item -ItemType Directory -Path $global:DB_DIR -Force | Out-Null
        }
        Write-Log "DB-Verzeichnis: $global:DB_DIR"
    }
    catch {
        Write-Log "DB-Verzeichnis konnte nicht erstellt werden: $_" -Level "ERROR"
        exit 1
    }

    # docs.db aufbauen
    $docsDb = [DocsDatabase]::new()
    $docsDb.InitSchema()
    $docsDb.PopulateFromWorkspace()

    # Exporte
    Write-Host "`n--- Exporte docs.db ---"
    foreach ($table in @("documents", "skills", "symlinks")) {
        $docsDb.ExportCsv($table)
    }
    $docsDb.ExportJson("documents")

    # tree.db aufbauen
    Write-Host "`n--- tree.db Initialisierung ---"
    $treeDb = [TreeDatabase]::new()
    $treeDb.InitSchema()
    Write-Log "Tree-Daten werden via tree.py Script befüllt"

    Write-Host "`n" + "=" * 60
    Write-Host "DATENBANKEN BEREIT"
    Write-Host "=" * 60
    Write-Host "`nDatenbanken: $global:DB_DIR/"
    Write-Host "Exporte:     $global:WORKSPACE/"
}

# Ausführung
main
