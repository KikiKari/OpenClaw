#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "0d857d2ad1a58bee5ebb76f179ee8fa4a5bef0008372b31eb3dcdd18157a5949", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "powershell"}
# batch_state.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Durable gateway-side batch and per-attempt records for Actions requests.

.DESCRIPTION
This module does not submit jobs or publish their results. A submitted attempt
is never automatically claimed for execution again after process interruption.
#>

# Import required modules
Add-Type -AssemblyName System.Security

function Initialize-Database {
    param(
        [System.Data.SQLite.SQLiteConnection]$db
    )
    
    $cmd = $db.CreateCommand()
    $cmd.CommandText = @"
CREATE TABLE IF NOT EXISTS actions_batches (
    run_id INTEGER NOT NULL, 
    run_attempt INTEGER NOT NULL, 
    workflow_sha TEXT NOT NULL,
    artifact_id INTEGER NOT NULL, 
    request_json TEXT NOT NULL, 
    request_sha256 TEXT NOT NULL,
    created_at INTEGER NOT NULL, 
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (run_id, run_attempt)
)
"@
    $cmd.ExecuteNonQuery() | Out-Null
    
    $cmd.CommandText = @"
CREATE TABLE IF NOT EXISTS actions_batch_jobs (
    run_id INTEGER NOT NULL, 
    run_attempt INTEGER NOT NULL, 
    job_id TEXT NOT NULL,
    attempt_id TEXT NOT NULL, 
    request_json TEXT NOT NULL, 
    request_sha256 TEXT NOT NULL,
    status TEXT NOT NULL, 
    result_json TEXT, 
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (run_id, run_attempt, job_id),
    UNIQUE (attempt_id)
)
"@
    $cmd.ExecuteNonQuery() | Out-Null
    
    $cmd.CommandText = @"
CREATE TABLE IF NOT EXISTS actions_batch_releases (
    run_id INTEGER NOT NULL, 
    run_attempt INTEGER NOT NULL, 
    job_id TEXT NOT NULL,
    attempt_id TEXT NOT NULL, 
    released_at INTEGER NOT NULL,
    PRIMARY KEY (run_id, run_attempt, job_id)
)
"@
    $cmd.ExecuteNonQuery() | Out-Null
}

function Get-Canonical {
    param(
        [object]$value
    )
    
    $text = $value | ConvertTo-Json -Depth 100 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($text)
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    $hashBytes = $sha256.ComputeHash($bytes)
    $digest = [BitConverter]::ToString($hashBytes).Replace("-", "").ToLower()
    return @{ Text = $text; Digest = $digest }
}

function Connect-ObservationQueue {
    # Assuming SQLite database file path - adjust as needed
    $connectionString = "Data Source=batch_state.db;Version=3;"
    $db = New-Object System.Data.SQLite.SQLiteConnection($connectionString)
    $db.Open()
    return $db
}

