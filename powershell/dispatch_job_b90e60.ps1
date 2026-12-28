#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "7d85dab9c73cbe83d8407308fdcbb283d3c94d87992e313d1102d06fca5ca7c2", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "powershell"}
# dispatch_job.py — portiert nach powershell
# Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

<#
Job Dispatcher - Verteilt Jobs auf passende Nodes
#>

$script:DispatchScriptArguments = @($args)

function _job_weight_bytes {
    param(
        [Parameter(Mandatory = $true)][string]$script_path,
        [Parameter(Mandatory = $true)][int]$target_langs_count
    )

    # Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen.
    $item = Get-Item -LiteralPath $script_path -ErrorAction Stop
    return [long]$item.Length * $target_langs_count
}

# Node-Konfiguration
$script:NODES = @{
    node1 = @{ always_available = $true;  capacity = "medium"; priority = 3; description = "Gateway" }
    node2 = @{ always_available = $false; capacity = "high";   priority = 1; description = "ARM Server" }
    node3 = @{ always_available = $false; capacity = "medium"; priority = 4; description = "AMD Server" }
    node4 = @{ always_available = $false; capacity = "low";    priority = 5; device = "Redmi Note 11S" }
    node5 = @{ always_available = $false; capacity = "high";   priority = 2; device = "openclaw-node5-abstractions (Lenovo)" }
    node6 = @{ always_available = $false; device = "Lenovo (Docker)" }
}

$script:NODE_NAMES = @{
    node2 = @("openclaw-node2", "arm64-node", "v2202604104722449961", "v2202604104722449961.taild25fea.ts.net", "100.82.198.122")
    node3 = @("openclaw-node3", "openclaw-node3.taild25fea.ts.net", "100.73.154.125")
    node4 = @("openclaw-node4", "redmi-note-11s", "redmi-note-11s.taild25fea.ts.net", "100.94.134.39")
    node5 = @("openclaw-node5-abstractions", "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202")
    node6 = @("openclaw-node6")
}

function fetch_node_status {
    <#
    Return mapped OpenClaw connection states; null indicates lookup failure.
    #>
    $process = $null
    try {
        $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
        $startInfo.FileName = "openclaw"
        $startInfo.ArgumentList.Add("nodes")
        $startInfo.ArgumentList.Add("status")
        $startInfo.ArgumentList.Add("--json")
        $startInfo.UseShellExecute = $false
        $startInfo.CreateNoWindow = $true
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true

        $process = [System.Diagnostics.Process]::new()
        $process.StartInfo = $startInfo
        if (-not $process.Start()) {
            return $null
        }

        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()

        if (-not $process.WaitForExit(10000)) {
            try { $process.Kill($true) } catch {}
            return $null
        }

        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $null = $stderrTask.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0) {
            return $null
        }

        $payload = ConvertFrom-Json -InputObject $stdout -AsHashtable -ErrorAction Stop
        if ($payload -isnot [System.Collections.IDictionary] -or
            -not $payload.Contains("nodes") -or
            $payload["nodes"] -isnot [System.Collections.IList]) {
            return $null
        }

        $states = @{}
        foreach ($node in $script:NODE_NAMES.Keys) {
            $states[$node] = $false
        }

        foreach ($item in $payload["nodes"]) {
            if ($item -isnot [System.Collections.IDictionary]) {
                continue
            }

            $names = @()
            foreach ($key in @("displayName", "nodeId", "remoteIp")) {
                $value = ""
                if ($item.Contains($key) -and $null -ne $item[$key]) {
                    $value = [string]$item[$key]
                }
                $names += $value.ToLowerInvariant()
            }

            foreach ($node in $script:NODE_NAMES.Keys) {
                $matchesAlias = $false
                foreach ($name in $names) {
                    if ($script:NODE_NAMES[$node] -ccontains $name) {
                        $matchesAlias = $true
                        break
                    }
                }

                if ($matchesAlias -and $item.Contains("connected") -and
                    $item["connected"] -is [bool] -and $item["connected"] -eq $true) {
                    $states[$node] = $true
                }
            }
        }

        $states["node1"] = $true # erfolgreiche Gateway-Statusabfrage
        return $states
    }
    catch {
        return $null
    }
    finally {
        if ($null -ne $process) {
            $process.Dispose()
        }
    }
}

