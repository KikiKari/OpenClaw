# abstraction-provenance: {"artifact_sha256": "c8709ffe17513bdc6e2b29871575a7c0bf3fe251b42a646c7e3960b27b36ad26", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "powershell"}
# batch_preparer.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# Prepare authenticated, content-checked Gateway translation jobs.
using namespace System.Collections.Generic
using namespace System.Net.Http
using namespace System.Text
using namespace System.Security.Cryptography
using namespace System.IO
using namespace System.Text.RegularExpressions

# Load required modules
$ErrorActionPreference = "Stop"

# Constants
$SCRIPTS = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"

# Helper: quote URL path segments
function Invoke-UrlEncode {
    param([string]$InputString)
    return [uri]::EscapeDataString($InputString)
}

# Helper: URL encode query parameters
function Invoke-UrlEncodeQuery {
    param([hashtable]$Parameters)
    $parts = @()
    foreach ($key in $Parameters.Keys) {
        $parts += "$(Invoke-UrlEncode $key)=$(Invoke-UrlEncode $Parameters[$key])"
    }
    return ($parts -join "&")
}

# Helper: SHA256 hash
function Get-SHA256Hash {
    param([byte[]]$Bytes)
    $hasher = [SHA256]::Create()
    $bytes = $hasher.ComputeHash($Bytes)
    $hasher.Dispose()
    return -join ($bytes | ForEach-Object { $_.ToString("x2") })
}

# Helper: Base64 decode
function ConvertFrom-Base64 {
    param([string]$Base64String)
    return [Convert]::FromBase64String($Base64String)
}

# Helper: Load Python-like module from file
function Load-Manager {
    param([string]$ScriptsPath = $SCRIPTS)
    $managerPath = Join-Path $ScriptsPath "ABSTRACTIONS_MANAGER.py"
    if (-not (Test-Path $managerPath)) {
        throw "manager unavailable"
    }
    # Simulate Python module loading by executing script in a new scope
    $manager = & $managerPath
    if (-not $manager) {
        throw "manager unavailable"
    }
    return $manager
}

# Custom exception class
class SourceExcluded : Exception {
    [string]$Reason
    SourceExcluded([string]$Reason) : base("source contains excluded credentials" -eq $Reason ? "source contains excluded credentials" : $Reason) {
        $this.Reason = $Reason
    }
}

# Simulated API call (placeholder for api_json)
function Invoke-GitHubApiJson {
    param(
        [string]$Path,
        [string]$Token
    )
    $url = "https://api.github.com$Path"
    $headers = @{
        "Authorization" = "token $Token"
        "Accept" = "application/vnd.github.v3+json"
    }
    try {
        $response = Invoke-RestMethod -Uri $url -Headers $headers -Method Get
        return $response
    } catch {
        Write-Error "GitHub API request failed: $_"
        return $null
    }
}

# Simulated decision_policy functions (stubs)
function Get-ArtifactEvidence {
    param(
        [string]$Repository,
        [string]$Path,
        [string]$CommitSha,
        [string]$ContentSha256,
        [string]$Reason
    )
    return [PSCustomObject]@{
        repository = $Repository
        path = $Path
        commit_sha = $CommitSha
        content_sha256 = $ContentSha256
        reason = $Reason
    }
}

function Connect-Database {
    param()
    # Placeholder: return a mock DB object
    return [PSCustomObject]@{
        # In real implementation, this would return a real DB connection
    }
}

function Test-IsCredentialSourceExcluded {
    param(
        $db,
        $evidence
    )
    # Placeholder: always return false
    return $false
}

function Invoke-ExcludeCredentialSource {
    param(
        $db,
        $evidence
    )
    # Placeholder: no-op
}

function Invoke-AssessSourceExclusion {
    param(
        $db,
        $evidence
    )
    # Placeholder: no-op
}

# Simulated source_contract.propose (placeholder)
function Invoke-ProposeCorrection {
    param(
        [string]$Text,
        [string]$SourceSha256,
        [string]$SourceLanguage
    )
    # Placeholder: return empty correction
    return $null
}