function Register-Batch {
    param(
        [hashtable]$manifest
    )
    
    $canonical = Get-Canonical -value $manifest
    $payload = $canonical.Text
    $digest = $canonical.Digest
    $now = [int][double]::Parse((Get-Date -UFormat %s))
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $db.BeginTransaction() | Out-Null
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT request_sha256 FROM actions_batches WHERE run_id=@run_id AND run_attempt=@run_attempt"
        $cmd.Parameters.AddWithValue("@run_id", $manifest.run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $manifest.run_attempt) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if ($reader.Read()) {
            $existingDigest = $reader.GetString(0)
            $reader.Close()
            if ($existingDigest -ne $digest) {
                throw "conflicting batch for workflow attempt"
            }
            $db.Close()
            return $false
        }
        $reader.Close()
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "INSERT INTO actions_batches VALUES (@run_id,@run_attempt,@workflow_sha,@artifact_id,@request_json,@request_sha256,@created_at,@updated_at)"
        $cmd.Parameters.AddWithValue("@run_id", $manifest.run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $manifest.run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@workflow_sha", $manifest.workflow_sha) | Out-Null
        $cmd.Parameters.AddWithValue("@artifact_id", $manifest.artifact_id) | Out-Null
        $cmd.Parameters.AddWithValue("@request_json", $payload) | Out-Null
        $cmd.Parameters.AddWithValue("@request_sha256", $digest) | Out-Null
        $cmd.Parameters.AddWithValue("@created_at", $now) | Out-Null
        $cmd.Parameters.AddWithValue("@updated_at", $now) | Out-Null
        $cmd.ExecuteNonQuery() | Out-Null
        
        $db.Close()
        return $true
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}

function Register-Job {
    param(
        [int]$run_id,
        [int]$run_attempt,
        [hashtable]$job
    )
    
    if (-not $job.ContainsKey("job_id") -or -not ($job.job_id -is [string]) -or 
        -not $job.ContainsKey("attempt_id") -or -not ($job.attempt_id -is [string])) {
        throw "job and attempt identity required"
    }
    
    $canonical = Get-Canonical -value $job
    $payload = $canonical.Text
    $digest = $canonical.Digest
    $now = [int][double]::Parse((Get-Date -UFormat %s))
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $db.BeginTransaction() | Out-Null
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT 1 FROM actions_batches WHERE run_id=@run_id AND run_attempt=@run_attempt"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if (-not $reader.Read()) {
            $reader.Close()
            throw "batch not registered"
        }
        $reader.Close()
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job.job_id) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if ($reader.Read()) {
            $existingDigest = $reader.GetString(0)
            $reader.Close()
            if ($existingDigest -ne $digest) {
                throw "conflicting job identity"
            }
            $db.Close()
            return $false
        }
        $reader.Close()
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "INSERT INTO actions_batch_jobs VALUES (@run_id,@run_attempt,@job_id,@attempt_id,@request_json,@request_sha256,@status,NULL,@updated_at)"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job.job_id) | Out-Null
        $cmd.Parameters.AddWithValue("@attempt_id", $job.attempt_id) | Out-Null
        $cmd.Parameters.AddWithValue("@request_json", $payload) | Out-Null
        $cmd.Parameters.AddWithValue("@request_sha256", $digest) | Out-Null
        $cmd.Parameters.AddWithValue("@status", "pending") | Out-Null
        $cmd.Parameters.AddWithValue("@updated_at", $now) | Out-Null
        $cmd.ExecuteNonQuery() | Out-Null
        
        $db.Close()
        return $true
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}

function Register-Excluded {
    param(
        [int]$run_id,
        [int]$run_attempt,
        [hashtable]$job
    )
    
    $validReasons = @("source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty")
    if (-not $validReasons.Contains($job.excluded_reason) -or 
        -not $job.ContainsKey("job_id") -or -not ($job.job_id -is [string]) -or 
        -not $job.ContainsKey("attempt_id") -or -not ($job.attempt_id -is [string])) {
        throw "invalid pre-submission exclusion"
    }
    
    $canonical = Get-Canonical -value $job
    $payload = $canonical.Text
    $digest = $canonical.Digest
    $now = [int][double]::Parse((Get-Date -UFormat %s))
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $db.BeginTransaction() | Out-Null
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT 1 FROM actions_batches WHERE run_id=@run_id AND run_attempt=@run_attempt"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if (-not $reader.Read()) {
            $reader.Close()
            throw "batch not registered"
        }
        $reader.Close()
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job.job_id) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if ($reader.Read()) {
            $existingDigest = $reader.GetString(0)
            $existingStatus = $reader.GetString(1)
            $reader.Close()
            if ($existingDigest -ne $digest -or $existingStatus -ne "failed") {
                throw "conflicting excluded job"
            }
        } else {
            $reader.Close()
            
            $cmd = $db.CreateCommand()
            $cmd.CommandText = "INSERT INTO actions_batch_jobs VALUES (@run_id,@run_attempt,@job_id,@attempt_id,@request_json,@request_sha256,@status,NULL,@updated_at)"
            $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
            $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
            $cmd.Parameters.AddWithValue("@job_id", $job.job_id) | Out-Null
            $cmd.Parameters.AddWithValue("@attempt_id", $job.attempt_id) | Out-Null
            $cmd.Parameters.AddWithValue("@request_json", $payload) | Out-Null
            $cmd.Parameters.AddWithValue("@request_sha256", $digest) | Out-Null
            $cmd.Parameters.AddWithValue("@status", "failed") | Out-Null
            $cmd.Parameters.AddWithValue("@updated_at", $now) | Out-Null
            $cmd.ExecuteNonQuery() | Out-Null
        }
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "INSERT OR IGNORE INTO actions_batch_releases VALUES (@run_id,@run_attempt,@job_id,@attempt_id,@released_at)"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job.job_id) | Out-Null
        $cmd.Parameters.AddWithValue("@attempt_id", $job.attempt_id) | Out-Null
        $cmd.Parameters.AddWithValue("@released_at", $now) | Out-Null
        $cmd.ExecuteNonQuery() | Out-Null
        
        $db.Close()
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}

