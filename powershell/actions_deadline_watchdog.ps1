#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "20c0dddb7408214d522a7e337f4990cdc5114d0c7e045ad2da5fa727ba276832", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "powershell"}
# actions_deadline_watchdog.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Cancel only over-age Projects abstraction runs, including queued runs.
#>
param()

$BASE = 'https://api.github.com/repos/KikiKari/Projects/actions'
$WORKFLOW = 'abstraktionen.yml'
$MAX_AGE_SECONDS = 5 * 60 * 60
$ACTIVE = @('queued', 'in_progress', 'waiting', 'pending')
$LOG = 'actions-deadline-watchdog'

function Request-Json {
    param(
        [string]$Url,
        [string]$Token,
        [string]$Method = 'GET'
    )
    
    $headers = @{
        Authorization = "Bearer $Token"
        Accept = 'application/vnd.github+json'
        'User-Agent' = 'openclaw-actions-deadline-watchdog'
    }
    
    try {
        $params = @{
            Uri = $Url
            Method = $Method
            Headers = $headers
            TimeoutSec = 20
        }
        
        if ($Method -eq 'POST') {
            $params.Body = ''
        }
        
        $response = Invoke-WebRequest @params
        if ($response.RawContentLength -gt 2000000) {
            throw 'response_too_large'
        }
        return $response.Content | ConvertFrom-Json
    } catch {
        throw $_
    }
}

function Poll {
    param(
        [string]$Token,
        [datetime]$Now = (Get-Date).ToUniversalTime(),
        [scriptblock]$RequestFunction = ${function:Request-Json}
    )
    
    if (-not $Token) {
        throw 'github_credential_missing'
    }
    
    $seen = @{}
    $outcomes = @()
    
    foreach ($status in $ACTIVE) {
        for ($page = 1; $page -le 100; $page++) {
            $url = "$BASE/workflows/$WORKFLOW/runs?status=$status&per_page=100&page=$page"
            $data = & $RequestFunction $url $Token
            
            if (-not $data.PSObject.Properties.Name.Contains('workflow_runs')) {
                throw 'invalid_github_response'
            }
            
            $runs = $data.workflow_runs
            if ($null -eq $runs -or $runs.GetType().Name -ne 'Object[]') {
                throw 'invalid_github_response'
            }
            
            foreach ($run in $runs) {
                $rid = $run.id
                $created = $run.created_at
                
                if ($null -eq $rid -or $null -eq $created -or $seen.ContainsKey($rid)) {
                    continue
                }
                
                $seen[$rid] = $true
                
                try {
                    $started = [DateTime]::Parse($created.Replace('Z', '+00:00'))
                } catch {
                    continue
                }
                
                if ($null -eq $started.Kind -or $started.Kind -eq 'Unspecified') {
                    continue
                }
                
                $age = ($Now - $started).TotalSeconds
                
                if ($age -lt $MAX_AGE_SECONDS) {
                    if (($status -eq 'queued' -or $status -eq 'waiting' -or $status -eq 'pending') -and $age -ge 3600) {
                        $outcomes += ,@($rid, 'workflow_queue_wait_long')
                    }
                    
                    if ($status -eq 'in_progress') {
                        try {
                            for ($jobPage = 1; $jobPage -le 100; $jobPage++) {
                                $jobUrl = "$BASE/runs/$rid/jobs?per_page=100&page=$jobPage"
                                $response = & $RequestFunction $jobUrl $Token
                                
                                if (-not $response.PSObject.Properties.Name.Contains('jobs')) {
                                    throw 'invalid_github_response'
                                }
                                
                                $jobs = $response.jobs
                                if ($null -eq $jobs -or $jobs.GetType().Name -ne 'Object[]') {
                                    throw 'invalid_github_response'
                                }
                                
                                foreach ($job in $jobs) {
                                    $steps = $job.steps
                                    if ($null -eq $steps) { continue }
                                    
                                    foreach ($step in $steps) {
                                        if ($step.status -ne 'in_progress' -or -not $step.started_at) { continue }
                                        
                                        try {
                                            $when = [DateTime]::Parse($step.started_at.Replace('Z', '+00:00'))
                                        } catch {
                                            continue
                                        }
                                        
                                        if ($null -eq $when.Kind -or $when.Kind -eq 'Unspecified' -or 
                                            ($Now - $when).TotalSeconds -lt 1800) { continue }
                                        
                                        if ($step.name -eq 'Gateway-Auftrag vorbereiten') {
                                            $outcomes += ,@($rid, 'workflow_source_preparation_slow')
                                        } elseif ($step.name -eq 'Ergebnis empfangen und pruefen') {
                                            $outcomes += ,@($rid, 'workflow_gateway_result_wait_long')
                                        }
                                    }
                                }
                                
                                if ($jobs.Count -lt 100) { break }
                            }
                            
                            if ($jobPage -gt 100) {
                                throw 'pagination_limit'
                            }
                        } catch {
                            $outcomes += ,@($rid, 'watchdog_job_inspection_unavailable')
                        }
                    }
                    continue
                }
                
                try {
                    & $RequestFunction "$BASE/runs/$rid/cancel" $Token 'POST' > $null
                    if ($status -eq 'in_progress') {
                        $outcomes += ,@($rid, 'workflow_run_age_exceeded')
                    } else {
                        $outcomes += ,@($rid, 'workflow_queue_delay_exceeded')
                    }
                } catch [System.Net.WebException] {
                    $webEx = $_.Exception
                    if ($webEx.Response.StatusCode -eq 409) {
                        $outcomes += ,@($rid, 'already_terminal')
                    } else {
                        $outcomes += ,@($rid, 'cancel_failed')
                    }
                } catch {
                    $outcomes += ,@($rid, 'cancel_failed')
                }
            }
            
            if ($runs.Count -lt 100) { break }
        }
        
        if ($page -gt 100) {
            throw 'pagination_limit'
        }
    }
    
    return $outcomes
}

