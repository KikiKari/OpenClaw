#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "c783b3ced751a7b06bed7912bb61eefd0acbef89f59ed82335690c345ef5efc3", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "powershell"}
# actions_batch_wakeup.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Wake the normal observer for active, undelivered Actions requests.
#>

function Get-PendingRequests {
    param(
        [Parameter(Mandatory=$true)]
        [array]$Requests
    )
    
    # In PowerShell, we'll use SQLite via .NET SQLite library or sqlite3 executable
    # For simplicity, assuming sqlite3 command line tool is available
    
    $dbPath = "$env:HOME/.observation_queue.db"  # Adjust path as needed
    if (-not (Test-Path $dbPath)) {
        Write-Warning "Database not found at $dbPath"
        return $Requests
    }
    
    $pendingRequests = @()
    
    foreach ($request in $Requests) {
        $runId = $request.run_id
        $runAttempt = $request.run_attempt
        
        # Query to check if request is already confirmed
        $query = "SELECT 1 FROM actions_result_outbox WHERE run_id='$runId' AND run_attempt='$runAttempt' AND status_confirmed=1"
        
        try {
            $result = sqlite3 $dbPath "$query" 2>$null
            if (-not $result) {
                $pendingRequests += $request
            }
        } catch {
            # If query fails, assume it's pending
            $pendingRequests += $request
        }
    }
    
    return $pendingRequests
}

function Invoke-WakeObserver {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Token,
        [scriptblock]$Discover = ${function:Get-DiscoverActions},
        [scriptblock]$Start = ${function:Start-ProcessWrapper}
    )
    
    # Get discovered requests
    $requests = & $Discover $Token
    
    # Filter pending requests
    $pendingRequests = Get-PendingRequests -Requests $requests
    
    if ($pendingRequests.Count -eq 0) {
        return 'not_needed'
    }
    
    # Start the service
    try {
        $result = Start-Process -FilePath "systemctl" -ArgumentList "--user","start","--no-block","openclaw-actions-batch-observer.service" -PassThru -Wait -WindowStyle.Hidden -ErrorAction Stop
        if ($result.ExitCode -ne 0) {
            throw "observer_wakeup_failed"
        }
        return 'requested'
    } catch {
        throw "observer_wakeup_failed"
    }
}

# Placeholder functions to match Python behavior
function Get-DiscoverActions {
    param($token)
    # This would implement github_actions_inbox.discover functionality
    # Return array of request objects with run_id and run_attempt properties
    return @()
}

function Start-ProcessWrapper {
    param($args)
    # Wrapper around Start-Process to match subprocess.run behavior
    return Start-Process @args
}

# Export function for module usage
Export-ModuleMember -Function Invoke-WakeObserver
