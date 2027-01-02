# abstraction-provenance: {"artifact_sha256": "445107cf495fc319a50f3a5db2a01df276309e35efe78e7001551fff008b2ddb", "source_sha256": "771d81481c6b305e1f29455d0048f3f9344be1c146587aa657b608ae160a0beb", "target_language": "powershell"}
# restore-missing-three-secrets.py — portiert nach powershell
# Quelle: python, Manager: restore-missing-three-secrets.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#<parameter=language>PowerShell</parameter><parameter=option>file</parameter><parameter=path>/home/user/restore-missing-three-secrets.ps1</parameter><parameter=content>#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Imports three previously omitted credentials without displaying values.
.DESCRIPTION
    Reads NOTION_PAT, DOCKER_PAT and PASSPHRASE from ~/.openclaw/.env,
    validates that all three are present and non-empty, and passes them
    to the openclaw CLI for import.
    Values are never printed.
.NOTES
    Exit codes:
        0  Import succeeded.
        1  Missing or empty source credential; nothing imported.
        2  Import failed; values withheld.
#>
$ErrorActionPreference = 'Stop'

$script:expected = @('NOTION_PAT', 'DOCKER_PAT', 'PASSPHRASE')
$script:entries = @{}

$sourcePath = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) -Replace '\.ps1$'
if (-not (Test-Path $sourcePath)) {
    $sourcePath = Join-Path $Home '.openclaw\.env'
}
if (-not (Test-Path $sourcePath)) {
    $sourcePath = Join-Path $Home '.openclaw\.env'
}

$payload = @()
foreach ($name in $script:expected) {
    $line = Get-Content -Path $sourcePath -Raw -ErrorAction Stop
    $match = [regex]::Match($line, '^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$')
    if ($match) {
        $value = $match.Groups[2].Value.Trim()
        if ([string]::IsNullOrEmpty($value)) {
            continue
        }
        $script:entries[$name] = $value
    }
}

if ($script:entries.Count -ne $script:expected.Count) {
    Write-Error 'Missing or empty source credential; nothing imported.'
    exit 1
}

$payload = $script:entries.Keys | Sort-Object | ForEach-Object { "$_=$($script:entries[$_])" } | Out-String -Width 0
$payload += "`n"

$arguments = @('secrets', 'store', 'import', '--from', '-', '--kind', 'secret', '--yes')
$process = Invoke-ProcessRun -Arguments $arguments -InputData $payload -Encoding UTF8

if ($process.ExitCode) {
    Write-Error 'Import failed; values withheld.'
    exit 2
}

Write-Output 'Three omitted credentials imported.'
</parameter></function></tool_call>
