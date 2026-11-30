#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "eb07df88b8c852b3d02ec5d0093d69bb1faea2a5b97150bb1a813fc5bef45548", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "powershell"}
# model_phases.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

<#
.Configured translation model chains for each execution phase.
#>

$script:PHASE_MODELS = @{
    "external" = @(
        "openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
        "openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
        "openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
        "openrouter/auto"
    )
    "hybrid" = @(
        "openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
        "openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/nemotron-3-nano:4b", "openrouter/auto"
    )
    "local" = @(
        "ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
        "ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
        "ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
        "ollama/llama3.2:3b"
    )
}

function models_for_phase {
    param(
        [string]$phase,
        [string]$override
    )
    if (-not $script:PHASE_MODELS.ContainsKey($phase)) {
        throw [System.ValueException]::new("unknown translation phase")
    }
    if ($override) {
        return @($override)
    }
    return $script:PHASE_MODELS[$phase]
}

function next_phase {
    param(
        [hashtable]$node_state,
        [double]$cycle_end,
        [double]$now
    )
    if ($now -ge $cycle_end) {
        return $null
    }
    if (-not $node_state.ContainsKey("external_finished") -or -not $node_state["external_finished"]) {
        return "external"
    }
    if (-not $node_state.ContainsKey("hybrid_finished") -or -not $node_state["hybrid_finished"]) {
        return "hybrid"
    }
    return "local"
}

function finish_phase {
    param(
        [hashtable]$node_state,
        [string]$phase
    )
    if ($phase -eq "external") {
        $node_state["external_finished"] = $true
    }
    elseif ($phase -eq "hybrid") {
        if (-not $node_state.ContainsKey("external_finished") -or -not $node_state["external_finished"]) {
            throw [System.ValueException]::new("external phase has not finished")
        }
        $node_state["hybrid_finished"] = $true
    }
    elseif ($phase -ne "local") {
        throw [System.ValueException]::new("unknown translation phase")
    }
}

function can_retry_failed {
    param(
        [object]$entry,
        [string]$phase,
        [double]$now
    )
    if (-not ($entry -is [hashtable]) -or $entry.get('status') -ne 'failed') {
        return $false
    }
    $job = $entry.get('job')
    if (-not ($job -is [hashtable])) {
        return $false
    }
    $old = $job.get('model_phase')
    if (($old -eq 'external' -and $phase -eq 'hybrid') -or ($old -eq 'hybrid' -and $phase -eq 'local')) {
        return $true
    }
    $failed_at = $entry.get('failed_at')
    $retryable_capacity = $entry.get('failure_reason') -eq 'worker_capacity'
    $now_time = if ($null -eq $now) { [System.DateTimeOffset]::Now.ToUnixTimeSeconds() } else { $now }
    return ($old -eq $phase -and ($phase -eq 'local' -or $retryable_capacity) -and
            ($failed_at -is [int] -or $failed_at -is [double]) -and $failed_at -isnot [bool] -and
            ($now_time - $failed_at) -ge 300)
}

