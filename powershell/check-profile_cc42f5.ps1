#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "ee8f82d8b05f7e6cffde871d48da511708a2984fc4879ef040c2126e79e73dbf", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "powershell"}
# check-profile.js — portiert nach powershell
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: broad visual selectors may produce false positives.
# Use tiktok-monitor/tiktok_dispatch.py for account-scoped classification.

param(
    [Parameter(Mandatory=$true)]
    [string]$Username
)

try {
    # Start PowerShell WebView2 instance
    Add-Type -AssemblyName System.Windows.Forms
    $form = New-Object System.Windows.Forms.Form
    $form.WindowState = 'Minimized'
    $form.ShowInTaskbar = $false
    $form.Visible = $false
    
    # Create WebBrowser control
    $webBrowser = New-Object System.Windows.Forms.WebBrowser
    $webBrowser.ScriptErrorsSuppressed = $true
    $webBrowser.ScrollBarsEnabled = $false
    $form.Controls.Add($webBrowser)
    
    # Set User Agent
    $userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
    $webBrowser.Navigate("about:blank")
    
    # Wait for browser to initialize
    while ($webBrowser.ReadyState -ne "Complete") {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 100
    }
    
    # Set user agent via document property
    $webBrowser.Document.InvokeScript("eval", @("navigator.userAgent = '$userAgent';"))
    
    # Navigate to TikTok profile
    $url = "https://www.tiktok.com/@$Username"
    $webBrowser.Navigate($url)
    
    # Wait for page load with timeout
    $timeout = new-timespan -Seconds 30
    $sw = [diagnostics.stopwatch]::StartNew()
    while ($webBrowser.ReadyState -ne "Complete" -and $sw.elapsed -lt $timeout) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 100
    }
    
    Start-Sleep -Seconds 2
    
    # Try to close cookie consent banner
    $consentSelectors = @(
        "Verstanden",
        "Accept",
        "Akzeptieren",
        "Alle akzeptieren",
        "Allow all",
        "Accept all"
    )
    
    foreach ($text in $consentSelectors) {
        try {
            $elements = $webBrowser.Document.GetElementsByTagName("BUTTON")
            foreach ($element in $elements) {
                if ($element.InnerText -match $text) {
                    $element.Click()
                    Start-Sleep -Milliseconds 1000
                    break
                }
            }
        } catch {
            # Continue silently on error
        }
    }
    
    # Wait for additional loading
    Start-Sleep -Seconds 3
    
    # Get document for analysis
    $doc = $webBrowser.Document
    
    # Check 1: data-e2e="live-icon"
    $liveIcon = $null
    try {
        $elements = $doc.GetElementsByTagName("*")
        foreach ($element in $elements) {
            if ($element.GetAttribute("data-e2e") -eq "live-icon") {
                $liveIcon = $element
                break
            }
        }
    } catch {}
    
    # Check 2: LIVE Badge (exact text match)
    $liveBadgeVisible = $false
    try {
        $elements = $doc.GetElementsByTagName("*")
        foreach ($element in $elements) {
            if ($element.InnerText -match "^LIVE$") {
                $liveBadgeVisible = $true
                break
            }
        }
    } catch {}
    
    # Check 3: Red border around profile image
    $hasLiveBorder = $false
    $profileSelectors = @("avatar", "profile-avatar")
    
    foreach ($selector in $profileSelectors) {
        try {
            $images = $doc.Images
            foreach ($img in $images) {
                if ($img.GetAttribute("data-e2e") -match $selector -or $img.ParentNode.GetAttribute("data-e2e") -match $selector) {
                    # This is a simplified check since we can't easily get computed styles in PowerShell
                    # In a real implementation, you would need to use InvokeScript to get actual CSS values
                    $hasLiveBorder = $false  # Placeholder - actual implementation would be complex
                    break
                }
            }
            if ($hasLiveBorder) { break }
        } catch {}
    }
    
    # Check 4: Live link
    $hasLiveLink = $false
    try {
        $links = $doc.Links
        foreach ($link in $links) {
            if ($link.href -match "/live") {
                $hasLiveLink = $true
                break
            }
        }
    } catch {}
    
    # Check 5: Live indicator class
    $liveIndicator = $null
    try {
        $elements = $doc.GetElementsByTagName("*")
        foreach ($element in $elements) {
            $className = $element.GetAttribute("className")
            if ($className -match "live-indicator" -or $className -match "LiveBadge") {
                $liveIndicator = $element
                break
            }
        }
    } catch {}
    
    # Determine if live
    $isLive = $liveIcon -ne $null -or $liveBadgeVisible -or $hasLiveBorder -or $hasLiveLink -or $liveIndicator -ne $null
    
    # Create result object
    $result = @{
        username = $Username
        isLive = $isLive
        url = $webBrowser.Url.ToString()
        timestamp = (Get-Date).ToUniversalTime().ToString("o")
        indicators = @{
            liveIcon = $liveIcon -ne $null
            liveBadge = $liveBadgeVisible
            liveBorder = $hasLiveBorder
            liveLink = $hasLiveLink
            liveIndicator = $liveIndicator -ne $null
        }
    }
    
    # Output as JSON
    $result | ConvertTo-Json -Depth 5
    
    # Cleanup
    $form.Close()
    $form.Dispose()
    
    # Exit with appropriate code
    if ($isLive) {
        exit 0
    } else {
        exit 1
    }
} catch {
    # Cleanup on error
    if ($form) {
        $form.Close()
        $form.Dispose()
    }
    
    # Output error as JSON
    @{
        error = $true
        message = $_.Exception.Message
    } | ConvertTo-Json -Depth 3
    
    exit 1
}
