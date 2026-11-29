#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "fcb50d2fb6d085e02739e6280d70eca7261e1b158539bc201a72eccb67ad23d6", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "powershell"}
# translation_worker.py — portiert nach powershell
# Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
Experimental JSON/stdin translation worker; not the historical runner.

The launcher must execute this process on the authorized node. --node is an
operator configuration check, not cryptographic proof of execution location.
#>

$API_URL = "https://openrouter.ai/api/v1/chat/completions"
$MODELS = @(
    "qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
    "mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct"
)
$ATTEMPTS = 3
$MODEL_TIMEOUT = 240
$MAX_REQUEST_BYTES = 1048576
$MAX_RESPONSE_BYTES = 1048576

function Test-ValidJob {
    param($job)

    if ($null -eq $job -or $job.GetType().Name -ne 'Hashtable') {
        return $false
    }

    $requiredKeys = @('source_name', 'source_language', 'target_description', 'source_text', 'system_prompt', 'selected_node')
    foreach ($key in $requiredKeys) {
        if (-not $job.ContainsKey($key) -or [string]::IsNullOrWhiteSpace($job[$key])) {
            return $false
        }
    }
    return $true
}

function ConvertFrom-JsonLimited {
    param(
        [Parameter(Mandatory=$true)]
        [byte[]]$Bytes,
        [int]$MaxSize
    )

    if ($Bytes.Length -gt $MaxSize) {
        throw "JSON exceeds size limit"
    }
    $jsonString = [System.Text.Encoding]::UTF8.GetString($Bytes)
    return $jsonString | ConvertFrom-Json -AsHashtable
}

function ConvertTo-JsonLimited {
    param(
        [Parameter(Mandatory=$true)]
        $InputObject,
        [int]$MaxSize
    )

    $jsonString = $InputObject | ConvertTo-Json -Depth 10 -Compress
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($jsonString)
    if ($bytes.Length -gt $MaxSize) {
        throw "Response exceeds size limit"
    }
    return $bytes
}

