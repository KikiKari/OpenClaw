#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "cbb16599fcda7593ec6652d60baae567a4902ea0d90142524bfb600bf659712c", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "powershell"}
# batch_results.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Versioned, run-bound result envelopes for the Projects runner.
#>

function ConvertTo-CanonicalJson {
    param(
        [Parameter(Mandatory=$true)]
        [hashtable]$InputObject
    )
    
    # Convert hashtable to ordered dictionary with sorted keys
    $sortedDict = [ordered]@{}
    $keys = $InputObject.Keys | Sort-Object
    foreach ($key in $keys) {
        $sortedDict[$key] = $InputObject[$key]
    }
    
    # Convert to JSON without extra whitespace and encode as UTF-8 bytes
    $json = $sortedDict | ConvertTo-Json -Depth 10 -Compress
    return [System.Text.Encoding]::UTF8.GetBytes($json)
}

function Validate-Jobs {
    param(
        [array]$Jobs,
        [int]$Count
    )
    
    # This function would need to be implemented based on github_actions_inbox logic
    # For now we'll assume it validates that jobs array matches expected count
    if ($Jobs.Count -ne $Count) {
        throw "Job count mismatch: expected $Count, got $($Jobs.Count)"
    }
}

function Build-BatchResults {
    <#
    .SYNOPSIS
    Serialize terminal results; incomplete batches must stay pending.
    #>
    param(
        [hashtable]$Manifest,
        [array]$Records
    )
    
    Validate-Jobs -Jobs $Manifest.jobs -Count $Manifest.count
    
    if ($Records.Count -ne $Manifest.jobs.Count) {
        throw "batch result count mismatch"
    }
    
    $outputs = @()
    
    for ($i = 0; $i -lt $Manifest.jobs.Count; $i++) {
        $request = $Manifest.jobs[$i]
        $record = $Records[$i]
        
        if ($null -eq $record -or $record.GetType().Name -ne 'Hashtable' -or 
            ($record.status -ne 'completed' -and $record.status -ne 'failed')) {
            throw "batch has unresolved jobs"
        }
        
        if ($record.released -ne $true) {
            throw "batch has unconfirmed releases"
        }
        
        $job = if ($null -ne $record.job) { $record.job } else { @{} }
        
        if (($job.job_id -ne $request.job_id) -or 
            ($job.source_sha256 -ne $request.source_sha256) -or
            ($job.source_language -ne $request.source_language) -or
            ($job.target_language -ne $request.target_language)) {
            throw "result does not match request"
        }
        
        $entry = @{
            job_id = $request.job_id
            source_sha256 = $request.source_sha256
            target_language = $request.target_language
            status = $record.status
        }
        
        if ($record.status -eq 'completed') {
            $result = if ($null -ne $record.result) { $record.result } else { @{} }
            $code = $result.code
            
            if (($result.status -ne 'ok') -or 
                ($null -eq $code) -or 
                (-not ($code.Trim())) -or
                ($result.job_id -ne $job.job_id) -or
                ($result.target_language -ne $job.target_language) -or
                ($result.selected_node -ne $job.selected_node)) {
                throw "invalid node result"
            }
            
            $codeBytes = [System.Text.Encoding]::UTF8.GetBytes($code)
            $sha256 = [System.Security.Cryptography.SHA256]::Create()
            $hashBytes = $sha256.ComputeHash($codeBytes)
            $codeSha256 = [BitConverter]::ToString($hashBytes).Replace('-', '').ToLower()
            
            $entry.code = $code
            $entry.code_sha256 = $codeSha256
            $entry.selected_node = $job.selected_node
            $entry.attempt_id = $job.attempt_id
        }
        
        $outputs += $entry
    }
    
    $value = @{
        version = 1
        run_id = $Manifest.run_id
        run_attempt = $Manifest.run_attempt
        workflow_sha = $Manifest.workflow_sha
        results = $outputs
    }
    
    return ConvertTo-CanonicalJson -InputObject $value
}

function Verify-BatchResults {
    <#
    .SYNOPSIS
    Check run, job identity and content hashes before runner validation.
    #>
    param(
        [byte[]]$Data,
        [hashtable]$Manifest
    )
    
    if ($null -eq $Data -or $Data.Length -gt (100 * 1024 * 1024)) {
        throw "invalid result envelope size"
    }
    
    Validate-Jobs -Jobs $Manifest.jobs -Count $Manifest.count
    
    $jsonString = [System.Text.Encoding]::UTF8.GetString($Data)
    $value = $jsonString | ConvertFrom-Json -AsHashtable
    
    if ($null -eq $value -or $value.GetType().Name -ne 'Hashtable' -or
        ($value.Keys -join ',') -ne 'version,run_id,run_attempt,workflow_sha,results') {
        throw "invalid result envelope"
    }
    
    if ($value.version -ne 1 -or
        $value.run_id -ne $Manifest.run_id -or
        $value.run_attempt -ne $Manifest.run_attempt -or
        $value.workflow_sha -ne $Manifest.workflow_sha) {
        throw "result run mismatch"
    }
    
    $results = $value.results
    
    if ($results.GetType().Name -ne 'Object[]' -or $results.Count -ne $Manifest.jobs.Count) {
        throw "result count mismatch"
    }
    
    for ($i = 0; $i -lt $Manifest.jobs.Count; $i++) {
        $expected = $Manifest.jobs[$i]
        $actual = $results[$i]
        
        if ($null -eq $actual -or $actual.GetType().Name -ne 'Hashtable' -or
            $actual.job_id -ne $expected.job_id -or
            $actual.source_sha256 -ne $expected.source_sha256 -or
            $actual.target_language -ne $expected.target_language) {
            throw "result identity mismatch"
        }
        
        if ($actual.status -eq 'failed') {
            $actualKeys = $actual.Keys -join ','
            if ($actualKeys -ne 'job_id,source_sha256,target_language,status') {
                throw "invalid failed result"
            }
        }
        elseif ($actual.status -eq 'completed') {
            $requiredKeys = 'job_id,source_sha256,target_language,status,code,code_sha256,selected_node,attempt_id'
            $actualKeys = $actual.Keys | Sort-Object | Join-String -Separator ','
            $requiredKeysSorted = $requiredKeys.Split(',') | Sort-Object | Join-String -Separator ','
            
            if ($actualKeys -ne $requiredKeysSorted) {
                throw "invalid completed result"
            }
            
            $code = $actual.code
            if ([string]::IsNullOrWhiteSpace($code)) {
                throw "invalid result content"
            }
            
            $codeBytes = [System.Text.Encoding]::UTF8.GetBytes($code)
            $sha256 = [System.Security.Cryptography.SHA256]::Create()
            $hashBytes = $sha256.ComputeHash($codeBytes)
            $computedCodeSha256 = [BitConverter]::ToString($hashBytes).Replace('-', '').ToLower()
            
            if ($computedCodeSha256 -ne $actual.code_sha256 -or
                [string]::IsNullOrWhiteSpace($actual.selected_node) -or
                [string]::IsNullOrWhiteSpace($actual.attempt_id)) {
                throw "invalid result content"
            }
        }
        else {
            throw "nonterminal result"
        }
    }
    
    return $value
}