function Main {
    $token = $env:GITHUB_TOKEN ?? $env:GH_TOKEN ?? $env:GH_ACCESS_TOKEN ?? ''
    
    try {
        $results = Poll $token
        foreach ($result in $results) {
            $rid = $result[0]
            $status = $result[1]
            Write-Warning "run=$rid status=$status"
            
            # dependabot_monitor.health call would go here if available
            # dependabot_monitor.health('actions_watchdog', $rid.ToString(), $status)
        }
        
        # batch wakeup call would go here if available
        # $wakeResult = wake($token)
        # Write-Host "batch_wakeup=$wakeResult"
        
        # dependabot_monitor.health('actions_watchdog', 'global', 'ok')
        
    } catch {
        $state = 'watchdog_unavailable'
        $exceptionType = $_.Exception.GetType().Name
        
        switch ($true) {
            { $_.Exception.Message -eq 'github_credential_missing' } {
                $state = 'watchdog_github_auth_unavailable'
            }
            { $_.Exception.Message -eq 'invalid_github_response' } {
                $state = 'watchdog_github_response_invalid'
            }
            { $_.Exception.Message -eq 'pagination_limit' } {
                $state = 'watchdog_pagination_incomplete'
            }
            { $_.Exception -is [System.Net.WebException] -and 
              ($_.Exception.Response.StatusCode -eq 401 -or $_.Exception.Response.StatusCode -eq 403) } {
                $state = 'watchdog_github_auth_unavailable'
            }
        }
        
        Write-Error "watchdog_failed state=$state type=$exceptionType"
        
        try {
            # dependabot_monitor.health('actions_watchdog', 'global', $state)
        } catch {
            Write-Error 'watchdog_health_unavailable'
        }
        
        return 1
    }
    
    return 0
}

exit (Main)
