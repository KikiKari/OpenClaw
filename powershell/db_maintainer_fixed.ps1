#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "e77e56494a874cbd31fbc68c25f5ea1f1b1f628074676335537f93b7e0df8265", "source_sha256": "85df6bc74a52c2dd1977cbff1fc1709e56dd7f91c0d7a8ca8ab566fe4e2759ca", "target_language": "powershell"}
# db_maintainer_fixed.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway2: .openclaw/tmp/db_maintainer_fixed.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# Database Maintainer Sub-Agent (Fixed)
# Automated database maintenance with hourly checks, backups (3 days retention),
# and tree command execution for important/openclaw-tree.txt.

# Use OPENCLAW_WORKSPACE env variable if set, otherwise default to /workspace
$WORKSPACE = if ($env:OPENCLAW_WORKSPACE) { $env:OPENCLAW_WORKSPACE } else { "/workspace" }
$DB_DIR = Join-Path $WORKSPACE "db"
$BACKUP_DIR = Join-Path $DB_DIR "backups"
$LOG_DIR = Join-Path $WORKSPACE "logs/db-maintainer"
$IMPORTANT_DIR = Join-Path $WORKSPACE "important"

# Ensure directories exist (create if missing)
New-Item -ItemType Directory -Force -Path $BACKUP_DIR, $LOG_DIR, $IMPORTANT_DIR | Out-Null

class Logger {
    [System.IO.FileInfo]$LogFile
    Logger() {
        $today = Get-Date -Format "yyyy-MM-dd"
        $this.LogFile = Join-Path $SCRIPT:LOG_DIR "$today.log"
    }
    [void]Log([string]$Level, [string]$Message) {
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $line = "[$timestamp] [$Level] $Message"
        Write-Host $line
        Add-Content -Path $this.LogFile -Value $line -Encoding UTF8
    }
    [void]Info([string]$msg) { $this.Log('INFO', $msg) }
    [void]Warn([string]$msg) { $this.Log('WARN', $msg) }
    [void]Error([string]$msg) { $this.Log('ERROR', $msg) }
}

class DatabaseMaintainer {
    [Logger]$Logger
    [System.IO.FileInfo]$StateFile
    [int]$RetentionDays = 3
    [hashtable]$State

    DatabaseMaintainer() {
        $this.Logger = [Logger]::new()
        $this.StateFile = Join-Path $SCRIPT:DB_DIR "maintainer_state.json"
        $this.State = $this.LoadState()
    }

    [hashtable]LoadState() {
        if (Test-Path $this.StateFile) {
            try {
                $content = Get-Content -Path $this.StateFile -Raw -Encoding UTF8 | ConvertFrom-Json -AsHashtable
                return $content
            } catch {
                return @{
                    last_check = $null
                    last_backup = $null
                    last_tree_update = $null
                    file_hashes = @{}
                }
            }
        }
        return @{
            last_check = $null
            last_backup = $null
            last_tree_update = $null
            file_hashes = @{}
        }
    }

    [void]SaveState() {
        $this.State | ConvertTo-Json -Depth 10 | Set-Content -Path $this.StateFile -Encoding UTF8
    }

    [string]GetFileHash([System.IO.FileInfo]$filepath) {
        try {
            $hash = Get-FileHash -Path $filepath.FullName -Algorithm MD5 -ErrorAction Stop
            return $hash.Hash
        } catch {
            return $null
        }
    }

    [string]RunTreeCommand() {
        # Execute 'tree -a -L 6' on the workspace. If the 'tree' binary is missing, fallback to 'find' for a similar listing.
        $treeResult = $null
        try {
            $treeExe = Get-Command "tree" -ErrorAction SilentlyContinue
            if ($treeExe) {
                $result = & $treeExe.Source -a -L 6 $SCRIPT:WORKSPACE 2>&1
                if ($LASTEXITCODE -eq 0) {
                    $this.Logger.Info("tree command succeeded")
                    return $result -join "`n"
                } else {
                    $this.Logger.Warn("tree command failed: $result")
                }
            } else {
                $this.Logger.Warn("tree binary not found, falling back to find")
            }
        } catch {
            $this.Logger.Warn("tree command exception: $_")
        }

        # Fallback using find to list up to depth 6
        try {
            $findExe = Get-Command "find" -ErrorAction SilentlyContinue
            if ($findExe) {
                $result = & $findExe.Source $SCRIPT:WORKSPACE -maxdepth 6 -print 2>&1
                if ($LASTEXITCODE -eq 0) {
                    $this.Logger.Info("fallback find command succeeded")
                    return $result -join "`n"
                } else {
                    $this.Logger.Error("fallback find failed: $result")
                }
            } else {
                $this.Logger.Error("find binary not found")
            }
        } catch {
            $this.Logger.Error("fallback find exception: $_")
        }
        return $null
    }

    [bool]UpdateTreeFile([string]$treeOutput) {
        if ([string]::IsNullOrWhiteSpace($treeOutput)) {
            return $false
        }
        $treeFile = Join-Path $SCRIPT:IMPORTANT_DIR "openclaw-tree.txt"
        $header = "# OpenClaw Workspace Tree`n# Generated: $(Get-Date -Format 'o')`n# Command: tree -a -L 6 $SCRIPT:WORKSPACE`n# This file is auto‑generated by db‑maintainer`n`n"
        try {
            $header + $treeOutput | Set-Content -Path $treeFile -Encoding UTF8
            $this.Logger.Info("openclaw-tree.txt updated: $treeFile")
            return $true
        } catch {
            $this.Logger.Error("Failed to write openclaw-tree.txt: $_")
            return $false
        }
    }