class JobDispatcher {
    [string] get_job_weight([object]$script_path) {
        return $this.get_job_weight($script_path, 1)
    }

    [string] get_job_weight([object]$script_path, [int]$target_langs_count) {
        # Bewertet Job-Gewicht
        $path = [string]$script_path
        if (-not (Test-Path -LiteralPath $path)) {
            return "medium"
        }

        $totalWork = _job_weight_bytes $path $target_langs_count
        if ($totalWork -gt 50000) {
            return "heavy"
        }
        elseif ($totalWork -gt 10000) {
            return "medium"
        }
        else {
            return "light"
        }
    }

    [object] select_node([string]$job_weight) {
        # Wählt besten Node basierend auf Job-Gewicht
        if ($job_weight -ceq "heavy") {
            $preferred = @("node1", "node2", "node5", "node6")
        }
        elseif ($job_weight -ceq "medium") {
            $preferred = @("node1", "node2", "node3", "node6")
        }
        elseif ($job_weight -ceq "light") {
            $preferred = @("node2", "node1", "node3", "node4")
        }
        else {
            throw [System.ArgumentException]::new("Unknown job weight: $job_weight")
        }

        $states = fetch_node_status
        foreach ($nodeId in $preferred) {
            if ($null -ne $states -and $states.ContainsKey($nodeId) -and $states[$nodeId]) {
                return $nodeId
            }
        }
        return $null # kein nachweislich erreichbarer Node
    }

    [bool] check_node_available([string]$node_id) {
        # Den aktuellen Verbindungsstatus statt statischer Verfügbarkeit verwenden.
        $states = fetch_node_status
        return [bool]($null -ne $states -and $states.ContainsKey($node_id) -and $states[$node_id])
    }

    [string] execute_translation([object]$job, [object]$transport) {
        return execute_translation $job $transport
    }

    [bool] _check_mobile_online() {
        # Node4 (Redmi) prüfen.
        return $this.check_node_available("node4")
    }

    [object] dispatch([object]$job_script) {
        return $this.DispatchInternal($job_script, @("perl5"), $null, $null)
    }

    [object] dispatch([object]$job_script, [object[]]$target_langs) {
        return $this.DispatchInternal($job_script, $target_langs, $null, $null)
    }

    [object] dispatch([object]$job_script, [object[]]$target_langs, [object]$source_text) {
        return $this.DispatchInternal($job_script, $target_langs, $source_text, $null)
    }

    [object] dispatch([object]$job_script, [object[]]$target_langs, [object]$source_text, [object]$source_language) {
        return $this.DispatchInternal($job_script, $target_langs, $source_text, $source_language)
    }

    hidden [object] DispatchInternal(
        [object]$job_script,
        [object[]]$target_langs,
        [object]$source_text,
        [object]$source_language
    ) {
        if ($null -eq $target_langs) {
            $target_langs = @("perl5")
        }

        $path = [string]$job_script
        $weight = $this.get_job_weight($path, $target_langs.Count)
        $selectedNode = $this.select_node($weight)
        $translationJobs = @()

        foreach ($language in $target_langs) {
            $job = @{
                job_id = [guid]::NewGuid().ToString()
                source = $path
                target_language = $language
                selected_node = $selectedNode
            }
            if ($null -ne $source_text) {
                $job["source_text"] = $source_text
            }
            if ($null -ne $source_language) {
                $job["source_language"] = $source_language
            }
            $translationJobs += $job
        }

        return @{
            job = $path
            weight = $weight
            selected_node = $selectedNode
            target_langs = $target_langs
            translation_jobs = $translationJobs
            status = $(if ($selectedNode) { "selected" } else { "unavailable" })
        }
    }
}

