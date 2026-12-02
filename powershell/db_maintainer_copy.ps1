#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "265453853752e26703d4d720796311eeb002fb49b5b788ae4e6a16b28f489ade", "source_sha256": "0e331fcce8e53114bd811a13976aac289aa7bb7dfc0cd5e0656ade58fb6555c7", "target_language": "powershell"}
# db_maintainer_copy.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway2:db_maintainer_copy.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    Database Maintainer Sub-Agent
.DESCRIPTION
    Automated database maintenance with 30min checks, hourly backups (3 days retention),
    band tree command execution for important/openclaw-tree.txt
#>

# --- Konfiguration ---
$WORKSPACE = Get-Location
$DB_DIR = Join-Path $WORKSPACE "db"
$BACKUP_DIR = Join-Path $DB_DIR "backups"
$LOG_DIR = Join-Path $WORKSPACE "logs/db-maintainer"
$IMPORTANT_DIR = Join-Path $WORKSPACE "important"

# Verzeichnisse erstellen
@($BACKUP_DIR, $LOG_DIR) | ForEach-Object {
    if (-not (Test-Path $_)) {
        New-Item -ItemType Directory -Path $_ | Out-Null
    }
}

# --- Logger-Klasse ---
class Logger {
    [System.IO.FileInfo] $Logfile
    hidden [string] $LevelPrefix = @{
        'INFO'  = '[INFO]'
        'WARN'  = '[WARN]'
        'ERROR' = '[ERROR]'
    }

    Logger() {
        $today = Get-Date -Format 'yyyy-MM-dd'
        $this.Logfile = Join-Path $script:LOG_DIR "$today.log"
    }

    [void] Log([string] $Level, [string] $Message) {
        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $line = "[$timestamp] [$Level] $Message"
        Write-Host $line
        Add-Content -Path $this.Logfile -Value $line
    }

    [void] Info([string] $msg) { $this.Log('INFO', $msg) }
    [void] Warn([string] $msg) { $this.Log('WARN', $msg) }
    [void] Error([string] $msg) { $this.Log('ERROR', $msg) }
}

# --- DatabaseMaintainer-Klasse ---
class DatabaseMaintainer {
    [Logger] $Logger
    [string] $StateFile
    [int] $RetentionDays = 3

    DatabaseMaintainer() {
        $this.Logger = [Logger]::new()
        $this.StateFile = Join-Path $script:DB_DIR "maintainer_state.json"
    }

    [hashtable] LoadState() {
        if (Test-Path $this.StateFile) {
            try {
                $content = Get-Content -Raw -Path $this.StateFile | ConvertFrom-Json -AsHashtable
                return $content
            } catch {
                return @{
                    last_check       = $null
                    last_backup      = $null
                    last_tree_update = $null
                    file_hashes      = @{}
                }
            }
        }
        return @{
            last_check       = $null
            last_backup      = $null
            last_tree_update = $null
            file_hashes      = @{}
        }
    }

    [void] SaveState([hashtable] $state) {
        $state | ConvertTo-Json -Depth 10 | Set-Content -Path $this.StateFile -Encoding utf8
    }

    [string] GetFileHash([string] $filepath) {
        try {
            $hash = Get-FileHash -Path $filepath -Algorithm MD5 -ErrorAction Stop
            return $hash.Hash
        } catch {
            return $null
        }
    }

    [string] RunTreeCommand() {
        try {
            $result = & tree -a -L 6 $script:WORKSPACE 2>&1
            if ($LASTEXITCODE -eq 0) {
                $this.Logger.Info("tree -a -L 6 erfolgreich ausgeführt")
                return $result -join "`n"
            } else {
                $this.Logger.Error("tree command fehlgeschlagen: $result")
                return $null
            }
        } catch {
            $this.Logger.Error("tree command Exception: $_")
            return $null
        }
    }

