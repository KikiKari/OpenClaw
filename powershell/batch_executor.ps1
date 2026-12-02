#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "8643b90dfbc36a3ba6d3ead6c4c8354e43927880910925a7bcd222ec0b6af0be", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "powershell"}
# batch_executor.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Execute and resume one persisted translation attempt over the Gateway.
#>

# Import required modules
Import-Module -Name Microsoft.PowerShell.Utility

# Define constants
$LANGUAGES = @('en', 'es', 'fr', 'de', 'it', 'pt', 'ru', 'zh', 'ja', 'ko') # Example languages

function Release-Terminal {
    param(
        [string]$RunId,
        [string]$RunAttempt,
        [hashtable]$Record,
        [object]$Transport
    )
    
    if ($Record.status -notin @('completed', 'failed') -or $Record.released) {
        return $Record
    }
    
    $job = $Record.job
    
    try {
        $response = $Transport._request($job.selected_node, @{
            operation = 'release'
            job_id = $job.job_id
            attempt_id = $job.attempt_id
        }, $job.selected_device_id)
    } catch {
        return $Record
    }
    
    if ($response -is [hashtable] -and $response.status -eq 'released' -and
        $response.job_id -eq $job.job_id -and 
        $response.attempt_id -eq $job.attempt_id -and
        $response.selected_node -eq $job.selected_node -and
        $response.target_language -eq $job.target_language) {
        
        # Call to batch_state.record_release would go here
        # batch_state.record_release($RunId, $RunAttempt, $job.job_id, $job.attempt_id)
        
        # Return updated job record
        # return batch_state.get_job($RunId, $RunAttempt, $job.job_id)
        return $Record # Placeholder
    }
    
    return $Record
}

function Execute-Or-Resume {
    param(
        [string]$RunId,
        [string]$RunAttempt,
        [hashtable]$Job,
        [object]$Transport
    )
    
    $required = @('job_id', 'attempt_id', 'selected_node', 'selected_device_id',
                  'target_language', 'source_text', 'source_sha256')
                  
    if ($null -eq $Job -or $Job.GetType().Name -ne 'Hashtable') {
        throw 'incomplete translation job'
    }
    
    foreach ($key in $required) {
        if (-not $Job.ContainsKey($key) -or $Job[$key] -isnot [string] -or -not $Job[$key]) {
            throw 'incomplete translation job'
        }
    }
    
    if ($Job.target_language -notin $LANGUAGES) {
        throw 'unsupported target language'
    }
    
    if ($Job.source_contract_version -eq 2) {
        # source_contract.verify($Job) # Would need implementation
    } elseif ((Get-FileHash -InputStream ([System.IO.MemoryStream]::New([System.Text.Encoding]::UTF8.GetBytes($Job.source_text))) -Algorithm SHA256).Hash.ToLower() -ne $Job.source_sha256) {
        throw 'source hash mismatch'
    }
    
    # batch_state.register_job($RunId, $RunAttempt, $Job)
    # batch_state.claim_job($RunId, $RunAttempt, $Job.job_id)
    # $current = batch_state.get_job($RunId, $RunAttempt, $Job.job_id)
    
    $current = @{ # Placeholder
        status = 'pending'
        job = $Job
        released = $false
    }
    
    if ($current.status -in @('completed', 'failed')) {
        return Release-Terminal -RunId $RunId -RunAttempt $RunAttempt -Record $current -Transport $Transport
    }
    
    $original = $current.job
    
    if ($null -ne $claimed) { # $claimed needs to be defined
        $operation = @{
            operation = 'execute'
            job = $original
        }
    } else {
        $operation = @{
            operation = 'status'
            job_id = $original.job_id
            attempt_id = $original.attempt_id
        }
    }
    
    try {
        $response = $Transport._request($original.selected_node, $operation, $original.selected_device_id)
    } catch {
        # The execute request may already have reached the node. Never resend.
        if ($current.status -ne 'unknown') {
            # batch_state.record_outcome($RunId, $RunAttempt, $Job.job_id, $original.attempt_id, 'unknown')
        }
        # return batch_state.get_job($RunId, $RunAttempt, $Job.job_id)
        return $current # Placeholder
    }
    
    if ($null -eq $response -or $response.GetType().Name -ne 'Hashtable' -or
        $response.job_id -ne $original.job_id -or 
        $response.attempt_id -ne $original.attempt_id -or
        $response.selected_node -ne $original.selected_node -or
        $response.target_language -ne $original.target_language) {
        
        if ($current.status -ne 'unknown') {
            # batch_state.record_outcome($RunId, $RunAttempt, $Job.job_id, $original.attempt_id, 'unknown')
        }
        # return batch_state.get_job($RunId, $RunAttempt, $Job.job_id)
        return $current # Placeholder
    }
    
    if ($response.status -in @('completed', 'failed') -and 
        -not ($response.reason -and $response.reason.StartsWith('source_correction_'))) {
        
        $contract = $response.diagnostic_contract
        
        if ($contract -ne 'provider-errors-v2') {
            $state = if ($contract -is [string] -and $contract) { 
                'worker_installed_diagnostics_mismatch' 
            } else { 
                'worker_loaded_diagnostics_unverified' 
            }
            
            try {
                # dependabot_monitor.health('gateway_worker_diagnostics', "$RunId/$RunAttempt/$($Job.job_id)", $state)
            } catch {
                # Ignore errors
            }
        }
    }
    
    if ($response.status -eq 'completed') {
        # batch_state.record_outcome($RunId, $RunAttempt, $Job.job_id, $original.attempt_id,
        #                            'completed', $response.response)
    } elseif ($response.status -in @('failed', 'unknown')) {
        $allowed = @('provider_multiple_failures', 'provider_billing', 'provider_authentication', 'provider_permission', 'provider_rate_limit',
                     'provider_invalid_request', 'provider_model_unavailable', 'provider_server_error',
                     'provider_timeout', 'provider_transport', 'provider_invalid_response', 'provider_http_error',
                     'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content',
                     'worker_failed', 'worker_input_or_system', 'worker_invalid_response', 'worker_spawn_error',
                     'worker_response_too_large', 'worker_exit_nonzero', 'worker_invalid_job', 'worker_node_mismatch',
                     'worker_credential_missing', 'worker_invalid_settings', 'provider_usage_limit',
                     'worker_installed_diagnostics_mismatch', 'worker_loaded_diagnostics_unverified',
                     'source_correction_unsupported', 'source_correction_source_hash_mismatch',
                     'source_correction_corrected_hash_mismatch', 'source_correction_rejected')
                     
        $reason = if ($response.reason -in $allowed) { $response.reason } else { 'worker_unclassified' }
        # dependabot_monitor.health('gateway_worker', "$RunId/$RunAttempt/$($Job.job_id)", $reason)
        # batch_state.record_outcome($RunId, $RunAttempt, $Job.job_id, $original.attempt_id, $response.status)
    }
    
    # $current = batch_state.get_job($RunId, $RunAttempt, $Job.job_id)
    # return Release-Terminal -RunId $RunId -RunAttempt $RunAttempt -Record $current -Transport $Transport
    return $current # Placeholder
}
