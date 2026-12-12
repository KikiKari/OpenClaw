# abstraction-provenance: {"artifact_sha256": "2eb393d6c842d887f8a4ae77ca8a21d6153c12ca7402980ddacd7727c66a66f5", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "powershell"}
# model_phases.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py

# Configured translation model chains for each execution phase.

$script:PHASE_MODELS = @{
    "external" = @(
        "openrouter/deepseek/deepseek-v4.1-flash-1017",
        "openrouter/z-ai/glm-5.3",
        "openrouter/qwen/qwen3-coder-next",
        "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
        "openai/gpt-6-luna"
    )
    "hybrid" = @(
        "ollama/gemma4:12b",
        "ollama/qwen3.5:9b",
        "openai/gpt-6-luna",
        "openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
        "openrouter/auto-code"
    )
    "local" = @(
        "ollama/mimo-v2.6:9b",
        "ollama/qwen3.5:9b",
        "ollama/gemma4:12b",
        "ollama/qwen3.5:4b",
        "ollama/gemma4:e4b"
    )
}

function Get-ModelsForPhase {
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet("external", "hybrid", "local")]
        [string]$Phase,
        [string]$Override = $null
    )
    if ($Override) {
        return @($Override)
    } else {
        return [System.Collections.ArrayList]$script:PHASE_MODELS[$Phase]
    }
}

function Get-NextPhase {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$NodeState,
        [Parameter(Mandatory = $true)]
        [datetime]$CycleEnd,
        [datetime]$Now = (Get-Date)
    )
    if ($Now -ge $CycleEnd) {
        return $null
    }
    if (-not $NodeState["external_finished"]) {
        return "external"
    }
    if (-not $NodeState["hybrid_finished"]) {
        return "hybrid"
    }
    return "local"
}

function Invoke-FinishPhase {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$NodeState,
        [Parameter(Mandatory = $true)]
        [ValidateSet("external", "hybrid", "local")]
        [string]$Phase
    )
    if ($Phase -eq "external") {
        $NodeState["external_finished"] = $true
    } elseif ($Phase -eq "hybrid") {
        if (-not $NodeState["external_finished"]) {
            throw "external phase has not finished"
        }
        $NodeState["hybrid_finished"] = $true
    } elseif ($Phase -ne "local") {
        throw "unknown translation phase"
    }
}

function Test-CanRetryFailed {
    param(
        [Parameter(Mandatory = $true)]
        $Entry,
        [Parameter(Mandatory = $true)]
        [ValidateSet("external", "hybrid", "local")]
        [string]$Phase,
        [datetime]$Now = $null
    )
    if (-not ($Entry -is [hashtable]) -or $Entry['status'] -ne 'failed') {
        return $false
    }
    $job = $Entry['job']
    if (-not ($job -is [hashtable])) {
        return $false
    }
    $old = $job['model_phase']
    if (($old, $Phase) -in @(@("external", "hybrid"), @("hybrid", "local"))) {
        return $true
    }
    $failedAt = $Entry['failed_at']
    $retryableCapacity = $Entry['failure_reason'] -eq 'worker_capacity'
    $currentTime = if ($null -eq $Now) { Get-Date -UFormat "%s" } else { $Now.ToUniversalTime().Subtract([datetime]'1970-01-01').TotalSeconds }
    return ($old -eq $Phase -and ($Phase -eq 'local' -or $retryableCapacity) -and
            $failedAt -is [double] -and $failedAt -isnot [bool] -and
            ($currentTime - $failedAt -ge 300))
}