function run_gateway_cycle {
    param(
        [hashtable]$state,
        [array]$nodes,
        [array]$local_nodes,
        [scriptblock]$run_pass,
        [scriptblock]$save,
        [scriptblock]$clock = { [System.DateTimeOffset]::Now.ToUnixTimeSeconds() },
        [scriptblock]$sleep = { param([int]$seconds) Start-Sleep -Seconds $seconds },
        [int]$duration = 21600,
        [string]$pending_collection = 'auftraege',
        $priority = $null
    )
    if ($duration -le 0) {
        throw [System.ValueException]::new('cycle duration must be positive')
    }
    $now = & $clock
    $cycle = $state.get('modellzyklus')
    if (-not ($cycle -is [hashtable]) -or $now -ge $cycle.get('ende', 0)) {
        $cycle = @{
            'start' = $now
            'ende' = $now + $duration
            'nodes' = @($nodes | Sort-Object -Unique)
            'status' = @{}
        }
        if ($null -ne $priority) {
            $cycle['prioritaet'] = $priority
        }
        $state['modellzyklus'] = $cycle
        & $save $state
    }
    $totals = @{
        'erzeugt' = 0
        'uebersprungen' = 0
        'verworfen' = 0
        'dateien' = 0
    }
    $unassigned = 0
    $add = {
        param([hashtable]$result)
        foreach ($key in $totals.Keys) {
            $totals[$key] += $result.get($key, 0)
        }
        $script:unassigned += $result.get('nicht_zugeordnet', 0)
    }
    $finish = {
        $unresolved = 0
        $pending_entries = $state.get($pending_collection, @{})
        foreach ($entry in $pending_entries.Values) {
            if (-not ($entry -is [hashtable]) -or -not ($entry.get('job') -is [hashtable])) {
                continue
            }
            $job = $entry['job']
            if ($job.get('model_cycle') -ne $cycle['start']) {
                continue
            }
            if ($entry.get('status') -ne 'completed' -or -not $entry.get('accepted')) {
                $unresolved++
            }
        }
        $unfinished_nodes = 0
        foreach ($node in $cycle['nodes']) {
            $node_status = $cycle['status'].get($node, @{})
            $finished_external = $node_status.get('external_finished')
            $finished_hybrid = $node_status.get('hybrid_finished')
            if (-not ($finished_external -and $finished_hybrid)) {
                $unfinished_nodes++
            }
        }
        $totals['verworfen'] = $unassigned + $unresolved + $unfinished_nodes
        return $totals
    }

    while (& $clock -lt $cycle['ende']) {
        foreach ($phase in @('external', 'hybrid')) {
            foreach ($node in $cycle['nodes']) {
                if (& $clock -ge $cycle['ende']) {
                    return & $finish
                }
                $node_state = $cycle['status'].setdefault($node, @{})
                if ($node_state.get($phase + '_finished')) {
                    continue
                }
                if ($phase -eq 'hybrid' -and (-not $node_state.get('external_finished'))) {
                    continue
                }
                $result = & $run_pass $node $phase $cycle['ende']
                . $add $result
                if ($result.get('zeitfenster_abgelaufen')) {
                    return & $finish
                }
                if (-not $result.get('node_nicht_verfuegbar') -and $result.get('gestartet', 1) -gt 0) {
                    finish_phase -node_state $node_state -phase $phase
                    & $save $state
                }
            }
        }
        $progress = 0
        $failed = $false
        foreach ($node in $cycle['nodes']) {
            if (& $clock -ge $cycle['ende']) {
                break
            }
            if ($local_nodes -notcontains $node -or -not ($cycle['status'].get($node, @{}).get('hybrid_finished'))) {
                continue
            }
            $result = & $run_pass $node 'local' $cycle['ende']
            . $add $result
            $progress += $result.get('erzeugt', 0)
            $failed = $failed -or ($result.get('verworfen') -as [bool]) -or ($result.get('node_nicht_verfuegbar') -as [bool])
            if ($result.get('zeitfenster_abgelaufen')) {
                return & $finish
            }
        }
        if (-not $progress) {
            $pending = $false
            $pending_entries = $state.get($pending_collection, @{})
            foreach ($entry in $pending_entries.Values) {
                if ($entry -is [hashtable] -and $entry.get('status') -eq 'failed' -and
                    ($entry.get('job') -is [hashtable]) -and
                    $entry['job'].get('model_phase') -in @('external', 'hybrid', 'local') -and
                    ($entry.get('failed_at') -is [int] -or $entry.get('failed_at') -is [double]) -and
                    $entry['failed_at'] -ge $cycle['start']) {
                    $pending = $true
                    break
                }
            }
            if (-not ($failed -or $pending)) {
                break
            }
            $remaining = $cycle['ende'] - (& $clock)
            if ($remaining -le 0) {
                break
            }
            & $sleep ([Math]::Min(300, $remaining))
        }
    }
    return & $finish
}