function Claim-Job {
    param(
        [int]$run_id,
        [int]$run_attempt,
        [string]$job_id
    )
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $db.BeginTransaction() | Out-Null
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "UPDATE actions_batch_jobs SET status='submitted', updated_at=@updated_at WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id AND status='pending'"
        $cmd.Parameters.AddWithValue("@updated_at", [int][double]::Parse((Get-Date -UFormat %s))) | Out-Null
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $changed = $cmd.ExecuteNonQuery()
        
        if (-not $changed) {
            $db.Close()
            return $null
        }
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT request_json FROM actions_batch_jobs WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if ($reader.Read()) {
            $requestJson = $reader.GetString(0)
            $reader.Close()
            $db.Close()
            return $requestJson | ConvertFrom-Json
        }
        $reader.Close()
        $db.Close()
        return $null
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}

function Get-Job {
    param(
        [int]$run_id,
        [int]$run_attempt,
        [string]$job_id
    )
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = @"
SELECT status,request_json,result_json,
EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id 
AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) 
FROM actions_batch_jobs j 
WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id
"@
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if ($reader.Read()) {
            $status = $reader.GetString(0)
            $jobJson = $reader.GetString(1)
            $resultJson = if (-not $reader.IsDBNull(2)) { $reader.GetString(2) } else { $null }
            $released = [bool]$reader.GetInt32(3)
            $reader.Close()
            $db.Close()
            
            return @{
                status = $status
                job = $jobJson | ConvertFrom-Json
                result = if ($resultJson) { $resultJson | ConvertFrom-Json } else { $null }
                released = $released
            }
        }
        $reader.Close()
        $db.Close()
        return $null
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}

function Record-Release {
    param(
        [int]$run_id,
        [int]$run_attempt,
        [string]$job_id,
        [string]$attempt_id
    )
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $db.BeginTransaction() | Out-Null
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if (-not $reader.Read() -or $reader.GetString(0) -notin @("completed", "failed") -or $reader.GetString(1) -ne $attempt_id) {
            if ($reader) { $reader.Close() }
            throw "release does not match terminal attempt"
        }
        $reader.Close()
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "INSERT OR IGNORE INTO actions_batch_releases VALUES (@run_id,@run_attempt,@job_id,@attempt_id,@released_at)"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $cmd.Parameters.AddWithValue("@attempt_id", $attempt_id) | Out-Null
        $cmd.Parameters.AddWithValue("@released_at", [int][double]::Parse((Get-Date -UFormat %s))) | Out-Null
        $cmd.ExecuteNonQuery() | Out-Null
        
        $db.Close()
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}

