#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "68e29d041c2d811cd768d6db5dd14390a5b6bf844d1df38b5287a50865a15de5", "source_sha256": "8d48f51942bb1c171bbd41e0696beb0722cb4b94d6596233f54b32928b645086", "target_language": "powershell"}
# db_maintainer.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway2:scripts/db_maintainer.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

<#
.Database Maintainer Sub-Agent
Automated database maintenance with 30min checks, hourly backups (3 days retention),
band tree command execution for important/openclaw-tree.txt
#>

$ErrorActionPreference = "Stop"

$OPENCLAW_WORKSPACE = $env:OPENCLAW_WORKSPACE
if (-not $OPENCLAW_WORKSPACE) {
    $OPENCLAW_WORKSPACE = (Get-Item $PSCommandPath).Directory.Parent.Parent.FullName
}
$WORKSPACE = $OPENCLAW_WORKSPACE
$DB_DIR = $WORKSPACE
$BACKUP_DIR = Join-Path $WORKSPACE "db" "backups"
$LOG_DIR = Join-Path $WORKSPACE "logs" "db-maintainer"
$IMPORTANT_DIR = Join-Path $WORKSPACE "important"

# Verzeichnisse erstellen
New-Item -ItemType Directory -Path $BACKUP_DIR -Force | Out-Null
New-Item -ItemType Directory -Path $LOG_DIR -Force | Out-Null
New-Item -ItemType Directory -Path $IMPORTANT_DIR -Force | Out-Null

class Logger {
    # Einfacher Logger mit Datei-Ausgabe
    [string]$LogFile

    Logger() {
        $today = Get-Date -Format "yyyy-MM-dd"
        $this.LogFile = Join-Path $using:LOG_DIR "$today.log"
    }

    [void] Log([string]$Level, [string]$Message) {
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $line = "[$timestamp] [$Level] $Message"
        Write-Host $line
        Add-Content -Path $this.LogFile -Value $line
    }

    [void] Info([string]$Msg) { $this.Log('INFO', $Msg) }
    [void] Warn([string]$Msg) { $this.Log('WARN', $Msg) }
    [void] Error([string]$Msg) { $this.Log('ERROR', $Msg) }
}

class DatabaseMaintainer {
    [Logger]$Logger
    [string]$StateFile
    [int]$RetentionDays = 3

    DatabaseMaintainer() {
        $this.Logger = [Logger]::new()
        $this.StateFile = Join-Path $using:DB_DIR "maintainer_state.json"
    }

    [hashtable] LoadState() {
        # Lädt letzten Check-Zustand
        if (Test-Path $this.StateFile) {
            try {
                $json = Get-Content -Path $this.StateFile -Raw
                $state = $json | ConvertFrom-Json -AsHashtable
                # Convert nested objects to hashtables
                if ($state.file_hashes -is [PSCustomObject]) {
                    $state.file_hashes = $state.file_hashes | ConvertTo-Hashtable
                }
                return $state
            } catch {
                $this.Logger.Error("Fehler beim Lesen des Zustands: $_")
            }
        }
        return @{
            last_check = $null
            last_backup = $null
            last_tree_update = $null
            file_hashes = @{}
        }
    }

    [void] SaveState([hashtable]$State) {
        # Speichert aktuellen Zustand
        try {
            $json = $State | ConvertTo-Json -Depth 10 -Compress:$false
            $formatted = ($json | ConvertFrom-Json | ConvertTo-Json -Depth 10) -replace '(?m)^', "`$1  "
            Set-Content -Path $this.StateFile -Value $formatted
        } catch {
            $this.Logger.Error("Fehler beim Speichern des Zustands: $_")
        }
    }

    [string] GetFileHash([string]$Filepath) {
        # Berechnet MD5-Hash einer Datei
        try {
            $hasher = [System.Security.Cryptography.MD5]::Create()
            $fileBytes = [System.IO.File]::ReadAllBytes($Filepath)
            $hashBytes = $hasher.ComputeHash($fileBytes)
            $hashString = -join ($hashBytes | ForEach-Object { "{0:x2}" -f $_ })
            return $hashString
        } catch {
            return $null
        }
    }

