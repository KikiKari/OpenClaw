#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "8a34eea227b193208706e1ffb40b32bf7fa2f1465de033bfc47f129696670e71", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "powershell"}
# check_nodes.py — portiert nach powershell
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    Node-Status Checker - Prüft Verfügbarkeit aller Nodes

.DESCRIPTION
    Diese Funktion prüft den Status aller definierten Nodes und gibt das Ergebnis in Tabellen- oder JSON-Format aus.
    Sie ruft den Status über das 'openclaw' Kommandozeilentool ab.
#>

# Node-Konfiguration (sollte aus config file geladen werden)
$script:NODES = @{
    "node1" = @{ always_available = $true; capacity = "medium"; priority = 3; description = "Gateway" }
    "node2" = @{ always_available = $false; capacity = "high"; priority = 1; description = "ARM Server" }
    "node3" = @{ always_available = $false; capacity = "medium"; priority = 4; description = "AMD Server" }
    "node4" = @{ always_available = $false; capacity = "low"; priority = 5; device = "Redmi Note 11S" }
    "node5" = @{ always_available = $false; capacity = "high"; priority = 2; device = "openclaw-node5-abstractions (Lenovo)" }
    "node6" = @{ always_available = $false; device = "Lenovo (Docker)" }
}

$script:NODE_NAMES = @{
    "node2" = @("openclaw-node2", "arm64-node", "v2202604104722449961", "v2202604104722449961.taild25fea.ts.net", "100.82.198.122")
    "node3" = @("openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125")
    "node4" = @("openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39")
    "node5" = @("openclaw-node5-abstractions", "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202")
    "node6" = @("openclaw-node6")
}

function Fetch-NodeStatus {
    <#
    .SYNOPSIS
        Ruft den Status aller Nodes über 'openclaw nodes status --json' ab.
    .DESCRIPTION
        Gibt ein Hashtable zurück, das für jeden Node den Online-Status (bool) enthält.
        Gibt $null zurück, wenn der Abruf fehlschlägt.
    #>
    try {
        $result = & openclaw nodes status --json 2>&1
        if ($LASTEXITCODE -ne 0) {
            return $null
        }

        # PowerShell 7+ unterstützt -ErrorAction Stop für native Befehle nicht direkt,
        # daher prüfen wir $LASTEXITCODE manuell.
        # Alternativ: $result = & openclaw nodes status --json 2>&1; if ($LASTEXITCODE) { return $null }

        # JSON parsen
        $payload = $result | ConvertFrom-Json -ErrorAction Stop

        if (-not ($payload.PSObject.Properties.Name -contains "nodes") -or -not ($payload.nodes -is [array])) {
            return $null
        }

        # Initialisiere Status für alle Nodes als offline
        $states = @{}
        foreach ($node in $script:NODE_NAMES.Keys) {
            $states[$node] = $false
        }

        # Prüfe jeden Eintrag im JSON
        foreach ($item in $payload.nodes) {
            if (-not ($item -is [pscustomobject])) {
                continue
            }

            # Extrahiere und normalisiere Namen
            $names = @()
            foreach ($key in @("displayName", "nodeId", "remoteIp")) {
                $val = $item.$key
                if ($val -ne $null) {
                    $names += $val.ToString().ToLower()
                }
            }

            # Prüfe, ob einer der Aliase mit einem Namen übereinstimmt
            foreach ($node in $script:NODE_NAMES.Keys) {
                $aliases = $script:NODE_NAMES[$node]
                $matchFound = $false
                foreach ($alias in $aliases) {
                    if ($names -contains $alias.ToLower()) {
                        $matchFound = $true
                        break
                    }
                }

                if ($matchFound -and $item.connected -eq $true) {
                    $states[$node] = $true
                }
            }
        }

        # node1 gilt immer als erfolgreich abgefragt (Gateway)
        $states["node1"] = $true

        return $states
    }
    catch {
        return $null
    }
}

function Check-NodeStatus {
    param(
        [Parameter(Mandatory=$true)]
        [string]$NodeId,
        [hashtable]$States = $null
    )

    <#
    .SYNOPSIS
        Prüft den Status eines einzelnen Nodes.
    .DESCRIPTION
        Gibt ein Hashtable mit den Keys 'id', 'online', 'available', 'response' zurück.
    #>
    if ($null -eq $States) {
        $States = Fetch-NodeStatus
    }

    if ($null -eq $States) {
        return @{
            id = $NodeId
            online = $false
            available = $false
            response = "Status unbekannt"
        }
    }

    $online = [bool]($States[$NodeId] -eq $true)
    return @{
        id = $NodeId
        online = $online
        available = $online
        response = if ($online) { "Verbunden" } else { "Nicht verbunden" }
    }
}

