#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "d25941997d93e0a51c30c945b12c16f4f0411e58c9dedb79b8e324e3e1b622e7", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "powershell"}
# backup_dbs.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Backup docs.db and tree.db with timestamp into /workspace/db/backups
#>

param()

$workspace = $env:OPENCLAW_WORKSPACE
if (-not $workspace) {
    $workspace = "/workspace"
}

$backupDir = Join-Path $workspace "db" "backups"

# Ensure backupDir exists
if (-not (Test-Path $backupDir)) {
    New-Item -ItemType Directory -Path $backupDir | Out-Null
}

$timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm"

foreach ($dbName in @("docs.db", "tree.db")) {
    $src = Join-Path $workspace $dbName
    if (Test-Path $src -PathType Leaf) {
        $dest = Join-Path $backupDir "${timestamp}_${dbName}.bak"
        Copy-Item $src $dest
        Write-Output "Backup created: $dest"
    } else {
        Write-Output "Source db not found: $src"
    }
}