function Invoke-Translation {
    param(
        [hashtable]$Job,
        [string]$Node,
        [string]$ApiKey
    )

    if (-not (Test-ValidJob -job $Job)) {
        throw "Invalid job"
    }

    if ($Job.selected_node -ne $Node) {
        throw "Job does not match configured node"
    }

    if ([string]::IsNullOrWhiteSpace($ApiKey)) {
        throw "OPENROUTER_API_KEY is missing"
    }

    $hint = ""
    if ($Job.ContainsKey('markup_hint') -and $null -ne $Job.markup_hint) {
        $hint = $Job.markup_hint
    }

    if ($hint.GetType().Name -ne 'string') {
        throw "Invalid markup hint"
    }

    $prompt = "Portiere die folgende Datei $($Job.source_name) von $($Job.source_language) nach $($Job.target_description).`n"
    if (-not [string]::IsNullOrWhiteSpace($hint)) {
        $prompt += "$hint`n"
    }
    $prompt += "`n----- Beginn $($Job.source_name) -----`n$($Job.source_text)`n----- Ende $($Job.source_name) -----"

    $settings = $null
    if ($Job.ContainsKey('model_settings')) {
        $settings = $Job.model_settings
    }

    $models = $MODELS
    $attempts = $ATTEMPTS
    $modelTimeout = $MODEL_TIMEOUT

    if ($null -ne $settings) {
        if ($settings.GetType().Name -ne 'Hashtable') {
            throw "Invalid model settings"
        }

        if (-not $settings.ContainsKey('models') -or $null -eq $settings.models) {
            throw "Invalid model settings: missing models"
        }

        $models = @($settings.models)
        if ($models.Count -eq 0 -or $models.Count -gt 10) {
            throw "Invalid model settings: invalid models count"
        }

        foreach ($model in $models) {
            if ($model.GetType().Name -ne 'string' -or [string]::IsNullOrWhiteSpace($model)) {
                throw "Invalid model settings: invalid model name"
            }
        }

        if (-not $settings.ContainsKey('attempts') -or $settings.attempts -lt 1 -or $settings.attempts -gt 3) {
            throw "Invalid model settings: invalid attempts"
        }
        $attempts = [int]$settings.attempts

        if (-not $settings.ContainsKey('timeout_seconds') -or $settings.'timeout_seconds' -lt 1 -or $settings.'timeout_seconds' -gt $MODEL_TIMEOUT) {
            throw "Invalid model settings: invalid timeout"
        }
        $modelTimeout = [int]$settings.timeout_seconds
    }

    foreach ($model in $models) {
        for ($attempt = 1; $attempt -le $attempts; $attempt++) {
            $payload = @{
                model = $model
                messages = @(
                    @{ role = "system"; content = $Job.system_prompt }
                    @{ role = "user"; content = $prompt }
                )
                temperature = 0.1
                max_tokens = 8000
            }

            $jsonPayload = $payload | ConvertTo-Json -Depth 10 -Compress
            $payloadBytes = [System.Text.Encoding]::UTF8.GetBytes($jsonPayload)

            $headers = @{
                'Authorization' = "Bearer $ApiKey"
                'Content-Type' = 'application/json'
                'HTTP-Referer' = 'https://github.com/KikiKari/Projects'
                'X-Title' = 'Abstractions Manager'
            }

            try {
                $response = Invoke-WebRequest -Uri $API_URL -Method Post -Body $payloadBytes -Headers $headers -TimeoutSec $modelTimeout
                $raw = $response.Content
                
                if ($raw.Length -gt $MAX_RESPONSE_BYTES) {
                    throw "Model response exceeds limit"
                }

                $result = $raw | ConvertFrom-Json
                $choice = $result.choices[0]
                $code = $choice.message.content

                if ($choice.finish_reason -ne "stop" -or [string]::IsNullOrWhiteSpace($code)) {
                    throw "Model response incomplete"
                }

                $identityFields = @{}
                foreach ($key in @('source_name', 'source_language', 'target_description', 'system_prompt', 'selected_node')) {
                    $identityFields[$key] = $Job[$key]
                }

                return @{
                    source_name = $Job.source_name
                    source_language = $Job.source_language
                    target_description = $Job.target_description
                    system_prompt = $Job.system_prompt
                    selected_node = $Job.selected_node
                    status = "ok"
                    code = $code
                }
            }
            catch {
                $webException = $_.Exception
                if ($webException.GetType().Name -eq 'HttpResponseException') {
                    $statusCode = $webException.Response.StatusCode.value__
                    if ($statusCode -in @(400, 401, 402, 404)) {
                        break
                    }
                }
                elseif ($_.Exception.InnerException -and $_.Exception.InnerException.GetType().Name -eq 'WebException') {
                    $webResp = $_.Exception.InnerException.Response
                    if ($webResp -and $webResp.StatusCode.value__ -in @(400, 401, 402, 404)) {
                        break
                    }
                }
                
                if ($attempt -lt $attempts) {
                    $sleepTime = [Math]::Min([Math]::Pow(2, $attempt), 20)
                    Start-Sleep -Seconds $sleepTime
                }
            }
        }
    }
    
    throw "No model returned a complete response"
}

function Main {
    param(
        [string]$Node
    )

    if ([string]::IsNullOrWhiteSpace($Node)) {
        Write-Error "Node parameter is required"
        return 1
    }

    try {
        # Read from stdin
        $inputStream = [Console]::OpenStandardInput()
        $buffer = New-Object byte[] ($MAX_REQUEST_BYTES + 1)
        $totalBytes = 0
        $bytesRead = 0
        
        do {
            $bytesRead = $inputStream.Read($buffer, $totalBytes, $buffer.Length - $totalBytes)
            $totalBytes += $bytesRead
        } while ($bytesRead -gt 0 -and $totalBytes -lt $buffer.Length)
        
        if ($totalBytes -gt $MAX_REQUEST_BYTES) {
            throw "Request exceeds limit"
        }
        
        $rawBytes = $buffer[0..($totalBytes-1)]
        
        $job = ConvertFrom-JsonLimited -Bytes $rawBytes -MaxSize $MAX_REQUEST_BYTES
        $apiKey = $env:OPENROUTER_API_KEY
        if ([string]::IsNullOrWhiteSpace($apiKey)) {
            $apiKey = ""
        }
        
        $response = Invoke-Translation -Job $job -Node $Node -ApiKey $apiKey
        
        $encoded = ConvertTo-JsonLimited -InputObject $response -MaxSize $MAX_RESPONSE_BYTES
        $encoded += [System.Text.Encoding]::UTF8.GetBytes("`n")
        
        [Console]::OpenStandardOutput().Write($encoded, 0, $encoded.Length)
        return 0
    }
    catch {
        Write-Error "translation worker failed"
        return 1
    }
}

# Entry point
param(
    [Parameter(Mandatory=$false)]
    [string]$Node
)

if ($MyInvocation.InvocationName -ne '.') {
    $exitCode = Main -Node $Node
    exit $exitCode
}