function execute_translation {
    <#
    Execute via a supplied transport and verify its result belongs to the job.
    #>
    param(
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$job,
        [AllowNull()][object]$transport
    )

    if (-not $job["selected_node"] -or $null -eq $transport) {
        throw [System.InvalidOperationException]::new("no verified node or authorized translation transport")
    }

    if ($transport -is [scriptblock]) {
        $response = & $transport $job
    }
    elseif ($transport -is [System.Delegate]) {
        $response = $transport.DynamicInvoke(@($job))
    }
    else {
        throw [System.InvalidOperationException]::new("no verified node or authorized translation transport")
    }

    if ($response -isnot [System.Collections.IDictionary]) {
        throw [System.ArgumentException]::new("invalid transport response")
    }

    foreach ($key in @("job_id", "selected_node", "target_language")) {
        if (-not $response.Contains($key) -or $response[$key] -cne $job[$key]) {
            throw [System.ArgumentException]::new("transport response does not match job")
        }
    }

    $code = $response["code"]
    if (-not $response.Contains("status") -or $response["status"] -cne "ok" -or
        $code -isnot [string] -or [string]::IsNullOrWhiteSpace($code)) {
        throw [System.ArgumentException]::new("translation did not complete with code")
    }

    return $code
}

function dispatch_abstraction_job {
    <#
    Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag.
    #>
    param(
        [Parameter(Mandatory = $true)][object]$job_script,
        [Parameter(Mandatory = $true)][object[]]$target_langs
    )

    $dispatcher = [JobDispatcher]::new()
    return $dispatcher.dispatch($job_script, $target_langs)
}

function gateway_pass_limit {
    <#
    Only count live, device-bound attempts, never historic completions.
    #>
    param(
        [Parameter(Mandatory = $true)][object]$node,
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$available,
        [Parameter(Mandatory = $true)][object]$current,
        [Parameter(Mandatory = $true)][object]$busy
    )

    $knownNode = $false
    foreach ($key in $script:NODES.Keys) {
        if ([string]$key -ceq [string]$node) {
            $knownNode = $true
            break
        }
    }
    if (-not $knownNode -or -not $available.Contains([string]$node) -or $available[[string]$node] -isnot [bool] -or $available[[string]$node] -ne $true) {
        return 0
    }

    $device = $null
    if ($available.Contains("node_ids") -and $available["node_ids"] -is [System.Collections.IDictionary]) {
        $nodeIds = $available["node_ids"]
        if ($nodeIds.Contains([string]$node)) {
            $device = $nodeIds[[string]$node]
        }
    }

    if (-not $device -or [string]$device -cne [string]$current) {
        return 0
    }

    $isInteger = $busy -is [sbyte] -or $busy -is [byte] -or
        $busy -is [int16] -or $busy -is [uint16] -or
        $busy -is [int32] -or $busy -is [uint32] -or
        $busy -is [int64] -or $busy -is [uint64] -or
        $busy -is [System.Numerics.BigInteger] -or $busy -is [bool]
    if (-not $isInteger) {
        return 0
    }

    $busyCount = if ($busy -is [bool]) { [int]$busy } else { [System.Numerics.BigInteger]$busy }
    $limit = [System.Numerics.BigInteger]4 - $busyCount
    if ($limit -lt 0) {
        return [System.Numerics.BigInteger]0
    }
    return $limit
}