function Write-NodeTable {
    param(
        [Parameter(Mandatory=$true)]
        [array]$NodesStatus
    )

    <#
    .SYNOPSIS
        Gibt den Node-Status als Tabelle aus.
    #>
    Write-Host ""
    Write-Host ("=" * 90)
    Write-Host ("{0,-8} {1,-12} {2,-12} {3,-10} {4,-10} {5}" -f "Node", "Status", "Verfügbar", "Kapazität", "Priorität", "Gerät/Beschreibung")
    Write-Host ("=" * 90)

    foreach ($status in $NodesStatus) {
        $nodeId = $status.id
        $config = $script:NODES[$nodeId]

        $statusIcon = if ($status.online) { "🟢 Online" } else { "🔴 Offline" }
        $availIcon = if ($status.available) { "✅ Ja" } else { "❌ Nein" }
        $capacity = if ($config.capacity) { $config.capacity } else { "unknown" }
        $priority = if ($config.priority) { $config.priority } else { "-" }
        $device = if ($config.device) { $config.device } else { $config.description }

        Write-Host ("{0,-8} {1,-12} {2,-12} {3,-10} {4,-10} {5}" -f $nodeId, $statusIcon, $availIcon, $capacity, $priority, $device)
    }

    Write-Host ("=" * 90)
    Write-Host ""
    Write-Host ("Geprüft am: {0}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"))
}

function Write-NodeJson {
    param(
        [Parameter(Mandatory=$true)]
        [array]$NodesStatus
    )

    <#
    .SYNOPSIS
        Gibt den Node-Status als JSON aus.
    #>
    $output = @{
        timestamp = Get-Date -Format "o"
        nodes = @{}
    }

    foreach ($status in $NodesStatus) {
        $nodeId = $status.id
        $output.nodes[$nodeId] = @{
            status = $status
            config = $script:NODES[$nodeId]
        }
    }

    $output | ConvertTo-Json -Depth 10
}

function Main {
    param(
        [ValidateSet("table", "json")]
        [string]$Format = "table",
        [string]$Save = $null
    )

    Write-Host "🔍 Prüfe Node-Status..."

    # Prüfe alle Nodes
    $nodesStatus = @()
    foreach ($nodeId in ($script:NODES.Keys | Sort-Object)) {
        Write-Host "  → $nodeId..." -NoNewline
        $status = Check-NodeStatus -NodeId $nodeId
        $nodesStatus += $status
        Write-Host (" ✓" -f $status.online)
    }

    # Ausgabe
    if ($Format -eq "table") {
        Write-NodeTable -NodesStatus $nodesStatus
    } else {
        Write-NodeJson -NodesStatus $nodesStatus
    }

    # Speichern
    if ($Save) {
        $output = @{
            timestamp = Get-Date -Format "o"
            nodes = @{}
        }
        foreach ($s in $nodesStatus) {
            $output.nodes[$s.id] = $s
        }

        $output | ConvertTo-Json -Depth 10 | Set-Content -Path $Save -Encoding utf8
        Write-Host ""
        Write-Host ("💾 Gespeichert: {0}" -f $Save)
    }

    # Zusammenfassung
    $onlineCount = ($nodesStatus | Where-Object { $_.online }).Count
    Write-Host ""
    Write-Host ("📊 Zusammenfassung: {0}/{1} Nodes online" -f $onlineCount, $nodesStatus.Count)
}

# Argumente parsen
$argList = @()
for ($i = 0; $i -lt $args.Count; $i++) {
    $arg = $args[$i]
    if ($arg -eq "--format" -or $arg -eq "-f") {
        $argList += "-Format"
        $argList += $args[++$i]
    } elseif ($arg -eq "--save" -or $arg -eq "-s") {
        $argList += "-Save"
        $argList += $args[++$i]
    }
}

# Wenn Skript direkt ausgeführt wird
if ($MyInvocation.ScriptName -eq $PSCommandPath -or -not $MyInvocation.ScriptName) {
    # Standardwerte
    $format = "table"
    $save = $null

    # Manuelle Argumentverarbeitung für PowerShell 7
    for ($i = 0; $i -lt $args.Count; $i++) {
        switch ($args[$i]) {
            "--format" { $format = $args[++$i] }
            "-f" { $format = $args[++$i] }
            "--save" { $save = $args[++$i] }
            "-s" { $save = $args[++$i] }
        }
    }

    Main -Format $format -Save $save
}