function Invoke-GatewayCycle {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$State,
        [Parameter(Mandatory = $true)]
        [array]$Nodes,
        [Parameter(Mandatory = $true)]
        [array]$LocalNodes,
        [Parameter(Mandatory = $true)]
        [scriptblock]$RunPass,
        [Parameter(Mandatory = $true)]
        [scriptblock]$Save,
        [scriptblock]$Clock = { Get-Date -UFormat "%s" },
        [scriptblock]$Sleep = { Start-Sleep -Seconds $args[0] },
        [int]$Duration = (6 * 60 * 60),
        [string]$PendingCollection = 'auftraege',
        [string]$Priority = $null
    )
    if ($Duration -le 0) {
        throw "cycle duration must be positive"
    }
    $now = & $Clock
    $cycle = $State['modellzyklus']
    if (-not ($cycle -is [hashtable]) -or $now -ge ($cycle['ende'] -as [double] -as [datetime] -or 0)) {
        $cycle = @{
            'start' = $now
            'ende'  = $now + $Duration
            'nodes' = [System.Collections.ArrayList]@()
        }
        # Remove duplicates while preserving order
        $seen = @{}
        foreach ($n in $Nodes) {
            if (-not $seen.ContainsKey($n)) {
                $seen[$n] = $true
                $cycle['nodes'].Add($n) | Out-Null
            }
        }
        $cycle['status'] = @{}
        if ($Priority) {
            $cycle['prioritaet'] = $Priority
        }
        $State['modellzyklus'] = $cycle
        & $Save $State
    }
    $totals = @{
        'erzeugt'       = 0
        'uebersprungen' = 0
        'verworfen'     = 0
        'dateien'       = 0
    }
    $unassigned = 0
    $add = {
        param($result)
        foreach ($key in $totals.Keys) {
            $totals[$key] += $result[$key] -as [int] -or 0
        }
        $unassigned += $result['nicht_zugeordnet'] -as [int] -or 0
    }
    $finish = {
        $unresolved = 0
        $pending = $State[$PendingCollection]
        if ($pending -is [hashtable]) {
            foreach ($entry in $pending.Values) {
                if (-not ($entry -is [hashtable]) -or -not ($entry['job'] -is [hashtable])) {
                    continue
                }
                $job = $entry['job']
                if ($job['model_cycle'] -ne $cycle['start']) {
                    continue
                }
                if ($entry['status'] -ne 'completed' -or -not $entry['accepted']) {
                    $unresolved++
                }
            }
        }
        $unfinishedNodes = 0
        foreach ($node in $cycle['nodes']) {
            $nodeStatus = $cycle['status'][$node]
            if (-not $nodeStatus -is [hashtable]) {
                $nodeStatus = @{}
            }
            $allPhasesFinished = $true
            foreach ($phase in @("external", "hybrid")) {
                if (-not $nodeStatus[$("{0}_finished" -f $phase)]) {
                    $allPhasesFinished = $false
                    break
                }
            }
            if (-not $allPhasesFinished) {
                $unfinishedNodes++
            }
        }
        $totals['verworfen'] = $unassigned + $unresolved + $unfinishedNodes
        return $totals
    }

    while (& $Clock -lt $cycle['ende']) {
        foreach ($phase in @("external", "hybrid")) {
            foreach ($node in $cycle['nodes']) {
                if (& $Clock -ge $cycle['ende']) {
                    return & $finish
                }
                $nodeState = $cycle['status'].SetDefault($node, @{})
                if ($nodeState["{0}_finished" -f $phase]) {
                    continue
                }
                if ($phase -eq "hybrid" -and -not $nodeState["external_finished"]) {
                    continue
                }
                $result = & $RunPass $node $phase $cycle['ende']
                & $add $result
                if ($result['zeitfenster_abgelaufen']) {
                    return & $finish
                }
                if (-not $result['node_nicht_verfuegbar'] -and ($result['gestartet'] -as [int] -or 1) -gt 0) {
                    Invoke-FinishPhase $nodeState $phase
                    & $Save $State
                }
            }
        }
        $progress = 0
        $failed = $false
        foreach ($node in $cycle['nodes']) {
            if (& $Clock -ge $cycle['ende']) {
                break
            }
            if (-not $LocalNodes.Contains($node) -or -not $cycle['status'][$node]['hybrid_finished']) {
                continue
            }
            $result = & $RunPass $node 'local' $cycle['ende']
            & $add $result
            $progress += $result['erzeugt'] -as [int] -or 0
            $failed = $failed -or ($result['verworfen'] -or $result['node_nicht_verfuegbar'])
            if ($result['zeitfenster_abgelaufen']) {
                return & $finish
            }
        }
        if ($progress -eq 0) {
            $pending = $false
            $pendingEntries = $State[$PendingCollection]
            if ($pendingEntries -is [hashtable]) {
                foreach ($entry in $pendingEntries.Values) {
                    if (-not ($entry -is [hashtable]) -or -not ($entry['job'] -is [hashtable])) {
                        continue
                    }
                    $job = $entry['job']
                    if ($job['model_phase'] -in @("external", "hybrid", "local") -and
                        $entry['failed_at'] -is [double] -and $entry['failed_at'] -ge $cycle['start']) {
                        $pending = $true
                        break
                    }
                }
            }
            if (-not ($failed -or $pending)) {
                break
            }
            $remaining = $cycle['ende'] - (& $Clock)
            if ($remaining -le 0) {
                break
            }
            & $Sleep ([Math]::Min(300, $remaining))
        }
    }
    return & $finish
}
