#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "0439d48a197c734366bee993a03a600a2829955673202396c8e34d3127df19cc", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "powershell"}
# model_phases.py — portiert nach powershell
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

$script:PHASE_MODELS = @{
    external = @(
        'openrouter/deepseek/deepseek-v4.1-flash-1017'
        'openrouter/z-ai/glm-5.3'
        'openrouter/qwen/qwen3-coder-next'
        'openai/gpt-6-luna'
    )
    hybrid = @(
        'ollama/gemma4:12b'
        'ollama/qwen3.5:9b'
        'openai/gpt-6-luna'
        'openrouter/auto-code'
    )
    local = @(
        'ollama/mimo-v2.6:9b'
        'ollama/qwen3.5:9b'
        'ollama/gemma4:12b'
        'ollama/qwen3.5:4b'
        'ollama/gemma4:e4b'
    )
}

function Get-Value {
    param(
        [object]$Map,
        [object]$Key,
        [object]$Default = $null
    )

    if ($Map -is [System.Collections.IDictionary] -and $Map.Contains($Key)) {
        return ,$Map[$Key]
    }
    return ,$Default
}

function Test-PythonTruthy {
    param([object]$Value)

    if ($null -eq $Value) {
        return $false
    }
    if ($Value -is [bool]) {
        return $Value
    }
    if ($Value -is [string]) {
        return $Value.Length -gt 0
    }
    if ($Value -is [System.Collections.IDictionary]) {
        return $Value.Count -gt 0
    }
    if ($Value -is [System.Collections.ICollection]) {
        return $Value.Count -gt 0
    }
    if ($Value -is [ValueType]) {
        return $Value -ne 0
    }
    return $true
}

function Test-PythonNumber {
    param(
        [object]$Value,
        [switch]$AllowBoolean
    )

    if ($Value -is [bool]) {
        return [bool]$AllowBoolean
    }
    if ($null -eq $Value) {
        return $false
    }

    $typeCode = [System.Type]::GetTypeCode($Value.GetType())
    return $typeCode -in @(
        [System.TypeCode]::SByte,
        [System.TypeCode]::Byte,
        [System.TypeCode]::Int16,
        [System.TypeCode]::UInt16,
        [System.TypeCode]::Int32,
        [System.TypeCode]::UInt32,
        [System.TypeCode]::Int64,
        [System.TypeCode]::UInt64,
        [System.TypeCode]::Single,
        [System.TypeCode]::Double
    )
}

function Test-SequenceContains {
    param(
        [object]$Sequence,
        [object]$Value
    )

    if ($null -eq $Sequence) {
        return $false
    }
    foreach ($item in $Sequence) {
        if ([object]::Equals($item, $Value)) {
            return $true
        }
    }
    return $false
}

function models_for_phase {
    param(
        [Parameter(Mandatory = $true)][object]$phase,
        [object]$override = $null
    )

    if (-not (Test-SequenceContains @('external', 'hybrid', 'local') $phase)) {
        throw [System.ArgumentException]::new('unknown translation phase')
    }
    if (Test-PythonTruthy $override) {
        return ,@($override)
    }
    return ,@($script:PHASE_MODELS[$phase])
}

function next_phase {
    param(
        [Parameter(Mandatory = $true)][object]$node_state,
        [Parameter(Mandatory = $true)][object]$cycle_end,
        [Parameter(Mandatory = $true)][object]$now
    )

    if ($now -ge $cycle_end) {
        return $null
    }
    if (-not (Test-PythonTruthy (Get-Value $node_state 'external_finished' $false))) {
        return 'external'
    }
    if (-not (Test-PythonTruthy (Get-Value $node_state 'hybrid_finished' $false))) {
        return 'hybrid'
    }
    return 'local'
}

function finish_phase {
    param(
        [Parameter(Mandatory = $true)][object]$node_state,
        [Parameter(Mandatory = $true)][object]$phase
    )

    if ($phase -ceq 'external') {
        $node_state['external_finished'] = $true
    }
    elseif ($phase -ceq 'hybrid') {
        if (-not (Test-PythonTruthy (Get-Value $node_state 'external_finished' $false))) {
            throw [System.ArgumentException]::new('external phase has not finished')
        }
        $node_state['hybrid_finished'] = $true
    }
    elseif ($phase -cne 'local') {
        throw [System.ArgumentException]::new('unknown translation phase')
    }
}

