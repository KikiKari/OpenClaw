#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "5d55b4fd71722bee0119f4da59708d69dbd74316466dc8f6f8bd2fa26dbdd830", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "powershell"}
# model_phases.py — portiert nach powershell
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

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

function Get-MapValue {
    param(
        [AllowNull()]$Map,
        [Parameter(Mandatory)][string]$Key,
        $Default = $null
    )

    if ($null -is [System.Collections.IDictionary] -and $null -ne $Map -and $Map.Contains($Key)) {
        return $Map[$Key]
    }
    return $Default
}

function Test-PythonTruthy {
    param([AllowNull()]$Value)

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
    if ($Value -is [ValueType] -and $Value -isnot [char]) {
        return $Value -ne 0
    }
    return $true
}

function Test-SequenceContains {
    param(
        [AllowNull()]$Sequence,
        [AllowNull()]$Item
    )

    if ($null -eq $Sequence) {
        return $false
    }

    foreach ($candidate in $Sequence) {
        if ($candidate -is [string] -and $Item -is [string]) {
            if ([string]::Equals($candidate, $Item, [StringComparison]::Ordinal)) {
                return $true
            }
        }
        elseif ([object]::Equals($candidate, $Item)) {
            return $true
        }
    }
    return $false
}

function Get-MapValues {
    param([AllowNull()]$Map)

    if ($Map -is [System.Collections.IDictionary]) {
        foreach ($value in $Map.Values) {
            $value
        }
    }
}

function models_for_phase {
    param(
        [Parameter(Mandatory)]$phase,
        $override = $null
    )

    $knownPhase = $false
    foreach ($key in $script:PHASE_MODELS.Keys) {
        if ([string]::Equals([string]$key, [string]$phase, [StringComparison]::Ordinal)) {
            $knownPhase = $true
            break
        }
    }

    if (-not $knownPhase) {
        throw [System.ArgumentException]::new('unknown translation phase')
    }

    if (Test-PythonTruthy $override) {
        return ,@($override)
    }
    return ,@($script:PHASE_MODELS[[string]$phase])
}

function next_phase {
    param(
        [Parameter(Mandatory)]$node_state,
        [Parameter(Mandatory)]$cycle_end,
        [Parameter(Mandatory)]$now
    )

    if ($now -ge $cycle_end) {
        return $null
    }
    if (-not (Test-PythonTruthy (Get-MapValue $node_state 'external_finished' $false))) {
        return 'external'
    }
    if (-not (Test-PythonTruthy (Get-MapValue $node_state 'hybrid_finished' $false))) {
        return 'hybrid'
    }
    return 'local'
}

function finish_phase {
    param(
        [Parameter(Mandatory)]$node_state,
        [Parameter(Mandatory)]$phase
    )

    if ([string]::Equals([string]$phase, 'external', [StringComparison]::Ordinal)) {
        $node_state['external_finished'] = $true
    }
    elseif ([string]::Equals([string]$phase, 'hybrid', [StringComparison]::Ordinal)) {
        if (-not (Test-PythonTruthy (Get-MapValue $node_state 'external_finished' $false))) {
            throw [System.ArgumentException]::new('external phase has not finished')
        }
        $node_state['hybrid_finished'] = $true
    }
    elseif (-not [string]::Equals([string]$phase, 'local', [StringComparison]::Ordinal)) {
        throw [System.ArgumentException]::new('unknown translation phase')
    }
}

function can_retry_failed {
    param(
        [Parameter(Mandatory)]$entry,
        [Parameter(Mandatory)]$phase,
        $now = $null
    )

    if ($entry -isnot [System.Collections.IDictionary] -or
        -not [string]::Equals([string](Get-MapValue $entry 'status'), 'failed', [StringComparison]::Ordinal)) {
        return $false
    }

    $job = Get-MapValue $entry 'job'
    if ($job -isnot [System.Collections.IDictionary]) {
        return $false
    }

    $old = Get-MapValue $job 'model_phase'
    if (($old -ceq 'external' -and $phase -ceq 'hybrid') -or
        ($old -ceq 'hybrid' -and $phase -ceq 'local')) {
        return $true
    }

    $failedAt = Get-MapValue $entry 'failed_at'
    $retryableCapacity = [string]::Equals(
        [string](Get-MapValue $entry 'failure_reason'),
        'worker_capacity',
        [StringComparison]::Ordinal
    )

    $isNumeric = $failedAt -is [byte] -or $failedAt -is [sbyte] -or
        $failedAt -is [int16] -or $failedAt -is [uint16] -or
        $failedAt -is [int32] -or $failedAt -is [uint32] -or
        $failedAt -is [int64] -or $failedAt -is [uint64] -or
        $failedAt -is [single] -or $failedAt -is [double] -or
        $failedAt -is [decimal]

    if (-not ($old -ceq $phase -and
              ($phase -ceq 'local' -or $retryableCapacity) -and
              $isNumeric)) {
        return $false
    }

    if ($null -eq $now) {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0
    }

    return ($now - $failedAt) -ge 300
}