    [string] PythonTreeFallback([int]$MaxDepth = 8) {
        # Reiner Python-Fallback, falls das 'tree'-Binary fehlt (z.B. Sandbox).
        $root = Get-Item $using:WORKSPACE
        $lines = @($root.FullName)

        function Walk-Directories {
            param(
                [System.IO.DirectoryInfo]$DirPath,
                [string]$Prefix,
                [int]$Depth
            )
            if ($Depth -gt $MaxDepth) { return }

            try {
                $entries = Get-ChildItem -Path $DirPath.FullName -Force | Sort-Object { $_.GetType().Name -eq "DirectoryInfo" }, Name
            } catch {
                return
            }

            $count = $entries.Count
            for ($i = 0; $i -lt $count; $i++) {
                $entry = $entries[$i]
                $connector = if ($i -eq ($count - 1)) { "└── " } else { "├── " }
                $lines += "$Prefix$connector$($entry.Name)"
                if ($entry.PSIsContainer -and $entry.LinkType -ne "SymbolicLink") {
                    $extension = if ($i -eq ($count - 1)) { "    " } else { "│   " }
                    Walk-Directories -DirPath $entry -Prefix "$Prefix$extension" -Depth ($Depth + 1)
                }
            }
        }

        Walk-Directories -DirPath $root -Prefix "" -Depth 1
        return ($lines -join "`n") + "`n"
    }

    [string] RunTreeCommand() {
        # Führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück
        try {
            $result = & tree.exe -a -L 8 $using:WORKSPACE 2>&1 | Out-String
            if ($LASTEXITCODE -eq 0) {
                $this.Logger.Info("tree -a -L 8 erfolgreich ausgeführt")
                return $result
            } else {
                $this.Logger.Warn("tree command fehlgeschlagen – nutze Python-Fallback")
                return $this.PythonTreeFallback()
            }
        } catch {
            if ($_.Exception.Message -like "*not recognized*") {
                $this.Logger.Warn("tree-Binary nicht installiert – nutze Python-Fallback")
                return $this.PythonTreeFallback()
            } else {
                $this.Logger.Error("tree command Exception: $_")
                return $null
            }
        }
    }

    [void] UpdateTreeFile([string]$TreeOutput) {
        # Schreibt tree-output in important/openclaw-tree.txt
        if (-not $TreeOutput) { return }

        $treeFile = Join-Path $using:IMPORTANT_DIR "openclaw-tree.txt"
        $header = @"
# OpenClaw Workspace Tree
# Generiert: $(Get-Date -Format o)
# Befehl: tree -a -L 8 $using:WORKSPACE
# Diese Datei wird automatisch von db-maintainer aktualisiert

"@

        try {
            Set-Content -Path $treeFile -Value $header
            Add-Content -Path $treeFile -Value $TreeOutput
            $this.Logger.Info("openclaw-tree.txt aktualisiert: $treeFile")
        } catch {
            $this.Logger.Error("Fehler beim Schreiben von openclaw-tree.txt: $_")
        }
    }