function can_retry_failed {
    param(
        [Parameter(Mandatory = $true)][object]$entry,
        [Parameter(Mandatory = $true)][object]$phase,
        [object]$now = $null
    )

    if ($entry -isnot [System.Collections.IDictionary] -or
        (Get-Value $entry 'status') -cne 'failed') {
        return $false
    }

    $job = Get-Value $entry 'job'
    if ($job -isnot [System.Collections.IDictionary]) {
        return $false
    }

    $old = Get-Value $job 'model_phase'
    if (($old -ceq 'external' -and $phase -ceq 'hybrid') -or
        ($old -ceq 'hybrid' -and $phase -ceq 'local')) {
        return $true
    }

    $failedAt = Get-Value $entry 'failed_at'
    $retryableCapacity = (Get-Value $entry 'failure_reason') -ceq 'worker_capacity'
    if (-not ($old -ceq $phase -and
              ($phase -ceq 'local' -or $retryableCapacity) -and
              (Test-PythonNumber $failedAt))) {
        return $false
    }

    if ($null -eq $now) {
        $currentTime = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0
    }
    else {
        $currentTime = $now
    }
    return ($currentTime - $failedAt) -ge 300
}

function Get-CycleTotals {
    param(
        [object]$state,
        [object]$pendingCollection,
        [object]$cycle,
        [System.Collections.IDictionary]$totals,
        [object]$unassigned
    )

    $unresolved = 0
    $pending = Get-Value $state $pendingCollection
    if ($pending -is [System.Collections.IDictionary]) {
        foreach ($entry in $pending.Values) {
            if ($entry -isnot [System.Collections.IDictionary]) {
                continue
            }
            $job = Get-Value $entry 'job'
            if ($job -isnot [System.Collections.IDictionary]) {
                continue
            }
            if ((Get-Value $job 'model_cycle') -ne $cycle['start']) {
                continue
            }
            if ((Get-Value $entry 'status') -cne 'completed' -or
                -not (Test-PythonTruthy (Get-Value $entry 'accepted'))) {
                $unresolved++
            }
        }
    }

    $unfinishedNodes = 0
    foreach ($node in $cycle['nodes']) {
        $nodeState = Get-Value $cycle['status'] $node
        $finished = $true
        foreach ($phase in @('external', 'hybrid')) {
            if (-not (Test-PythonTruthy (Get-Value $nodeState ($phase + '_finished')))) {
                $finished = $false
                break
            }
        }
        if (-not $finished) {
            $unfinishedNodes++
        }
    }

    $totals['verworfen'] = $unassigned + $unresolved + $unfinishedNodes
    return ,$totals
}