function run_gateway_cycle {
    param(
        [Parameter(Mandatory)]$state,
        [Parameter(Mandatory)]$nodes,
        [Parameter(Mandatory)]$local_nodes,
        [Parameter(Mandatory)][scriptblock]$run_pass,
        [Parameter(Mandatory)][scriptblock]$save,
        [scriptblock]$clock = { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() / 1000.0 },
        [scriptblock]$sleep = { param($seconds) Start-Sleep -Seconds $seconds },
        $duration = 21600,
        [string]$pending_collection = 'auftraege',
        $priority = $null,
        $repeat_external = @()
    )

    if ($duration -le 0) {
        throw [System.ArgumentException]::new('cycle duration must be positive')
    }

    $now = & $clock
    $cycle = Get-MapValue $state 'modellzyklus'
    $cycleEnd = Get-MapValue $cycle 'ende' 0

    if ($cycle -isnot [System.Collections.IDictionary] -or $now -ge $cycleEnd) {
        $uniqueNodes = [System.Collections.Generic.List[object]]::new()
        $seenNodes = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)

        foreach ($node in $nodes) {
            $nodeKey = [string]$node
            if ($seenNodes.Add($nodeKey)) {
                $uniqueNodes.Add($node)
            }
        }

        $cycle = @{
            start  = $now
            ende   = $now + $duration
            nodes  = @($uniqueNodes.ToArray())
            status = @{}
        }
        if ($null -ne $priority) {
            $cycle['prioritaet'] = $priority
        }
        $state['modellzyklus'] = $cycle
        [void](& $save $state)
    }

    $totals = @{
        erzeugt       = 0
        uebersprungen = 0
        verworfen     = 0
        dateien       = 0
    }
    $accumulator = @{
        totals     = $totals
        unassigned = 0
    }

    $addResult = {
        param($result)

        foreach ($key in @('erzeugt', 'uebersprungen', 'verworfen', 'dateien')) {
            $accumulator['totals'][$key] += Get-MapValue $result $key 0
        }
        $accumulator['unassigned'] += Get-MapValue $result 'nicht_zugeordnet' 0
    }

    $finish = {
        $unresolved = 0
        $pending = Get-MapValue $state $pending_collection @()

        foreach ($entry in (Get-MapValues $pending)) {
            if ($entry -isnot [System.Collections.IDictionary]) {
                continue
            }

            $job = Get-MapValue $entry 'job'
            if ($job -isnot [System.Collections.IDictionary]) {
                continue
            }
            if ((Get-MapValue $job 'model_cycle') -ne $cycle['start']) {
                continue
            }

            if (-not ([string]::Equals(
                        [string](Get-MapValue $entry 'status'),
                        'completed',
                        [StringComparison]::Ordinal
                    ) -and (Test-PythonTruthy (Get-MapValue $entry 'accepted' $false)))) {
                $unresolved++
            }
        }

        $unfinishedNodes = 0
        foreach ($node in $cycle['nodes']) {
            $nodeState = Get-MapValue $cycle['status'] ([string]$node) @{}
            $externalFinished = Test-PythonTruthy (Get-MapValue $nodeState 'external_finished' $false)
            $hybridFinished = Test-PythonTruthy (Get-MapValue $nodeState 'hybrid_finished' $false)
            if (-not ($externalFinished -and $hybridFinished)) {
                $unfinishedNodes++
            }
        }

        $accumulator['totals']['verworfen'] =
            $accumulator['unassigned'] + $unresolved + $unfinishedNodes
        return $accumulator['totals']
    }

    $idleRounds = 0
    while ((& $clock) -lt $cycle['ende']) {
        $started = 0

        foreach ($phase in @('external', 'hybrid')) {
            foreach ($node in $cycle['nodes']) {
                if ((& $clock) -ge $cycle['ende']) {
                    return (& $finish)
                }

                $nodeKey = [string]$node
                if (-not $cycle['status'].Contains($nodeKey)) {
                    $cycle['status'][$nodeKey] = @{}
                }
                $nodeState = $cycle['status'][$nodeKey]

                if (Test-PythonTruthy (Get-MapValue $nodeState ($phase + '_finished') $false)) {
                    continue
                }
                if ($phase -ceq 'hybrid' -and
                    -not (Test-PythonTruthy (Get-MapValue $nodeState 'external_finished' $false))) {
                    continue
                }

                $result = & $run_pass $node $phase $cycle['ende']
                $started += Get-MapValue $result 'gestartet' 0
                & $addResult $result

                if (Test-PythonTruthy (Get-MapValue $result 'zeitfenster_abgelaufen' $false)) {
                    return (& $finish)
                }
                if (-not (Test-PythonTruthy (Get-MapValue $result 'node_nicht_verfuegbar' $false))) {
                    finish_phase $nodeState $phase
                    [void](& $save $state)
                }
            }
        }

        $progress = 0
        foreach ($node in $cycle['nodes']) {
            if ((& $clock) -ge $cycle['ende']) {
                break
            }

            $nodeKey = [string]$node
            $nodeState = Get-MapValue $cycle['status'] $nodeKey @{}
            if (((-not (Test-SequenceContains $local_nodes $node)) -and
                 (-not (Test-SequenceContains $repeat_external $node))) -or
                (-not (Test-PythonTruthy (Get-MapValue $nodeState 'hybrid_finished' $false)))) {
                continue
            }

            if (Test-SequenceContains $local_nodes $node) {
                $phase = 'local'
            }
            else {
                $phase = 'external'
            }

            $result = & $run_pass $node $phase $cycle['ende']
            $started += Get-MapValue $result 'gestartet' 0
            & $addResult $result
            $progress += Get-MapValue $result 'erzeugt' 0

            if (Test-PythonTruthy (Get-MapValue $result 'zeitfenster_abgelaufen' $false)) {
                return (& $finish)
            }
        }

        if ($progress) {
            $idleRounds = 0
        }
        else {
            $idleRounds = if ($started) { 0 } else { $idleRounds + 1 }
            if ($idleRounds -ge 2) {
                break
            }
            if (-not $started) {
                $remaining = $cycle['ende'] - (& $clock)
                [void](& $sleep ([Math]::Min(15, [Math]::Max(0, $remaining))))
                continue
            }

            $remaining = $cycle['ende'] - (& $clock)
            if ($remaining -le 0) {
                break
            }
            [void](& $sleep ([Math]::Min(30, $remaining)))
        }
    }

    return (& $finish)
}
