#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "75ebad29bd90c34d9cfdd8f3da70bad05165ab50f0739563a7f90898fbc80525", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "powershell"}
# check_alive.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
check_alive.ps1 — One-shot TikTok room liveness check.

.DESCRIPTION
Part of the separate browser-free tiktok-monitor component.
Standalone tool. PowerShell port of the browser-console check_alive snippet.
Takes a numeric room_id, calls webcast/room/check_alive, prints the
result as a flat JSON object to stdout.

Self-contained: no import of tt_live.py, no shared helpers.

.PARAMETER RoomId
The numeric room ID to check.

.EXAMPLE
check_alive.ps1 123456789

.NOTES
Exit codes:
  0  room is alive
  1  room is NOT alive (offline / ended)
  2  error: usage, validation, HTTP fetch, or parse failure

Output: one JSON object with these fields:
  room_id     (string, as passed in)
  alive       (bool)
  checked_at  (UTC ISO 8601, second precision)
#>

param(
    [Parameter(Mandatory=$true)]
    [string]$RoomId
)

# ---------------------------------------------------------------------------
# Constants — match tt_live.py's values, intentionally duplicated to keep
# this tool standalone. If tt_live.py's constants change, mirror them here.
# ---------------------------------------------------------------------------

$REQUEST_TIMEOUT_SEC = 15
$TT_AID = "1988"  # TikTok webcast app id

$USER_AGENT = @(
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
) -join ""

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

function Get-NowIso {
    <#
    .SYNOPSIS
    UTC ISO 8601 with trailing Z, second precision.
    #>
    return (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
}

function Invoke-HttpGet {
    <#
    .SYNOPSIS
    GET a URL via .NET WebClient. Returns (status, body_bytes).
    Returns (0, [byte[]]) on URL/network/timeout errors.
    #>
    param(
        [string]$Url
    )

    $headers = @{
        "User-Agent" = $USER_AGENT
        "Accept" = "text/html,application/json,*/*"
        "Accept-Language" = "en-US,en;q=0.9"
        "Referer" = "https://www.tiktok.com/"
    }

    try {
        $webClient = New-Object System.Net.WebClient
        foreach ($header in $headers.GetEnumerator()) {
            $webClient.Headers[$header.Key] = $header.Value
        }
        $webClient.Timeout = $REQUEST_TIMEOUT_SEC * 1000
        $body = $webClient.DownloadData($Url)
        return @{ Status = 200; Body = $body }
    } catch [System.Net.WebException] {
        $ex = $_.Exception
        if ($null -ne $ex.Response) {
            $status = [int]$ex.Response.StatusCode
            $stream = $ex.Response.GetResponseStream()
            $reader = New-Object System.IO.StreamReader($stream)
            $content = $reader.ReadToEnd()
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($content)
            return @{ Status = $status; Body = $bytes }
        } else {
            return @{ Status = 0; Body = [byte[]]@() }
        }
    } catch {
        return @{ Status = 0; Body = [byte[]]@() }
    }
}

function Test-Alive {
    <#
    .SYNOPSIS
    Call webcast/room/check_alive for a single room_id.

    Endpoint:
      https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>

    Response shape:
      { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }

    Returns:
      True   if data[0].alive is truthy
      False  if data[0] exists and alive is falsy
      None   on any failure (non-200, JSON decode error, empty data array)
    #>
    param(
        [string]$RoomId
    )

    $url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=$TT_AID&room_ids=$RoomId"
    $response = Invoke-HttpGet -Url $url
    $status = $response.Status
    $body = $response.Body

    if ($status -ne 200 -or $body.Length -eq 0) {
        return $null
    }

    try {
        $jsonString = [System.Text.Encoding]::UTF8.GetString($body)
        $envelope = $jsonString | ConvertFrom-Json
    } catch {
        return $null
    }

    $items = $envelope.data
    if (!$items -or $items.Count -eq 0) {
        return $null
    }

    $first = $items[0]
    if (!$first) {
        return $null
    }

    return [bool]$first.alive
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

if ($args.Count -ne 1) {
    Write-Error "usage: check_alive.ps1 <room_id>"
    exit 2
}

$roomIdTrimmed = $RoomId.Trim()
if (-not $roomIdTrimmed -or $roomIdTrimmed -notmatch '^\d+$') {
    Write-Error "error: invalid room_id (must be numeric): '$RoomId'"
    exit 2
}

$alive = Test-Alive -RoomId $roomIdTrimmed
if ($null -eq $alive) {
    Write-Error "error: failed to check room_id $roomIdTrimmed (HTTP, parse, or empty response)"
    exit 2
}

$output = @{
    room_id = $roomIdTrimmed
    alive = $alive
    checked_at = Get-NowIso
}

$output | ConvertTo-Json | Write-Output
if ($alive) { exit 0 } else { exit 1 }