# Main function: fetch_source
function Fetch-Source {
    param(
        [hashtable]$Item,
        [string]$Token,
        $Manager
    )
    $path = Invoke-UrlEncode $Item["source_path"]
    $query = Invoke-UrlEncodeQuery @{
        ref = $Item["source_commit"]
    }
    $apiPath = "/repos/$($Item['source_repository'])/contents/$path?$query"
    $data = Invoke-GitHubApiJson -Path $apiPath -Token $Token
    if (-not $data -or $data.type -ne "file" -or $data.encoding -ne "base64") {
        throw "source content unavailable"
    }
    $raw = ConvertFrom-Base64 $data.content
    $sha256 = Get-SHA256Hash $raw
    if ($sha256 -ne $Item["source_sha256"]) {
        throw "source identity mismatch"
    }
    $suffix = [System.IO.Path]::GetExtension($Item["source_path"]).ToLower()
    if ($Manager.QUELLSPRACHEN[$suffix] -ne $Item["source_language"]) {
        throw "source language mismatch"
    }

    # Credential checks
    $evidence = Get-ArtifactEvidence `
        -Repository $Item["source_repository"] `
        -Path $Item["source_path"] `
        -CommitSha $Item["source_commit"] `
        -ContentSha256 $Item["source_sha256"] `
        -Reason "source_contains_credentials"

    if ($raw.Length -gt $Manager.MAX_BYTES) {
        $large = Get-ArtifactEvidence `
            -Repository $evidence.repository `
            -Path $evidence.path `
            -CommitSha $evidence.commit_sha `
            -ContentSha256 $evidence.content_sha256 `
            -Reason "source_too_large"
        $db = Connect-Database
        Invoke-AssessSourceExclusion -db $db -evidence $large
        throw [SourceExcluded]::new("source_too_large")
    }

    $db = Connect-Database
    if (Test-IsCredentialSourceExcluded -db $db -evidence $evidence) {
        throw [SourceExcluded]::new("source_contains_credentials")
    }

    $raiseAfterCommit = $false
    if ($Manager.enthaelt_zugangsdaten($raw)) {
        Invoke-ExcludeCredentialSource -db $db -evidence $evidence
        $raiseAfterCommit = $true
    }

    if ($raiseAfterCommit) {
        throw [SourceExcluded]::new("source_contains_credentials")
    }

    try {
        $text = [System.Text.Encoding]::UTF8.GetString($raw)
    } catch {
        $invalid = Get-ArtifactEvidence `
            -Repository $evidence.repository `
            -Path $evidence.path `
            -CommitSha $evidence.commit_sha `
            -ContentSha256 $evidence.content_sha256 `
            -Reason "source_invalid_utf8"
        $db = Connect-Database
        Invoke-AssessSourceExclusion -db $db -evidence $invalid
        throw [SourceExcluded]::new("source_invalid_utf8")
    }

    if (-not $text.Trim()) {
        $empty = Get-ArtifactEvidence `
            -Repository $evidence.repository `
            -Path $evidence.path `
            -CommitSha $evidence.commit_sha `
            -ContentSha256 $evidence.content_sha256 `
            -Reason "source_empty"
        $db = Connect-Database
        Invoke-AssessSourceExclusion -db $db -evidence $empty
        throw [SourceExcluded]::new("source_empty")
    }

    return $text
}

