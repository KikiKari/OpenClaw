#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "aebe93114ce35a95e963dddf85a59910d792869a83a49225086d53580043f62d", "source_sha256": "bd5e8471aaea5c0363d9dc02d463bb9457ebc4a5966d80d8e676c05884c60936", "target_language": "powershell"}
# OnboardingandProjects_canvablock.css — portiert nach powershell
# Quelle: css, Manager: OnboardingandProjects_canvablock.css
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

<#
.SYNOPSIS
    Generates the OnboardingandProjects_canvablock.css file from a structured definition.

.DESCRIPTION
    This script generates a CSS file containing color tokens, type tokens, radius tokens,
    shadow tokens, and various keyframe animations. It accepts an optional output path
    parameter and writes the generated CSS to that file.

.PARAMETER OutputPath
    The path where the CSS file will be written. Defaults to 'OnboardingandProjects_canvablock.css'.

.EXAMPLE
    .\Generate-CanvablockCss.ps1 -OutputPath "./output/OnboardingandProjects_canvablock.css"
#>

param(
    [string]$OutputPath = "OnboardingandProjects_canvablock.css"
)

# Helper function to generate CSS rules
function Get-CssBlock {
    param(
        [string]$Selector,
        [hashtable]$Properties
    )
    $rules = $Properties | ForEach-Object { "$($_.Key): $($_.Value);" }
    return "$Selector {`n  $(($rules -join "`n  "))`n}"
}

# Define CSS variables
$cssContent = @()

# Header comments
$cssContent += "/* abstraction-provenance: {`"artifact_sha256`": `"780f336dc86e57cf6c7529620a3f20415b0a1eafe37069e744934473451ad32d`", `"source_sha256`": `"96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836`", `"target_language`": `"css`"} */"
$cssContent += "/* OnboardingandProjects_canvablock.html — portiert nach css */"
$cssContent += "/* Quelle: html, Onboarding@main:docs/appendix/claude-cowork/OnboardingandProjects_canvablock.html */"
$cssContent += "/* Erzeugt: 2026-12-23 durch ABSTRACTIONS_MANAGER.py */"

# :root block
$rootProperties = @{
    # Color tokens
    "--bg" = "#FAF8F4"
    "--surface" = "#FFFFFF"
    "--surface-2" = "#F1EEE7"
    "--ink" = "#1B1A17"
    "--ink-2" = "#3C3A34"
    "--muted" = "#6E6A61"
    "--line" = "#E5E1D8"
    "--line-strong" = "#D4CFC3"
    "--accent" = "#A8542F"
    "--accent-press" = "#8E4526"
    "--accent-tint" = "#F1E5DD"
    "--on-accent" = "#FFFFFF"
    "--accent-2" = "#2E7D7B"
    "--accent-2-press" = "#225E5B"
    "--accent-3" = "#C77D2E"
    "--footer-bg" = "#191815"
    "--footer-fg" = "#EFEAE0"
    "--footer-muted" = "#9A958A"
    # Type tokens
    "--font-display" = "'Newsreader', Georgia, 'Times New Roman', serif"
    "--font-sans" = "'Hanken Grotesk', system-ui, -apple-system, sans-serif"
    "--font-mono" = "'JetBrains Mono', ui-monospace, 'SFMono-Regular', monospace"
    # Radius tokens
    "--radius-sm" = "6px"
    "--radius-md" = "10px"
    "--radius-lg" = "18px"
    "--radius-pill" = "999px"
    # Shadow tokens
    "--shadow-sm" = "0 1px 2px rgba(27, 26, 23, .06)"
    "--shadow-md" = "0 10px 30px -16px rgba(27, 26, 23, .22)"
    "--shadow-lg" = "0 34px 70px -34px rgba(27, 26, 23, .32)"
}
$cssContent += Get-CssBlock -Selector ":root" -Properties $rootProperties

# Global styles
$cssContent += "* {"
$cssContent += "  box-sizing: border-box;"
$cssContent += "}"

$cssContent += "html,"
$cssContent += "body {"
$cssContent += "  margin: 0;"
$cssContent += "  padding: 0;"
$cssContent += "}"

$cssContent += "body {"
$cssContent += "  background: var(--bg);"
$cssContent += "}"

$cssContent += "a {"
$cssContent += "  color: inherit;"
$cssContent += "}"

