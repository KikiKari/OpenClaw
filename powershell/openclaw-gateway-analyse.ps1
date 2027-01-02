# abstraction-provenance: {"artifact_sha256": "d452d7b4503f47b26c984b2bfee23a98a347c87003104376113eef737391b3b5", "source_sha256": "a4d351e4c3dad9a919cecf089b6b2af2edbda15d418fad836696f0ce9c8250d3", "target_language": "powershell"}
# openclaw-gateway-analyse.py — portiert nach powershell
# Quelle: python, Manager: openclaw-gateway-analyse.py
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

#powershell/7
<function=PowerShell>param(
    [string]$ReportPath = '/home/openclaw/.openclaw/workspace/OPENCLAW-GATEWAY-DIAGNOSE.md'
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -LiteralPath $ReportPath)) {
    Write-Error 'Kein regulärer Bericht'
    exit 1
}

if (Test-Path -LiteralPath $ReportPath -PathType Symlink) {
    Write-Error 'Kein regulärer Bericht'
    exit 1
}

$Text = Get-Content -LiteralPath $ReportPath -Raw -Encoding UTF8 -ErrorAction Stop
if ($Text -notmatch '^\s*##\s*(\d{2})\s') {
    Write-Error 'Bericht unvollständig oder Format unbekannt'
    exit 1
}

$Sections = $Text -split '^\s*##\s*\d{2}\s', [String]::OrdinalIgnoreCase
if ($Sections.Count -ne 43) {
    Write-Error 'Bericht unvollständig oder Format unbekannt'
    exit 1
}

Write-Output '42 Abschnitte'
Write-Output ($Text.Trim().Split([Environment]::NewLine)[-1])

foreach ($Index in 3, 42) {
    foreach ($Line in $Sections[$Index].Split([Environment]::NewLine)) {
        if ($Line -match '^(top -|%Cpu|Mem:|Swap:)' -or $Line -match 'llama-server$') {
            Write-Output ($Line.Substring(0, 170))
        }
    }
}

foreach ($Index in 17, 18, 19) {
    Write-Output ($Index, ([regex]::Matches($Sections[$Index], 'OLLAMA_KEEP_ALIVE=([0-9a-z.]+)').Count))
}

$Counts = @{}
foreach ($Line in $Sections[26].Split([Environment]::NewLine)) {
    if ($Line -notmatch '\[GIN\]' -or $Line -notmatch '"\/api\/chat"') {
        continue
    }
    $Values = $Line -split '\|'
    if ($Values.Count -ge 5) {
        $Key = $Values[3].Trim() + '|' + $Values[1].Trim() + '|' + $Values[2].Trim()
        $Counts[$Key] = ($Counts[$Key] ?? 0) + 1
    }
}
Write-Output ('Ollama /api/chat', ($Counts.Values | Measure-Object -Sum).Sum)

$Statuses = @{}
foreach ($Key in $Counts.Keys) {
    $Status = $Key.Substring(0, 2)
    $Statuses[$Status] = ($Statuses[$Status] ?? @()) + $Key.Substring(2)
}
foreach ($Status in $Statuses.Keys | Sort) {
    $Times = @{}
    foreach ($Time in $Statuses[$Status]) {
        $Times[$Time] = ($Counts[$Status + '|' + $Time] ?? 0)
    }
    Write-Output ($Status, $Times.Count, ($Times.Values | Measure-Object -Sum).Sum, $Times)
}

Write-Output ('node.invoke um 600 s', ([regex]::Matches($Sections[30], 'node\.invoke 600\d{3}ms').Count))
Write-Output ('OOM-Treffer', ([regex]::Matches($Sections[40], 'oom-kill|killed process|out of memory', 'IgnoreCase').Count))
</function></tool_call>