    [array]ScanDocumentations() {
        $docs = @()
        $patterns = @('*.md', '**/*.md')
        foreach ($pattern in $patterns) {
            $mdFiles = Get-ChildItem -Path $SCRIPT:WORKSPACE -Filter $pattern -File -ErrorAction SilentlyContinue
            foreach ($mdFile in $mdFiles) {
                if ($mdFile.FullName -match 'db[\\/]backups' -or $mdFile.FullName -match 'node_modules') {
                    continue
                }
                $docs += @{
                    path = $mdFile.FullName.Replace("$SCRIPT:WORKSPACE\", "")
                    hash = $this.GetFileHash($mdFile)
                    mtime = $mdFile.LastWriteTimeUtc.ToFileTimeUtc()
                }
            }
        }
        return $docs
    }

    [array]CheckForChanges() {
        $currentDocs = $this.ScanDocumentations()
        $changes = @()
        $currentHashes = @{}

        foreach ($doc in $currentDocs) {
            $path = $doc.path
            $currentHashes[$path] = $doc.hash
            if (-not $this.State.file_hashes.ContainsKey($path)) {
                $changes += "NEW: $path"
            } elseif ($this.State.file_hashes[$path] -ne $doc.hash) {
                $changes += "CHANGED: $path"
            }
        }

        foreach ($oldPath in $this.State.file_hashes.Keys) {
            if (-not $currentHashes.ContainsKey($oldPath)) {
                $changes += "DELETED: $oldPath"
            }
        }

        return $changes, $currentHashes
    }

    [bool]UpdateDatabases() {
        $scripts = @(
            Join-Path $SCRIPT:WORKSPACE "scripts/update_docs_db.py",
            Join-Path $SCRIPT:WORKSPACE "scripts/tree_indexer_v2.py"
        )
        foreach ($script in $scripts) {
            try {
                $result = & python3 $script 2>&1
                if ($LASTEXITCODE -eq 0) {
                    $this.Logger.Info("$((Split-Path $script -Leaf)) succeeded")
                } else {
                    $this.Logger.Error("$((Split-Path $script -Leaf)) failed: $result")
                    return $false
                }
            } catch {
                $this.Logger.Error("Exception running $((Split-Path $script -Leaf)): $_")
                return $false
            }
        }
        return $true
    }

    [string]CreateBackup() {
        $timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm"
        foreach ($dbName in @('docs.db', 'tree.db')) {
            $source = Join-Path $SCRIPT:DB_DIR $dbName
            if (Test-Path $source) {
                $backupName = "$timestamp`_$dbName.bak"
                $backupPath = Join-Path $SCRIPT:BACKUP_DIR $backupName
                Copy-Item -Path $source -Destination $backupPath -Force
                $this.Logger.Info("Backup created: $backupName")
            }
        }
        return $timestamp
    }

    [void]CleanupOldBackups() {
        $cutoff = (Get-Date).AddDays(-$this.RetentionDays)
        $deleted = 0
        foreach ($dbName in @('docs.db', 'tree.db')) {
            $backups = Get-ChildItem -Path $SCRIPT:BACKUP_DIR -Filter "*_$dbName.bak" -File -ErrorAction SilentlyContinue
            foreach ($backup in $backups) {
                try {
                    $parts = $backup.Name -replace '\.bak$', '' -split '_'
                    if ($parts.Count -lt 2) {
                        $this.Logger.Warn("Could not parse backup date: $($backup.Name)")
                        continue
                    }
                    $datePart = $parts[0]
                    $timePart = $parts[1]
                    $backupTime = [datetime]::ParseExact("$datePart`_$timePart", "yyyy-MM-dd_HH-mm", $null)
                    if ($backupTime -lt $cutoff) {
                        $backup.Delete()
                        $deleted++
                        $this.Logger.Info("Deleted old backup: $($backup.Name)")
                    }
                } catch {
                    $this.Logger.Warn("Could not parse backup date: $($backup.Name)")
                }
            }
        }
        if ($deleted -eq 0) {
            $this.Logger.Info("No old backups to delete")
        } else {
            $this.Logger.Info("Deleted $deleted old backups (> $($this.RetentionDays) days)")
        }
    }

    [void]RunCycle() {
        $this.Logger.Info("=" * 60)
        $this.Logger.Info("DB Maintenance cycle start")
        $this.Logger.Info("=" * 60)

        # Tree command and update file
        $this.Logger.Info("Running tree command (depth 6)...")
        $treeOutput = $this.RunTreeCommand()
        if ($treeOutput) {
            $this.UpdateTreeFile($treeOutput)
            $this.State.last_tree_update = (Get-Date).ToString('o')
        }

        # DB updates
        $this.Logger.Info("Updating docs.db and tree.db...")
        if ($this.UpdateDatabases()) {
            $this.Logger.Info("Databases updated")
        }

        # Check for docs changes and maybe trigger DB update (already done above)
        $changes, $currentHashes = $this.CheckForChanges()
        if ($changes.Count -gt 0) {
            $this.Logger.Info("Found $($changes.Count) docs changes")
            foreach ($c in $changes[0..9]) {
                $this.Logger.Info($c)
            }
        }

        # Update state
        $this.State.file_hashes = $currentHashes
        $this.State.last_check = (Get-Date).ToString('o')
        $this.SaveState()
    }
}

# Main execution
$maintainer = [DatabaseMaintainer]::new()
$maintainer.RunCycle()