# Keyframe animations
$animations = @(
    @{
        Name = "verbIn"
        Rules = @(
            "from {",
            "    opacity: 0;",
            "    transform: translateY(.55em);",
            "}",
            "to {",
            "    opacity: 1;",
            "    transform: none;",
            "}"
        )
    },
    @{
        Name = "orbFloat"
        Rules = @(
            "0%,",
            "100% {",
            "    transform: translateY(0);",
            "}",
            "50% {",
            "    transform: translateY(-9px);",
            "}"
        )
    },
    @{
        Name = "orbShimmer"
        Rules = @(
            "from {",
            "    transform: rotate(0deg);",
            "}",
            "to {",
            "    transform: rotate(360deg);",
            "}"
        )
    },
    @{
        Name = "stripeMove"
        Rules = @(
            "from {",
            "    background-position: 0 0;",
            "}",
            "to {",
            "    background-position: 12px 0;",
            "}"
        )
    },
    @{
        Name = "softGlow"
        Rules = @(
            "0%,",
            "100% {",
            "    opacity: .55;",
            "}",
            "50% {",
            "    opacity: .9;",
            "}"
        )
    },
    @{
        Name = "auroraFlicker"
        Rules = @(
            "0% {",
            "    opacity: .32;",
            "}",
            "12% {",
            "    opacity: .72;",
            "}",
            "24% {",
            "    opacity: .4;",
            "}",
            "38% {",
            "    opacity: .85;",
            "}",
            "52% {",
            "    opacity: .46;",
            "}",
            "66% {",
            "    opacity: .78;",
            "}",
            "80% {",
            "    opacity: .5;",
            "}",
            "100% {",
            "    opacity: .34;",
            "}"
        )
    },
    @{
        Name = "auroraDrift"
        Rules = @(
            "0%,",
            "100% {",
            "    transform: translateY(0) rotate(0deg) scale(1);",
            "}",
            "50% {",
            "    transform: translateY(-6%) rotate(9deg) scale(1.09);",
            "}"
        )
    },
    @{
        Name = "auroraHue"
        Rules = @(
            "from {",
            "    filter: blur(7px) hue-rotate(-22deg);",
            "}",
            "to {",
            "    filter: blur(10px) hue-rotate(46deg);",
            "}"
        )
    },
    @{
        Name = "heroKenburns"
        Rules = @(
            "0% {",
            "    transform: scale(1.06) translate(0, 0);",
            "}",
            "50% {",
            "    transform: scale(1.14) translate(-2.5%, -2%);",
            "}",
            "100% {",
            "    transform: scale(1.06) translate(0, 0);",
            "}"
        )
    },
    @{
        Name = "cloudDrift1"
        Rules = @(
            "0%,",
            "100% {",
            "    transform: translate(0, 0);",
            "}",
            "50% {",
            "    transform: translate(10%, -6%);",
            "}"
        )
    },
    @{
        Name = "cloudDrift2"
        Rules = @(
            "0%,",
            "100% {",
            "    transform: translate(0, 0);",
            "}",
            "50% {",
            "    transform: translate(-9%, 5%);",
            "}"
        )
    },
    @{
        Name = "cloudDrift3"
        Rules = @(
            "0%,",
            "100% {",
            "    transform: translate(0, 0);",
            "}",
            "50% {",
            "    transform: translate(6%, 8%);",
            "}"
        )
    },
    @{
        Name = "auroraSpin"
        Rules = @(
            "from {",
            "    transform: rotate(0deg);",
            "}",
            "to {",
            "    transform: rotate(360deg);",
            "}"
        )
    },
    @{
        Name = "cloudOrbit"
        Rules = @(
            "from {",
            "    transform: rotate(0deg);",
            "}",
            "to {",
            "    transform: rotate(360deg);",
            "}"
        )
    }
)

foreach ($anim in $animations) {
    $cssContent += "@keyframes $($anim.Name) {"
    $cssContent += $anim.Rules
    $cssContent += "}"
}

# ::selection block
$cssContent += "::selection {"
$cssContent += "  background: var(--accent-tint);"
$cssContent += "  color: var(--ink);"
$cssContent += "}"

# Write to file
$cssContent -join "`n" | Set-Content -Path $OutputPath -Encoding UTF8