function Record-Outcome {
    param(
        [int]$run_id,
        [int]$run_attempt,
        [string]$job_id,
        [string]$attempt_id,
        [string]$status,
        [hashtable]$result = $null
    )
    
    if ($status -notin @("completed", "failed", "unknown")) {
        throw "invalid terminal status"
    }
    
    if ($status -eq "completed" -and (-not $result -or $result.GetType().Name -ne "Hashtable")) {
        throw "completed attempt requires a result"
    }
    
    if ($status -ne "completed" -and $result) {
        throw "only completed attempts have results"
    }
    
    $serialized = if ($result) { (Get-Canonical -value $result).Text } else { $null }
    $now = [int][double]::Parse((Get-Date -UFormat %s))
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $db.BeginTransaction() | Out-Null
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id AND attempt_id=@attempt_id"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $cmd.Parameters.AddWithValue("@attempt_id", $attempt_id) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if (-not $reader.Read()) {
            $reader.Close()
            throw "unknown attempt"
        }
        
        $existingStatus = $reader.GetString(0)
        $existingResult = if (-not $reader.IsDBNull(1)) { $reader.GetString(1) } else { $null }
        $requestJson = $reader.GetString(2)
        $reader.Close()
        
        if ($existingStatus -eq $status -and $existingResult -eq $serialized) {
            $db.Close()
            return $false
        }
        
        if ($existingStatus -notin @("submitted", "unknown") -or ($existingStatus -eq "unknown" -and $status -eq "unknown")) {
            throw "invalid attempt transition"
        }
        
        if ($status -eq "completed") {
            $original = $requestJson | ConvertFrom-Json
            if ($result.status -ne "ok" -or -not ($result.code -is [string]) -or 
                -not $result.code.Trim() -or 
                ($result.ContainsKey("job_id") -and $result.job_id -ne $original.job_id) -or
                ($result.ContainsKey("selected_node") -and $result.selected_node -ne $original.selected_node) -or
                ($result.ContainsKey("target_language") -and $result.target_language -ne $original.target_language)) {
                throw "result does not match submitted job"
            }
        }
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "UPDATE actions_batch_jobs SET status=@status,result_json=@result_json,updated_at=@updated_at WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id AND attempt_id=@attempt_id"
        $cmd.Parameters.AddWithValue("@status", $status) | Out-Null
        $cmd.Parameters.AddWithValue("@result_json", $serialized) | Out-Null
        $cmd.Parameters.AddWithValue("@updated_at", $now) | Out-Null
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $cmd.Parameters.AddWithValue("@attempt_id", $attempt_id) | Out-Null
        $cmd.ExecuteNonQuery() | Out-Null
        
        $db.Close()
        return $true
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}

function Reassign-Pending {
    param(
        [int]$run_id,
        [int]$run_attempt,
        [string]$job_id,
        [string]$node,
        [string]$device_id
    )
    
    if (-not $node -or -not $device_id) {
        throw "invalid node identity"
    }
    
    try {
        $db = Connect-ObservationQueue
        Initialize-Database -db $db
        
        $db.BeginTransaction() | Out-Null
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id"
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $reader = $cmd.ExecuteReader()
        
        if (-not $reader.Read() -or $reader.GetString(0) -ne "pending") {
            if ($reader) { $reader.Close() }
            $db.Close()
            return $null
        }
        
        $jobStatus = $reader.GetString(0)
        $requestJson = $reader.GetString(1)
        $storedDigest = $reader.GetString(2)
        $reader.Close()
        
        $job = $requestJson | ConvertFrom-Json
        $canonical = Get-Canonical -value $job
        $currentDigest = $canonical.Digest
        
        if ($currentDigest -ne $storedDigest) {
            throw "persisted job integrity mismatch"
        }
        
        $job.selected_node = $node
        $job.selected_device_id = $device_id
        $canonical = Get-Canonical -value $job
        $payload = $canonical.Text
        $digest = $canonical.Digest
        
        $cmd = $db.CreateCommand()
        $cmd.CommandText = "UPDATE actions_batch_jobs SET request_json=@request_json,request_sha256=@request_sha256,updated_at=@updated_at WHERE run_id=@run_id AND run_attempt=@run_attempt AND job_id=@job_id AND status='pending' AND request_sha256=@stored_digest"
        $cmd.Parameters.AddWithValue("@request_json", $payload) | Out-Null
        $cmd.Parameters.AddWithValue("@request_sha256", $digest) | Out-Null
        $cmd.Parameters.AddWithValue("@updated_at", [int][double]::Parse((Get-Date -UFormat %s))) | Out-Null
        $cmd.Parameters.AddWithValue("@run_id", $run_id) | Out-Null
        $cmd.Parameters.AddWithValue("@run_attempt", $run_attempt) | Out-Null
        $cmd.Parameters.AddWithValue("@job_id", $job_id) | Out-Null
        $cmd.Parameters.AddWithValue("@stored_digest", $storedDigest) | Out-Null
        $changed = $cmd.ExecuteNonQuery()
        
        $db.Close()
        return if ($changed -eq 1) { $job } else { $null }
    } catch {
        if ($db) { $db.Close() }
        throw $_
    }
}