function Invoke-DispatchMain {
    param([string[]]$Arguments)

    $job = $null
    $langs = "perl5"
    $weight = $null
    $execute = $false
    $showHelp = $false

    $usage = "usage: dispatch_job.ps1 --job JOB [--langs LANGS] [--weight {light,medium,heavy}] [--execute]"
    for ($i = 0; $i -lt $Arguments.Count; $i++) {
        $argument = $Arguments[$i]

        if ($argument -eq "--help" -or $argument -eq "-h") {
            $showHelp = $true
            continue
        }
        if ($argument -eq "--execute" -or $argument -eq "-x") {
            $execute = $true
            continue
        }

        $option = $argument
        $inlineValue = $null
        if ($argument -match "^(--[^=]+)=(.*)$") {
            $option = $Matches[1]
            $inlineValue = $Matches[2]
        }

        if ($option -in @("--job", "-j", "--langs", "-l", "--weight", "-w")) {
            if ($null -eq $inlineValue) {
                if ($i + 1 -ge $Arguments.Count) {
                    [Console]::Error.WriteLine("$usage")
                    [Console]::Error.WriteLine("dispatch_job.ps1: error: argument ${option}: expected one argument")
                    return 2
                }
                $i++
                $value = $Arguments[$i]
            }
            else {
                $value = $inlineValue
            }

            switch ($option) {
                { $_ -in @("--job", "-j") } { $job = $value; break }
                { $_ -in @("--langs", "-l") } { $langs = $value; break }
                { $_ -in @("--weight", "-w") } { $weight = $value; break }
            }
            continue
        }

        [Console]::Error.WriteLine("$usage")
        [Console]::Error.WriteLine("dispatch_job.ps1: error: unrecognized arguments: $argument")
        return 2
    }

    if ($showHelp) {
        Write-Output "Dispatch job to optimal node"
        Write-Output $usage
        Write-Output ""
        Write-Output "options:"
        Write-Output "  -h, --help            show this help message and exit"
        Write-Output "  -j JOB, --job JOB     Path to job script"
        Write-Output "  -l LANGS, --langs LANGS"
        Write-Output "                        Comma-separated target languages"
        Write-Output "  -w {light,medium,heavy}, --weight {light,medium,heavy}"
        Write-Output "                        Force job weight"
        Write-Output "  -x, --execute         Actually execute on selected node"
        return 0
    }

    if ($null -eq $job) {
        [Console]::Error.WriteLine("$usage")
        [Console]::Error.WriteLine("dispatch_job.ps1: error: the following arguments are required: --job/-j")
        return 2
    }

    if ($null -ne $weight -and $weight -cnotin @("light", "medium", "heavy")) {
        [Console]::Error.WriteLine("$usage")
        [Console]::Error.WriteLine("dispatch_job.ps1: error: argument --weight/-w: invalid choice: '$weight' (choose from 'light', 'medium', 'heavy')")
        return 2
    }

    if (-not (Test-Path -LiteralPath $job)) {
        Write-Output "❌ Job not found: $job"
        return 1
    }

    $targetLangs = $langs.Split(',')
    $dispatcher = [JobDispatcher]::new()
    if ($null -ne $weight) {
        $selectedWeight = $weight
    }
    else {
        $selectedWeight = $dispatcher.get_job_weight($job, $targetLangs.Count)
    }

    $selectedNode = $dispatcher.select_node($selectedWeight)
    $item = Get-Item -LiteralPath $job -ErrorAction Stop
    $selectedNodeDisplay = if ($null -eq $selectedNode) { "None" } else { [string]$selectedNode }

    Write-Output "📦 Job Dispatch Information"
    Write-Output ("=" * 50)
    Write-Output "Job: $job"
    Write-Output "Size: $($item.Length) bytes"
    Write-Output "Target langs: $($targetLangs -join ', ')"
    Write-Output "Job weight: $selectedWeight"
    Write-Output "Selected node: $selectedNodeDisplay"
    Write-Output ("=" * 50)

    if ($execute) {
        [Console]::Error.WriteLine("`nTranslation dispatch on $selectedNodeDisplay is not implemented.")
        return 1
    }

    $scriptName = if ($PSCommandPath) { $PSCommandPath } else { "dispatch_job.ps1" }
    Write-Output "`n💡 To execute: $scriptName --job $job --execute"
    return 0
}

if ($MyInvocation.InvocationName -ne ".") {
    exit (Invoke-DispatchMain -Arguments $script:DispatchScriptArguments)
}
