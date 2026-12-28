#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "4e6f1e118577fd68ba573407cc0c77049fee1ed06aaa4c70353000d128715fcb", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "powershell"}
# tiktok-get-stream.js — portiert nach powershell
# Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

# TikTok Stream URL Extractor
# Führt zuerst den profilgebundenen Status-Checker aus.
# Nur bei bestätigtem Live-Status werden FLV-Netzwerk-URLs erfasst.
# Offline wird keine Stream-URL ausgegeben.

param(
    [Parameter(Mandatory = $true)]
    [string]$Username
)

# Remove leading @ symbols
$Username = $Username -replace '^@+',''
if ([string]::IsNullOrWhiteSpace($Username)) {
    Write-Error "Username must not be empty"
    exit 1
}

function Reject-BusyNode {
    $limit = $env:TIKTOK_MAX_LOAD_PER_CPU
    if (-not [double]::TryParse($limit, [ref]$null) -or [double]$limit -le 0) {
        return
    }

    $cpuCount = [Math]::Max(1, (Get-CimInstance -ClassName Win32_ComputerSystem).NumberOfLogicalProcessors)
    $loadAvg = (Get-CimInstance -ClassName Win32_PerfRawData_PerfOS_System | Select-Object -ExpandProperty LoadAverage).Split(' ')[0]
    $normalizedLoad = [double]$loadAvg / $cpuCount
    if ($normalizedLoad -gt [double]$limit) {
        Write-Error "NODE_BUSY normalizedLoad=$($normalizedLoad.ToString('F2')) limit=$limit"
        exit 75
    }
}

Reject-BusyNode

function Verify-LiveStatus {
    param(
        [string]$Username
    )

    $checkerPath = Join-Path $PSScriptRoot 'tiktok-check-profile.ps1'
    if (-not (Test-Path $checkerPath)) {
        Write-Error "Checker script not found: $checkerPath"
        return $false
    }

    try {
        $output = & $checkerPath $Username 2>&1
        if ($LASTEXITCODE -ne 0) {
            return $false
        }
        $result = $output | ConvertFrom-Json
        return $result.isLive -eq $true
    } catch {
        # Try to parse output as JSON even if error occurred
        try {
            $result = $_.Exception.Message | ConvertFrom-Json
            return $result.isLive -eq $true
        } catch {
            return $false
        }
    }
}

