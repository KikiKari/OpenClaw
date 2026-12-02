#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "ca885fe56a28f427bfb6b1c7d05982f4bc4bdcd2649f96d20aaa1a90b41c16ee", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "powershell"}
# check-profile.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
  Checks if a TikTok user is currently live streaming.
.DESCRIPTION
  This script uses Playwright to navigate to a TikTok profile and checks for various indicators that suggest the user is live streaming.
.PARAMETER Username
  The TikTok username to check.
.EXAMPLE
  .\check-profile.ps1 johnsmith
#>

#Requires -Version 7

param(
    [Parameter(Mandatory=$true)]
    [string]$Username
)

# Install Playwright if not already installed
if (-not (Get-Module -ListAvailable -Name Playwright)) {
    Write-Host "Installing Playwright PowerShell module..." -ForegroundColor Yellow
    Install-Module -Name Playwright -Force -Scope CurrentUser
}

Import-Module Playwright

try {
    $browser = StartPlaywright -BrowserName Chromium -Headless
    $context = NewPlaywrightContext -Browser $browser -UserAgent "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36" -ViewportWidth 1920 -ViewportHeight 1080
    $page = NewPlaywrightPage -Context $context
    
    # Navigate to profile
    InvokePlaywrightPageGoto -Page $page -Url "https://www.tiktok.com/@$Username" -WaitUntil domcontentloaded -Timeout 30000 | Out-Null
    Start-Sleep -Milliseconds 2000
    
    # Close cookie banner
    $consentSelectors = @(
        'button:has-text("Verstanden")'
        '[data-e2e="cookie-banner-accept"]'
        'button:has-text("Accept")'
        'button:has-text("Akzeptieren")'
        'button:has-text("Alle akzeptieren")'
        'button:has-text("Allow all")'
        'button:has-text("Accept all")'
    )
    
    foreach ($selector in $consentSelectors) {
        try {
            $btn = GetPlaywrightElement -Page $page -Selector $selector -ErrorAction SilentlyContinue
            if ($btn) {
                InvokePlaywrightElementClick -ElementHandle $btn -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 1000
                break
            }
        } catch {
            # Ignore errors when element not found
        }
    }
    
    # Wait for full load
    Start-Sleep -Milliseconds 3000
    try {
        WaitPlaywrightPageLoadState -Page $page -State networkidle -Timeout 5000 | Out-Null
    } catch {
        # Ignore timeout errors
    }
    Start-Sleep -Milliseconds 2000
    
    # Check 1: data-e2e="live-icon"
    $liveIcon = $null
    try {
        $liveIcon = GetPlaywrightElement -Page $page -Selector '[data-e2e="live-icon"]' -ErrorAction SilentlyContinue
    } catch {
        # Element not found
    }
    
    # Check 2: LIVE Badge (exact text match)
    $liveBadgeVisible = $false
    try {
        $liveBadgeElements = GetPlaywrightElements -Page $page -Selector "text=/^LIVE$/i" -ErrorAction SilentlyContinue
        if ($liveBadgeElements.Count -gt 0) {
            $liveBadgeVisible = TestPlaywrightElementIsVisible -ElementHandle $liveBadgeElements[0] -ErrorAction SilentlyContinue
        }
    } catch {
        # Element not found or visibility check failed
    }
    
    # Check 3: Red border around profile image
    $hasLiveBorder = $false
    $profileSelectors = @(
        'img[data-e2e="avatar"]'
        'div[data-e2e="profile-avatar"] img'
        '[class*="avatar"] img'
    )
    
    foreach ($selector in $profileSelectors) {
        try {
            $profileImg = GetPlaywrightElement -Page $page -Selector $selector -ErrorAction SilentlyContinue
            if ($profileImg) {
                $styles = InvokePlaywrightElementEvaluate -ElementHandle $profileImg -Expression {
                    const computed = window.getComputedStyle(this);
                    const parent = this.parentElement;
                    const parentComputed = parent ? window.getComputedStyle(parent) : null;
                    return {
                        borderColor: computed.borderColor,
                        outlineColor: computed.outlineColor,
                        boxShadow: computed.boxShadow,
                        parentBorderColor: parentComputed ? parentComputed.borderColor : null
                    };
                }
                
                $redIndicators = @($styles.borderColor, $styles.outlineColor, $styles.parentBorderColor)
                foreach ($color in $redIndicators) {
                    if ($color -and (($color -like "*255*") -or ($color -like "*fe2c55*") -or ($color -like "*#fe2c*"))) {
                        $hasLiveBorder = $true
                        break
                    }
                }
                
                if ($styles.boxShadow -and (($styles.boxShadow -like "*255*") -or ($styles.boxShadow -like "*254*"))) {
                    $hasLiveBorder = $true
                }
                
                if ($hasLiveBorder) { break }
            }
        } catch {
            # Continue with next selector
        }
    }
    
    # Check 4: Live link
    $liveLink = $null
    try {
        $liveLink = GetPlaywrightElement -Page $page -Selector 'a[href*="/live"]' -ErrorAction SilentlyContinue
    } catch {
        # Element not found
    }
    $hasLiveLink = $null -ne $liveLink
    
    # Check 5: Live indicator class
    $liveIndicator = $null
    try {
        $liveIndicator = GetPlaywrightElement -Page $page -Selector '[class*="live-indicator"], div[class*="LiveBadge"]' -ErrorAction SilentlyContinue
    } catch {
        # Element not found
    }
    
    $isLive = $null -ne $liveIcon -or $liveBadgeVisible -or $hasLiveBorder -or $hasLiveLink -or $null -ne $liveIndicator
    
    $url = GetPlaywrightPageUrl -Page $page
    
    $result = @{
        username = $Username
        isLive = $isLive
        url = $url
        timestamp = (Get-Date).ToUniversalTime().ToString("o")
        indicators = @{
            liveIcon = $null -ne $liveIcon
            liveBadge = $liveBadgeVisible
            liveBorder = $hasLiveBorder
            liveLink = $hasLiveLink
            liveIndicator = $null -ne $liveIndicator
        }
    }
    
    $jsonResult = $result | ConvertTo-Json -Depth 5
    Write-Output $jsonResult
    
    StopPlaywright -Browser $browser
    
    if ($isLive) {
        exit 0
    } else {
        exit 1
    }
} catch {
    $errorMessage = $_.Exception.Message
    if ($_.Exception.InnerException) {
        $errorMessage += ": $($_.Exception.InnerException.Message)"
    }
    
    $errorResult = @{
        error = $true
        message = $errorMessage
    } | ConvertTo-Json -Depth 3
    
    Write-Error $errorResult
    exit 1
}
