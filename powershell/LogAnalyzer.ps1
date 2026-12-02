#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "aa7ec091c3b3462942b7e88ecb09ca4a4a912af84656e7575a207e5e4cf7318a", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "powershell"}
# LogAnalyzer.fs — portiert nach powershell
# Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

using namespace System.Collections.Generic
using namespace System.Text.RegularExpressions

# OpenClaw log analyzer (PowerShell) — parses gateway access logs from stdin

$pattern = [Regex]::new('^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$')

$counts = [Dictionary[string, int]]::new()
foreach ($level in @("INFO", "WARN", "ERROR")) {
    $counts[$level] = 0
}

function Process-Input {
    while ($true) {
        $line = [Console]::ReadLine()
        if ($null -eq $line) { break }

        $m = $pattern.Match($line)
        if ($m.Success) {
            $level = $m.Groups[2].Value
            $counts[$level] = $counts[$level] + 1
            if ($level -eq "ERROR") {
                Write-Host "⚠ $($m.Groups[1].Value) [$($m.Groups[3].Value)] $($m.Groups[4].Value)"
            }
        }
    }
}

Process-Input

Write-Host "`n--- Summary ---"
foreach ($level in @("ERROR", "INFO", "WARN")) {
    Write-Host "$level`: $($counts[$level])"
}