function Get-StreamUrl {
    param(
        [string]$Username
    )

    if (-not (Verify-LiveStatus -Username $Username)) {
        Write-Error (ConvertTo-Json @{
            username = $Username
            isLive = $false
            error = 'User is not currently live.'
            timestamp = (Get-Date).ToUniversalTime().ToString('o')
        } -Depth 10)
        return $false
    }

    # Use Playwright via PowerShell wrapper
    # Note: Playwright for PowerShell requires the module to be installed
    # Install-Module Microsoft.Playwright -Scope CurrentUser
    # Then run: Install-Playwright
    try {
        Import-Module Microsoft.Playwright -ErrorAction Stop
    } catch {
        Write-Error "Playwright module not found. Install with: Install-Module Microsoft.Playwright -Scope CurrentUser"
        exit 1
    }

    # Launch browser
    $browser = Start-Playwright -BrowserType chromium -Headless -ExecutablePath (if (Test-Path '/snap/bin/chromium') { '/snap/bin/chromium' } else { $null })
    $context = $browser.NewContext()
    $page = $context.NewPage()

    $flvUrls = @()

    # Monitor network traffic for FLV streams
    $page.On('Request', {
        param($request)
        $url = $request.Url
        if ($url -like '*.flv' -or $url -like '*pull-flv*') {
            $flvUrls += @{
                url = $url
                type = $request.ResourceType
                timestamp = (Get-Date).ToUniversalTime().ToString('o')
            }
        }
    })

    try {
        # Navigate to live page
        $page.Goto("https://www.tiktok.com/@$($Username)/live", @{
            WaitUntil = 'load'
            Timeout = 60000
        }) | Out-Null

        # Wait for potential DSGVO/consent dialogs
        Start-Sleep -Milliseconds 3000

        # Accept cookies if present
        $acceptButton = $page.QuerySelector('button[data-e2e="cookie-banner-accept"]')
        if ($acceptButton) {
            $acceptButton.ClickAsync() | Out-Null
            Start-Sleep -Milliseconds 1000
        }

        # Wait for stream to load (5-10 seconds typically)
        Start-Sleep -Milliseconds 8000
        # Additional wait to allow network requests for FLV URLs to be captured
        Start-Sleep -Milliseconds 10000

        # Try to trigger video play if needed
        $video = $page.QuerySelector('video')
        if ($video) {
            try {
                $video.EvaluateAsync('v => v.play()') | Out-Null
                Start-Sleep -Milliseconds 3000
            } catch {}
        }

        # Supplement requests with the matching LIVE room's advertised media variants.
        $advertised = $page.EvaluateAsync({
            param($expected)
            $node = $document.querySelector('#SIGI_STATE')
            $info = $null
            if ($node) {
                try {
                    $parsed = $node.textContent | ConvertFrom-Json
                    $info = $parsed.LiveRoom.liveRoomUserInfo
                } catch {}
            }
            if ($null -eq $info -or $info.user.uniqueId.ToLower() -ne $expected.ToLower() -or $info.liveRoom.status -ne 2) {
                return @()
            }
            $urls = New-Object System.Collections.Generic.HashSet[string]
            $visited = 0
            $domains = @('tiktokcdn.com', 'tiktokcdn-eu.com', 'tiktokcdn-us.com', 'tiktokcdn-in.com', 'ttlivecdn.com')
            function Visit($value, $depth) {
                if ($depth -gt 20 -or ++$visited -gt 50000 -or $urls.Count -ge 100) { return }
                if ($value -is [string]) {
                    if ($value.Length -lt 524288 -and $value -match '^[{[]') {
                        try { Visit ($value | ConvertFrom-Json) ($depth + 1) } catch {}
                    }
                    try {
                        $u = New-Object System.Uri($value)
                        $hostName = $u.Host.ToLower()
                        $expire = $u.Query | Select-String -Pattern 'expire=([^&]+)' -AllMatches | ForEach-Object { $_.Matches[0].Groups[1].Value } | Select-Object -First 1
                        if ($u.Scheme -eq 'https' -and [string]::IsNullOrEmpty($u.UserInfo) -and $domains -contains $hostName -or $hostName -like "*.$hostName" -and ($u.LocalPath + $u.Query) -match '\.(flv|m3u8)(?:$|\?)' -and (!$expire -or [int64]$expire * 1000 -gt [DateTime]::UtcNow.Ticks)) {
                            $urls.Add($u.AbsoluteUri) | Out-Null
                        }
                    } catch {}
                } elseif ($value -and $value -is [psobject]) {
                    foreach ($item in $value.PSObject.Properties.Value) {
                        Visit $item ($depth + 1)
                    }
                }
            }
            Visit $info.liveRoom 0
            return ,$urls.ToArray()
        }, $Username) | Out-Null

        foreach ($url in $advertised) {
            $flvUrls += @{
                url = $url
                type = 'metadata'
                timestamp = (Get-Date).ToUniversalTime().ToString('o')
            }
        }

        $browser.CloseAsync() | Out-Null

        if ($flvUrls.Count -gt 0) {
            # Deduplicate URLs
            $uniqueUrls = $flvUrls | Sort-Object -Property url -Unique

            # Sort by quality indicator (if present in URL)
            $suffixRanks = @(
                @{ suffix = '_origin.'; rank = 600 },
                @{ suffix = '_uhd_60.'; rank = 550 },
                @{ suffix = '_uhd.'; rank = 540 },
                @{ suffix = '_hd_60.'; rank = 500 },
                @{ suffix = '_hd.'; rank = 450 },
                @{ suffix = '_sd.'; rank = 350 },
                @{ suffix = '_ld.'; rank = 250 }
            )

            $uniqueUrls = $uniqueUrls | Sort-Object -Property url -Descending | ForEach-Object {
                $url = $_.url
                $quality = 0
                foreach ($rank in $suffixRanks) {
                    if ($url -like "*$($rank.suffix)*") {
                        $quality = $rank.rank
                        break
                    }
                }
                if ($quality -eq 0 -and $url -match '(\d+)p') {
                    $quality = [int]$matches[1]
                }
                $_ | Add-Member -NotePropertyName Quality -NotePropertyValue $quality -Force
                $_
            } | Sort-Object -Property Quality -Descending

            $output = @{
                username = $Username
                isLive = $true
                streamCount = $uniqueUrls.Count
                streams = $uniqueUrls | ForEach-Object { $_.url }
                vlcCommand = "vlc `"$($uniqueUrls[0].url)`""
                timestamp = (Get-Date).ToUniversalTime().ToString('o')
            }

            Write-Output (ConvertTo-Json $output -Depth 10)
            return $true
        } else {
            Write-Error (ConvertTo-Json @{
                username = $Username
                isLive = $false
                error = 'No stream URLs found - user may not be live'
                timestamp = (Get-Date).ToUniversalTime().ToString('o')
            } -Depth 10)
            return $false
        }
    } catch {
        $browser.CloseAsync() | Out-Null
        Write-Error (ConvertTo-Json @{
            error = $true
            message = $_.Exception.Message
            timestamp = (Get-Date).ToUniversalTime().ToString('o')
        } -Depth 10)
        return $false
    }
}

# Main execution
$success = Get-StreamUrl -Username $Username
exit $(if ($success) { 0 } else { 1 })