function run_gateway_cycle {
    param(
        [Parameter(Mandatory = $true)][object]$state,
        [Parameter(Mandatory = $true)][object]$nodes,
        [Parameter(Mandatory = $true)][object]$local_nodes,
        [Parameter(Mandatory = $true)][scriptblock]$run_pass,
        [Parameter(Mandatory = $true)][scriptblock]$save,
        [scriptblock]$clock = {
            [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0
        },
        [scriptblock]$sleep = {
            param($seconds)
            Start-Sleep -Milliseconds ([Math]::Max(0, [int]($seconds * 1000)))
        },
        [double]$duration = 21600,
        [object]$pending_collection = 'auftraege',
        [object]$priority = $null,
        [object]$repeat_external = @()
    )

    if ($duration -le 0) {
        throw [System.ArgumentException]::new('cycle duration must be positive')
    }

    $now = & $clock
    $cycle = Get-Value $state 'modellzyklus'
    if ($cycle -isnot [System.Collections.IDictionary] -or $now -ge (Get-Value $cycle 'ende' 0)) {
        $cycleNodes = [System.Collections.ArrayList]::new()
        foreach ($node in $nodes) {
            if (-not $cycleNodes.Contains($node)) {
                [void]$cycleNodes.Add($node)
            }
        }

        $cycle = @{
            start = $now
            ende = $now + $duration
            nodes = @($cycleNodes.ToArray())
            status = @{}
        }
        if ($null -ne $priority) {
            $cycle['prioritaet'] = $priority
        }
        $state['modellzyklus'] = $cycle
        & $save $state | Out-Null
    }

    $totals = @{
        erzeugt = 0
        uebersprungen = 0
        verworfen = 0
        dateien = 0
    }
    $unassigned = 0

    while ((& $clock) -lt $cycle['ende']) {
        foreach ($phase in @('external', 'hybrid')) {
            foreach ($node in $cycle['nodes']) {
                if ((& $clock) -ge $cycle['ende']) {
                    return (Get-CycleTotals $state $pending_collection $cycle $totals $unassigned)
                }

                $nodeState = Get-Value $cycle['status'] $node
                if ($nodeState -isnot [System.Collections.IDictionary]) {
                    $nodeState = @{}
                    $cycle['status'][$node] = $nodeState
                }

                if (Test-PythonTruthy (Get-Value $nodeState ($phase + '_finished'))) {
                    continue
                }
                if ($phase -ceq 'hybrid' -and
                    -not (Test-PythonTruthy (Get-Value $nodeState 'external_finished'))) {
                    continue
                }

                $result = & $run_pass $node $phase $cycle['ende']
                foreach ($key in @('erzeugt', 'uebersprungen', 'verworfen', 'dateien')) {
                    $totals[$key] += Get-Value $result $key 0
                }
                $unassigned += Get-Value $result 'nicht_zugeordnet' 0

                if (Test-PythonTruthy (Get-Value $result 'zeitfenster_abgelaufen')) {
                    return (Get-CycleTotals $state $pending_collection $cycle $totals $unassigned)
                }

                if (-not (Test-PythonTruthy (Get-Value $result 'node_nicht_verfuegbar')) -and
                    (Get-Value $result 'gestartet' 1) -gt 0) {
                    finish_phase $nodeState $phase
                    & $save $state | Out-Null
                }
            }
        }

        $progress = 0
        $failed = $false
        foreach ($node in $cycle['nodes']) {
            if ((& $clock) -ge $cycle['ende']) {
                break
            }

            $nodeState = Get-Value $cycle['status'] $node
            if ((-not (Test-SequenceContains $local_nodes $node) -and
                 -not (Test-SequenceContains $repeat_external $node)) -or
                -not (Test-PythonTruthy (Get-Value $nodeState 'hybrid_finished'))) {
                continue
            }

            if (Test-SequenceContains $local_nodes $node) {
                $phase = 'local'
            }
            else {
                $phase = 'external'
            }

            $result = & $run_pass $node $phase $cycle['ende']
            foreach ($key in @('erzeugt', 'uebersprungen', 'verworfen', 'dateien')) {
                $totals[$key] += Get-Value $result $key 0
            }
            $unassigned += Get-Value $result 'nicht_zugeordnet' 0
            $progress += Get-Value $result 'erzeugt' 0

            if ((Test-PythonTruthy (Get-Value $result 'verworfen')) -or
                (Test-PythonTruthy (Get-Value $result 'node_nicht_verfuegbar'))) {
                $failed = $true
            }

            if (Test-PythonTruthy (Get-Value $result 'zeitfenster_abgelaufen')) {
                return (Get-CycleTotals $state $pending_collection $cycle $totals $unassigned)
            }
        }

        if (-not $progress) {
            $hasPending = $false
            $pendingEntries = Get-Value $state $pending_collection
            if ($pendingEntries -is [System.Collections.IDictionary]) {
                foreach ($entry in $pendingEntries.Values) {
                    if ($entry -isnot [System.Collections.IDictionary] -or
                        (Get-Value $entry 'status') -cne 'failed') {
                        continue
                    }

                    $job = Get-Value $entry 'job'
                    if ($job -isnot [System.Collections.IDictionary]) {
                        continue
                    }

                    $modelPhase = Get-Value $job 'model_phase'
                    $failedAt = Get-Value $entry 'failed_at'
                    if ((Test-SequenceContains @('external', 'hybrid', 'local') $modelPhase) -and
                        (Test-PythonNumber $failedAt -AllowBoolean) -and
                        $failedAt -ge $cycle['start']) {
                        $hasPending = $true
                        break
                    }
                }
            }

            # A missing node is retained as unfinished, but must not hold the
            # manager lock for hours when no runnable work remains.
            if (-not ($failed -or $hasPending)) {
                break
            }

            $remaining = $cycle['ende'] - (& $clock)
            if ($remaining -le 0) {
                break
            }
            & $sleep ([Math]::Min(300, $remaining)) | Out-Null
        }
    }

    return (Get-CycleTotals $state $pending_collection $cycle $totals $unassigned)
}