# Main function: prepare
function Prepare-Jobs {
    param(
        [hashtable]$Manifest,
        [string]$Token,
        $Transport
    )
    # validate_jobs (placeholder)
    if ($Manifest.jobs.Count -ne $Manifest.count) {
        throw "job count mismatch"
    }

    $manager = Load-Manager
    $available = $Transport.available()
    $nodeIds = $available.node_ids
    if (-not ($nodeIds -is [hashtable])) {
        throw "node identities unavailable"
    }

    $free = $manager.node_speicherstatus()
    $grouped = @{}

    foreach ($item in $Manifest.jobs) {
        $identity = "$($item['source_repository'])|$($item['source_commit'])|$($item['source_path'])|$($item['source_sha256'])|$($item['source_language'])"
        if (-not $grouped.ContainsKey($identity)) {
            $grouped[$identity] = @()
        }
        $grouped[$identity] += $item
    }

    $jobs = @()
    $assigned = @{}

    # Parallel fetch groups
    $groups = @($grouped.Values)
    $maxWorkers = [Math]::Min(4, $groups.Count)
    $checked = @()

    if ($groups.Count -gt 0) {
        $scriptBlock = {
            param([array]$items, $token, $manager)
            try {
                $text = Fetch-Source -Item $items[0] -Token $token -Manager $manager
                return [PSCustomObject]@{ Text = $text; Error = $null }
            } catch {
                if ($_ -is [SourceExcluded]) {
                    return [PSCustomObject]@{ Text = $null; Error = $_.Reason }
                } else {
                    return [PSCustomObject]@{ Text = $null; Error = $_.Exception.Message }
                }
            }
        }

        # Simulate parallel execution (PowerShell 7 supports -Parallel in foreach -parallel)
        $checked = foreach ($group in $groups) {
            & $scriptBlock -items $group -token $Token -manager $manager
        }
    }

    $index = 0
    foreach ($group in $groups) {
        $result = $checked[$index++]
        if ($result.Error) {
            foreach ($item in $group) {
                $attemptId = [Guid]::NewGuid([Guid]::Parse("00000000-0000-0000-0000-000000000000"), "$("openclaw-actions:$($Manifest['run_id']):$($Manifest['run_attempt']):$($item['job_id'])")")
                $jobs += $item + @{
                    attempt_id = $attemptId
                    excluded_reason = $result.Error
                }
            }
            continue
        }

        $text = $result.Text
        $permitted = $manager.zielsprachen_fuer($Manifest.jobs[0].source_language, $text)
        $eligibleItems = @()

        foreach ($item in $group) {
            if ($permitted -contains $item.target_language) {
                $eligibleItems += $item
                continue
            }
            $evidence = Get-ArtifactEvidence `
                -Repository $item.source_repository `
                -Path $item.source_path `
                -CommitSha $item.source_commit `
                -ContentSha256 $item.source_sha256 `
                -Reason "source_target_ineligible"
            $db = Connect-Database
            Invoke-AssessSourceExclusion -db $db -evidence $evidence
            $attemptId = [Guid]::NewGuid([Guid]::Parse("00000000-0000-0000-0000-000000000000"), "$("openclaw-actions:$($Manifest['run_id']):$($Manifest['run_attempt']):$($item['job_id'])")")
            $jobs += $item + @{
                attempt_id = $attemptId
                excluded_reason = "source_target_ineligible"
            }
        }

        if (-not $eligibleItems) {
            continue
        }

        $choices = @("node1", "node2", "node3", "node4", "node5", "node6")
        $eligible = @()
        foreach ($n in $choices) {
            if ($available[$n] -eq $true -and $nodeIds[$n] -and $nodeIds[$n].Length -gt 0 -and $manager.node_hat_reserve($n, $nodeIds[$n], $free)) {
                $eligible += $n
            }
        }

        if (-not $eligible) {
            throw "no verified node has required storage reserve"
        }

        foreach ($item in $eligibleItems) {
            # Balance new work only. Persisted attempts retain their original node.
            $node = ($eligible | Sort-Object { $assigned[$_] ?? 0 } | Select-Object -First 1)
            $assigned[$node] = ($assigned[$node] ?? 0) + 1

            # Recheck target eligibility
            if (-not ($permitted -contains $item.target_language)) {
                throw "target not eligible for source"
            }

            $language = $item.target_language
            $attemptId = [Guid]::NewGuid([Guid]::Parse("00000000-0000-0000-0000-000000000000"), "$("openclaw-actions:$($Manifest['run_id']):$($Manifest['run_attempt']):$($item['job_id'])")")

            $job = @{
                job_id = $item.job_id
                attempt_id = $attemptId
                selected_node = $node
                selected_device_id = $nodeIds[$node]
                source = $item.source_path
                source_name = [System.IO.Path]::GetFileName($item.source_path)
                source_text = $text
                source_sha256 = $item.source_sha256
                source_language = $item.source_language
                target_language = $language
                target_description = $manager.ZIELSPRACHEN[$language].bezeichnung
                system_prompt = $manager.system_anweisung($language)
                model_settings = @{
                    models = @($manager.MODELLE)
                    attempts = 2
                    timeout_seconds = 60
                }
                markup_hint = $manager.markup_hinweis($item.source_language, $language)
            }

            # Correction for v2 nodes
            if ($node -in @("node2", "node3", "node4", "node6")) {
                $correction = Invoke-ProposeCorrection -Text $text -SourceSha256 $item.source_sha256 -SourceLanguage $item.source_language
                if ($correction) {
                    $job = $job + $correction
                }
            }

            $jobs += $job
        }
    }

    return $jobs
}