    [array] ScanDocumentations() {
        # Scannt alle .md Dateien auf Änderungen
        $docs = @()
        $workspacePath = $using:WORKSPACE

        $patterns = @("*.md", "**/*.md")
        foreach ($pattern in $patterns) {
            $files = Get-ChildItem -Path $workspacePath -Recurse -Include $pattern -File -Force -ErrorAction SilentlyContinue
            foreach ($mdFile in $files) {
                $fullPath = $mdFile.FullName
                $relativePath = $fullPath.Substring($workspacePath.Length + 1).Replace('\', '/')
                if ($fullPath -notlike "*db/backups*" -and $fullPath -notlike "*node_modules*") {
                    $hash = $this.GetFileHash($fullPath)
                    $mtime = $mdFile.LastWriteTimeUtc.ToFileTime()
                    $docs += @{
                        path = $relativePath
                        hash = $hash
                        mtime = $mtime
                    }
                }
            }
        }
        return $docs
    }

    [array] CheckForChanges() {
        # Prüft auf Änderungen seit letztem Lauf
        $state = $this.LoadState()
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

        # Prüfe auf gelöschte Dateien
        foreach ($oldPath in $state.file_hashes.Keys) {
            if (-not $currentHashes.ContainsKey($oldPath)) {
                $changes += "DELETED: $oldPath"
            }
        }

        return $changes, $currentHashes
    }

    [bool] UpdateDatabases() {
        # Führt DB-Update-Scripts aus
        try {
            $scriptPath = Join-Path $using:WORKSPACE "scripts" "update_docs_db.py"
            $result = & python3 $scriptPath 2>&1 | Out-String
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
        # Führt tree_indexer_v2.py aus
        try {
            $scriptPath = Join-Path $using:WORKSPACE "scripts" "tree_indexer_v2.py"
            $result = & python3 $scriptPath 2>&1 | Out-String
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
        # Erstellt Backup beider Datenbanken
        $timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm"

        foreach ($dbName in @("docs.db", "tree.db")) {
            $source = Join-Path $using:DB_DIR $dbName
            if (Test-Path $source) {
                $backupName = "$timestamp`_$dbName.bak"
                $backupPath = Join-Path $using:BACKUP_DIR $backupName
                Copy-Item -Path $source -Destination $backupPath
                $this.Logger.Info("Backup erstellt: $backupName")
            }
        }
        return $timestamp
    }

    [void] CleanupOldBackups() {
        # Löscht Backups älter als 3 Tage
        $cutoff = (Get-Date).AddDays(-$this.RetentionDays)
        $deleted = 0

        foreach ($dbName in @("docs.db", "tree.db")) {
            $pattern = "*_$dbName.bak"
            $backups = Get-ChildItem -Path $using:BACKUP_DIR -Filter $pattern -File
            foreach ($backup in $backups) {
                try {
                    $name = $backup.Name
                    $dateStr = $name.Split('_')[0]
                    $timeStr = $name.Split('_')[1]
                    $backupTime = [DateTime]::ParseExact("$dateStr`_$timeStr", "yyyy-MM-dd`_HH-mm", $null)
                    if ($backupTime -lt $cutoff) {
                        Remove-Item -Path $backup.FullName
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
    }

    [void] RunCycle() {
        # Ein kompletter Wartungszyklus
        $this.Logger.Info("="*60)
        $this.Logger.Info("DB MAINTAINER CYCLE START")
        $this.Logger.Info("="*60)

        $state = $this.LoadState()

        # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        $this.Logger.Info("Führe tree -a -L 8 aus...")
        $treeOutput = $this.RunTreeCommand()
        if ($treeOutput) {
            $this.UpdateTreeFile($treeOutput)
            $state['last_tree_update'] = (Get-Date).ToString("o")
        }

        # 2. tree.db aktualisieren (intern v2)
        $this.Logger.Info("Aktualisiere tree.db v2...")
        $this.UpdateTreeDbV2()

        # 3. Änderungen prüfen
        $this.Logger.Info("Prüfe auf Dokumentations-Änderungen...")
        $result = $this.CheckForChanges()
        $changes = $result[0]
        $currentHashes = $result[1]

        if ($changes.Count -gt 0) {
            $this.Logger.Info("$($changes.Count) Änderungen gefunden:")
            for ($i = 0; $i -lt [Math]::Min(10, $changes.Count); $i++) {
                $this.Logger.Info("  - $($changes[$i])")
            }
            if ($changes.Count -gt 10) {
                $this.Logger.Info("  ... und $($changes.Count - 10) weitere")
            }

            # 4. docs.db aktualisieren
            $this.Logger.Info("Aktualisiere docs.db...")
            if ($this.UpdateDatabases()) {
                $state['last_check'] = (Get-Date).ToString("o")
                $state['file_hashes'] = $currentHashes
            }
        } else {
            $this.Logger.Info("Keine Dokumentations-Änderungen gefunden")
        }

        # 5. Prüfe ob Backup fällig (stündlich)
        $lastBackup = $state['last_backup']
        $doBackup = $true
        if ($lastBackup) {
            $lastBackupTime = [DateTime]::Parse($lastBackup)
            $doBackup = ((Get-Date) - $lastBackupTime).TotalHours -ge 1
        }

        if ($doBackup) {
            $this.Logger.Info("Erstelle stündliches Backup...")
            $timestamp = $this.CreateBackup()
            $state['last_backup'] = (Get-Date).ToString("o")

            # 6. Alte Backups aufräumen (3 Tage Retention)
            $this.Logger.Info("Räume alte Backups auf (3 Tage Retention)...")
            $this.CleanupOldBackups()
        } else {
            $this.Logger.Info("Backup nicht nötig (letztes < 1h)")
        }

        $this.SaveState($state)

        $this.Logger.Info("="*60)
        $this.Logger.Info("DB MAINTAINER CYCLE END")
        $this.Logger.Info("="*60)
    }
}

function ConvertTo-Hashtable {
    param([PSObject]$InputObject)
    if ($null -eq $InputObject) { return $null }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $result = @{}
        foreach ($key in $InputObject.Keys) {
            $result[$key] = ConvertTo-Hashtable -InputObject $InputObject[$key]
        }
        return $result
    } elseif ($InputObject -is [System.Collections.IEnumerable] -and $InputObject -isnot [string]) {
        $list = @()
        foreach ($item in $InputObject) {
            $list += ,(ConvertTo-Hashtable -InputObject $item)
        }
        return $list
    } else {
        return $InputObject
    }
}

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
