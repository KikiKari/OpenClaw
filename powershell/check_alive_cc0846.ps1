#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "74e386f565b0f3cf2aa6318f00cff096f6852eeae066877ae28ac957f8d959af", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "powershell"}
# check_alive.py — portiert nach powershell
# Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
check_alive.py — One-shot TikTok room liveness check.

.DESCRIPTION
Standalone tool. Python port of the browser-console check_alive snippet.
Takes a numeric room_id, calls webcast/room/check_alive, prints the
result as a flat JSON object to stdout.

Self-contained: no import of tt_live.py, no shared helpers.

.PARAMETER RoomId
The room ID to check.

.EXAMPLE
check_alive.ps1 123456789

.EXITCODES
0  room is alive
1  room is NOT alive (offline / ended)
2  error: usage, validation, HTTP fetch, or parse failure

.OUTPUTS
One JSON object with these fields:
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
) -join ''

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
    Returns (0, '') on URL/network/timeout errors.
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
        $response = $webClient.DownloadData($Url)
        return @{ Status = 200; Body = $response }
    } catch [System.Net.WebException] {
        $ex = $_.Exception
        if ($ex.Response) {
            $stream = $ex.Response.GetResponseStream()
            $reader = New-Object System.IO.StreamReader($stream)
            $body = [System.Text.Encoding]::UTF8.GetBytes($reader.ReadToEnd())
            $statusCode = [int]$ex.Response.StatusCode
            return @{ Status = $statusCode; Body = $body }
        } else {
            return @{ Status = 0; Body = [byte[]]@() }
        }
    } catch {
        return @{ Status = 0; Body = [byte[]]@() }
    }
}

function Test-TikTokRoomAlive {
    <#
    .SYNOPSIS
    Call webcast/room/check_alive for a single room_id.

    .DESCRIPTION
    Endpoint:
      https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>

    Response shape:
      { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }

    .OUTPUTS
      True   if data[0].alive is truthy
      False  if data[0] exists and alive is falsy
      None   on any failure (non-200, JSON decode error, empty data array)
    #>
    param(
        [string]$RoomId
    )

    $url = "https://webcast.tiktok.com/webcast/room/check_alive/?aid=$TT_AID&room_ids=$RoomId"
    $result = Invoke-HttpGet -Url $url
    $status = $result.Status
    $body = $result.Body

    if ($status -ne 200 -or !$body) {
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

function Main {
    param(
        [string[]]$Args
    )

    if ($Args.Count -ne 2) {
        Write-Error "usage: check_alive.ps1 <room_id>"
        return 2
    }

    $roomIdParam = $Args[1].Trim()
    if (-not $roomIdParam -or $roomIdParam -notmatch '^\d+$') {
        Write-Error "error: invalid room_id (must be numeric): '$($Args[1])'"
        return 2
    }

    $alive = Test-TikTokRoomAlive -RoomId $roomIdParam
    if ($null -eq $alive) {
        Write-Error "error: failed to check room_id $roomIdParam (HTTP, parse, or empty response)"
        return 2
    }

    $output = @{
        room_id = $roomIdParam
        alive = $alive
        checked_at = Get-NowIso
    }

    $jsonOutput = $output | ConvertTo-Json -Depth 10
    Write-Output $jsonOutput
    if ($alive) {
        return 0
    } else {
        return 1
    }
}

# Entry point
exit (Main -Args @($MyInvocation.MyCommand.Name) + $args)
