#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "f623255555a073d28b6d797470f5433eb886e1c2390a6e6f7b9d07d877e8e433", "source_sha256": "128b137e5c7d86f81ea7fdb61718540c70e4ed38de4430ae6a23a5739962c024", "target_language": "powershell"}
# dispatch_job.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway2:skills/multi-nodes-utils/scripts/dispatch_job.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

<#
.Job Dispatcher - Verteilt Jobs auf passende Nodes
#>

class JobDispatcher {
    # Node-Konfiguration
    static [hashtable]$NODES = @{
        "node1" = @{ always_available = $true; capacity = "medium"; priority = 2 }
        "node2" = @{ always_available = $true; capacity = "medium"; priority = 3 }
        "node3" = @{ always_available = $false; capacity = "medium"; priority = 4 }
        "node5" = @{ always_available = $false; capacity = "low"; priority = 5; device = "Redmi Note 11S" }
        "node7" = @{ always_available = $true; capacity = "high"; priority = 1 }
    }

    # Bewertet Job-Gewicht
    [string]GetJobWeight([System.IO.FileInfo]$ScriptPath, [int]$TargetLangsCount = 1) {
        if (-not $ScriptPath.Exists) {
            return "medium"
        }

        $ScriptSize = $ScriptPath.Length
        $TotalWork = $ScriptSize * $TargetLangsCount

        if ($TotalWork -gt 50000) {  # > 50KB
            return "heavy"
        }
        elseif ($TotalWork -gt 10000) {  # > 10KB
            return "medium"
        }
        else {
            return "light"
        }
    }

    # Wählt besten Node basierend auf Job-Gewicht
    [string]SelectNode([string]$JobWeight) {
        if ($JobWeight -eq "heavy") {
            # Schwere Jobs → Node 7 (Docker), dann Node 2, dann Node 1
            $Preferred = @("node7", "node2", "node1")
        }
        elseif ($JobWeight -eq "medium") {
            # Mittlere Jobs → Stable Nodes
            $Preferred = @("node2", "node1", "node7")
        }
        else {  # light
            # Leichte Jobs → Mobile/verfügbare Nodes
            $Preferred = @("node5", "node1", "node2")
        }

        # Prüfe Verfügbarkeit
        foreach ($NodeId in $Preferred) {
            if ($this.CheckNodeAvailable($NodeId)) {
                return $NodeId
            }
        }

        # Fallback
        return "node1"
    }

    # Prüft ob Node erreichbar ist
    [bool]CheckNodeAvailable([string]$NodeId) {
        if (-not $this.NAMES.ContainsKey($NodeId)) {
            return $false
        }

        $Node = $this.NAMES[$NodeId]

        # Nicht immer-verfügbare Nodes nur wenn explizit requested
        if (-not $Node.always_available) {
            # Für light-jobs prüfen wir ob online
            if ($NodeId -eq "node5") {  # Redmi
                return $this._CheckMobileOnline()
            }
            return $false
        }

        # Für immer-verfügbare Nodes: prüfe ob wirklich online
        try {
            $Result = & openclaw nodes status $NodeId | Out-String
            return $LASTEXITCODE -eq 0
        }
        catch {
            return $Node.always_available
        }
    }

    # Prüft ob Redmi (Node 5) Internet hat
    [bool]_CheckMobileOnline() {
        try {
            $Result = & openclaw nodes status node5 | Out-String
            $Success = $LASTEXITCODE -eq 0
            $Online = $Result.ToLower().Contains("online")
            return $Success -and $Online
        }
        catch {
            return $false
        }
    }

    # Dispatched Job und gibt Info zurück
    [hashtable]Dispatch([System.IO.FileInfo]$JobScript, [string[]]$TargetLangs = @("perl5")) {
        $Weight = $this.GetJobWeight($JobScript, $TargetLangs.Count)
        $SelectedNode = $this.SelectNode($Weight)

        return @{
            job           = $JobScript.FullName
            weight        = $Weight
            selected_node = $SelectedNode
            target_langs  = $TargetLangs
            status        = "dispatched"
        }
    }
}

function Main {
    param(
        [Parameter(Mandatory = $true, ParameterSetName = "Job")]
        [string]$Job,

        [string]$Langs = "perl5",

        [ValidateSet("light", "medium", "heavy")]
        [string]$Weight,

        [switch]$Execute
    )

    $JobPath = Get-Item -Path $Job -ErrorAction SilentlyContinue
    if (-not $JobPath -or -not $JobPath.Exists) {
        Write-Host "❌ Job not found: $Job"
        exit 1
    }

    $Dispatcher = [JobDispatcher]::new()
    $TargetLangs = $Langs -split ','

    # Determine weight
    if ($Weight) {
        $JobWeight = $Weight
    }
    else {
        $JobWeight = $Dispatcher.GetJobWeight($JobPath, $TargetLangs.Count)
    }

    # Select node
    $SelectedNode = $Dispatcher.SelectNode($JobWeight)

    # Output
    Write-Host "📦 Job Dispatch Information"
    Write-Host "=" * 50
    Write-Host "Job: $($JobPath.FullName)"
    Write-Host "Size: $($JobPath.Length) bytes"
    Write-Host "Target langs: $($TargetLangs -join ', ')"
    Write-Host "Job weight: $JobWeight"
    Write-Host "Selected node: $SelectedNode"
    Write-Host "=" * 50

    if ($Execute) {
        Write-Host "`n🚀 Executing on $SelectedNode..."
        # TODO: Implement remote execution
        Write-Host "(Remote execution not yet implemented)"
    }
    else {
        $ScriptName = $MyInvocation.MyCommand.Name
        Write-Host "`n💡 To execute: pwsh $ScriptName --Job '$Job' --Execute"
    }
}

# Argument parsing using PSBoundParameters to simulate argparse behavior
if ($MyInvocation.InvocationName -ne ".") {
    $ArgsHashTable = @{}
    $PSBoundParameters.Keys | ForEach-Object { $ArgsHashTable[$_] = $PSBoundParameters[$_] }
    Main @ArgsHashTable
}
else {
    # Called via dot-sourcing, do nothing
}
