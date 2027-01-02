#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "53be33ca0f8782c207ba51096dd9a6c0af7981222af10dfd7c599d1783b99eb3", "source_sha256": "63c67fe67e3a8a388e8b1605188c46f1f4fb3e8a1bde117bf6482c31e7ab2200", "target_language": "powershell"}
# plugin-clawhub-publish.sh — portiert nach powershell
# Quelle: shell, Manager: plugin-clawhub-publish.sh
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#Requires -Version 7.0

param(
    [Parameter(Mandatory = $false)]
    [ValidateSet("--dry-run", "--publish")]
    [string]$Mode = "",

    [Parameter(Mandatory = $false)]
    [string]$PackageDir = ""
)

# Validate mode
if ($Mode -ne "--dry-run" -and $Mode -ne "--publish") {
    Write-Error "usage: pwsh scripts/plugin-clawhub-publish.ps1 [--dry-run|--publish] <package-dir>" -ErrorAction Stop
}

# Validate package dir
if ([string]::IsNullOrWhiteSpace($PackageDir)) {
    Write-Error "missing package dir" -ErrorAction Stop
}

# Validate package dir format
if ($PackageDir -notmatch '^extensions/[a-z0-9][a-z0-9._-]*$') {
    Write-Error "invalid package dir: ${PackageDir}" -ErrorAction Stop
}

# Check package.json exists
$PackageJsonPath = Join-Path -Path $PackageDir -ChildPath "package.json"
if (-not (Test-Path $PackageJsonPath)) {
    Write-Error "package.json not found under ${PackageDir}" -ErrorAction Stop
}

# Check clawhub CLI is available
if (-not (Get-Command clawhub -ErrorAction SilentlyContinue)) {
    Write-Error "clawhub CLI is required on PATH" -ErrorAction Stop
}

# Resolve package metadata using Node.js
try {
    $packageJsonContent = Get-Content -Raw -Path $PackageJsonPath | ConvertFrom-Json
    $PackageName = $packageJsonContent.name
    $PackageVersion = $packageJsonContent.version
} catch {
    Write-Error "Failed to parse package.json: $_" -ErrorAction Stop
}

# Resolve environment variables with defaults
$PublishTag = if ($env:PACKAGE_TAG) { $env:PACKAGE_TAG } else { "latest" }
$SourceRepo = if ($env:SOURCE_REPO) { $env:SOURCE_REPO } else { if ($env:GITHUB_REPOSITORY) { $env:GITHUB_REPOSITORY } else { "openclaw/openclaw" } }
$SourceCommit = if ($env:SOURCE_COMMIT) { $env:SOURCE_COMMIT } else { (git rev-parse HEAD) }
$SourceRef = if ($env:SOURCE_REF) { $env:SOURCE_REF } else { (git symbolic-ref -q HEAD 2>$null) }
$ClawhubWorkdir = if ($env:CLAWDHUB_WORKDIR) { $env:CLAWDHUB_WORKDIR } else { if ($env:CLAWHUB_WORKDIR) { $env:CLAWHUB_WORKDIR } else { (Get-Location).Path } }

# Ensure publish_source is absolute or relative to current dir
$PublishSource = if ($PackageDir -match '^[./]') { $PackageDir } else { "./${PackageDir}" }

# Build publish command
$PublishCmd = @(
    "clawhub",
    "package",
    "publish",
    $PublishSource,
    "--tags",
    $PublishTag,
    "--source-repo",
    $SourceRepo,
    "--source-commit",
    $SourceCommit,
    "--source-path",
    $PackageDir
)

if ($SourceRef) {
    $PublishCmd += @("--source-ref", $SourceRef)
}

# Output resolved values
Write-Host "Resolved package dir: ${PackageDir}"
Write-Host "Resolved publish source: ${PublishSource}"
Write-Host "Resolved package name: ${PackageName}"
Write-Host "Resolved package version: ${PackageVersion}"
Write-Host "Resolved publish tag: ${PublishTag}"
Write-Host "Resolved source repo: ${SourceRepo}"
Write-Host "Resolved source commit: ${SourceCommit}"
Write-Host "Resolved source ref: $((if ($SourceRef) { $SourceRef } else { '<missing>' }))"
Write-Host "Resolved ClawHub workdir: ${ClawhubWorkdir}"
Write-Host "Publish auth: GitHub Actions OIDC via ClawHub short-lived token"

# Format command for display (similar to printf '%q')
$cmdStr = $PublishCmd -join ' '
Write-Host "Publish command: ${cmdStr}"

# Execute command
if ($Mode -eq "--dry-run") {
    $env:CLAWHUB_WORKDIR = $ClawhubWorkdir
    & clawhub package publish $PublishSource --tags $PublishTag --source-repo $SourceRepo --source-commit $SourceCommit --source-path $PackageDir --source-ref $SourceRef --dry-run
    exit 0
} else {
    $env:CLAWHUB_WORKDIR = $ClawhubWorkdir
    & clawhub package publish $PublishSource --tags $PublishTag --source-repo $SourceRepo --source-commit $SourceCommit --source-path $PackageDir --source-ref $SourceRef
}