    [bool] UpdateTreeFile([string] $treeOutput) {
        if ([string]::IsNullOrWhiteSpace($treeOutput)) {
            return $false
        }

        $treeFile = Join-Path $script:IMPORTANT_DIR "openclaw-tree.txt"
        $header = @"
# OpenClaw Workspace Tree
# Generiert: $(Get-Date -Format 'o')
# Befehl: tree -a -L 6 $script:WORKSPACE
# Diese Datei wird automatisch von db-maintainer aktualisiert

"@

        try {
            $header + $treeOutput | Set-Content -Path $treeFile -Encoding utf8
            $this.Logger.Info("openclaw-tree.txt aktualisiert: $treeFile")
            return $true
        } catch {
            $this.Logger.Error("Fehler beim Schreiben von openclaw-tree.txt: $_")
            return $false
        }
    }

    [array] ScanDocumentations() {
        $docs = @()

        $patterns = @('*.md', '**/*.md')
        foreach ($pattern in $patterns) {
            $mdFiles = Get-ChildItem -Path $script:WORKSPACE -Filter $pattern -File -ErrorAction SilentlyContinue
            foreach ($mdFile in $mdFiles) {
                $relativePath = $mdFile.FullName.Replace("$script:WORKSPACE\", '') -replace '\\', '/'
                if (-not ($relativePath -like '*db/backups*' -or $relativePath -like '*node_modules*')) {
                    $docs += @{
                        path  = $relativePath
                        hash  = $this.GetFileHash($mdFile.FullName)
                        mtime = $mdFile.LastWriteTimeUtc.ToFileTime()
                    }
                }
            }
        }

        return $docs
    }

    [array] CheckForChanges([hashtable] $state) {
        $currentDocs = $this.ScanDocumentations()
        $changes = @()
        $currentHashes = @{}

        foreach ($doc in $currentDocs) {
            $path = $doc.path
            $currentHashes[$path] = $doc.hash

            if (-not $state.file_hashes.ContainsKey($path)) {
                $changes += "NEW: $path"
            } elseif ($state.file_hashes[$path] -ne $doc.hash) {
                $changes += "CHANGED: $path"
            }
        }

        foreach ($oldPath in $state.file_hashes.Keys) {
            if (-not $currentHashes.ContainsKey($oldPath)) {
                $changes += "DELETED: $oldPath"
            }
        }

        return $changes, $currentHashes
    }

    [bool] UpdateDatabases() {
        try {
            $scriptPath = Join-Path $script:WORKSPACE "scripts/update_docs_db.py"
            $result = & python3 $scriptPath 2>&1
            if ($LASTEXITCODE -eq 0) {
                $this.Logger.Info("docs.db aktualisiert")
                return $true
            } else {
                $this.Logger.Error("DB-Update fehlgeschlagen: $result")
                return $false
            }
        } catch {
            $this.Logger.Error("DB-Update Exception: $_")
            return $false
        }
    }

    [bool] UpdateTreeDbV2() {
        try {
            $scriptPath = Join-Path $script:WORKSPACE "scripts/tree_indexer_v2.py"
            $result = & python3 $scriptPath 2>&1
            if ($LASTEXITCODE -eq 0) {
                $this.Logger.Info("tree.db v2 aktualisiert")
                return $true
            } else {
                $this.Logger.Error("Tree-DB v2 fehlgeschlagen: $result")
                return $false
            }
        } catch {
            $this.Logger.Error("Tree-DB v2 Exception: $_")
            return $false
        }
    }

    [string] CreateBackup() {
        $timestamp = Get-Date -Format 'yyyy-MM-dd_HH-mm'

        foreach ($dbName in @('docs.db', 'tree.db')) {
            $source = Join-Path $script:DB_DIR $dbName
            if (Test-Path $source) {
                $backupName = "$timestamp`_$dbName.bak"
                $backupPath = Join-Path $script:BACKUP_DIR $backupName
                Copy-Item -Path $source -Destination $backupPath -Force
                $this.Logger.Info("Backup erstellt: $backupName")
            }
        }

        return $timestamp
    }

    [int] CleanupOldBackups() {
        $cutoff = (Get-Date).AddDays(-$this.RetentionDays)
        $deleted = 0

        foreach ($dbName in @('docs.db', 'tree.db')) {
            $backups = Get-ChildItem -Path $script:BACKUP_DIR -Filter "*_$dbName.bak" -File -ErrorAction SilentlyContinue
            foreach ($backup in $backups) {
                try {
                    $parts = $backup.Name -split '_'
                    $dateStr = $parts[0]
                    $timeStr = $parts[1]
                    $backupTime = [datetime]::ParseExact("$dateStr`_$timeStr", 'yyyy-MM-dd_HH-mm', $null)
                    
                    if ($backupTime -lt $cutoff) {
                        $backup.Delete()
                        $deleted++
                        $this.Logger.Info("Altes Backup gelöscht: $($backup.Name)")
                    }
                } catch {
                    $this.Logger.Warn("Konnte Backup-Datum nicht parsen: $($backup.Name)")
                }
            }
        }

        if ($deleted -eq 0) {
            $this.Logger.Info("Keine alten Backups zum Löschen")
        } else {
            $this.Logger.Info("$deleted alte Backups gelöscht (< 3 Tage)")
        }

        return $deleted
    }

    [void] RunCycle() {
        $this.Logger.Info("=" * 60)
        $this.Logger.Info("DB MAINTAINER CYCLE START")
        $this.Logger.Info("=" * 60)

        $state = $this.LoadState()

        # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        $this.Logger.Info("Führe tree -a -L 6 aus...")
        $treeOutput = $this.RunTreeCommand()
        if ($treeOutput) {
            $this.UpdateTreeFile($treeOutput)
            $state.last_tree_update = Get-Date -Format 'o'
        }

        # 2. tree.db aktualisieren (intern v2)
        $this.Logger.Info("Aktualisiere tree.db v2...")
        $this.UpdateTreeDbV2() | Out-Null

        # 3. Änderungen prüfen
        $this.Logger.Info("Prüfe auf Dokumentations-Änderungen...")
        $changes, $currentHashes = $this.CheckForChanges($state)

        if ($changes.Count -gt 0) {
            $this.Logger.Info("$($changes.Count) Änderungen gefunden:")
            $limit = [Math]::Min(10, $changes.Count)
            for ($i = 0; $i -lt $limit; $i++) {
                $this.Logger.Info("  - $($changes[$i])")
            }
            if ($changes.Count -gt 10) {
                $this.Logger.Info("  ... und $($changes.Count - 10) weitere")
            }

            # 4. docs.db aktualisieren
            $this.Logger.Info("Aktualisiere docs.db...")
            if ($this.UpdateDatabases()) {
                $state.last_check = Get-Date -Format 'o'
                $state.file_hashes = $currentHashes
            }
        } else {
            $this.Logger.Info("Keine Dokumentations-Änderungen gefunden")
        }

        # 5. Prüfe ob Backup fällig (stündlich)
        $lastBackup = $state.last_backup
        $doBackup = $true
        if ($lastBackup) {
            try {
                $lastBackupTime = [datetime]::Parse($lastBackup)
                $doBackup = ((Get-Date) - $lastBackupTime).TotalHours -ge 1
            } catch {
                $doBackup = $true
            }
        }

        if ($doBackup) {
            $this.Logger.Info("Erstelle stündliches Backup...")
            $timestamp = $this.CreateBackup()
            $state.last_backup = Get-Date -Format 'o'

            # 6. Alte Backups aufräumen (3 Tage Retention)
            $this.Logger.Info("Räume alte Backups auf (3 Tage Retention)...")
            $this.CleanupOldBackups() | Out-Null
        } else {
            $this.Logger.Info("Backup nicht nötig (letztes < 1h)")
        }

        $this.SaveState($state)

        $this.Logger.Info("=" * 60)
        $this.Logger.Info("DB MAINTAINER CYCLE END")
        $this.Logger.Info("=" * 60)
    }
}

# --- Hauptprogramm ---
function Main {
    $maintainer = [DatabaseMaintainer]::new()
    
    try {
        $maintainer.RunCycle()
    } catch {
        $maintainer.Logger.Error("CRITICAL ERROR: $_")
        exit 1
    }
}

Main
