#!/usr/bin/env pwsh
# abstraction-provenance: {"artifact_sha256": "58d4dae6d82e1ce8ab4e2400789505e0bb45bc04feb375ca8a0f0bf52a5adb66", "source_sha256": "d5eb18db536b690023fd61c3dfa4d99f899ec602247f48fb044c53baebb78556", "target_language": "powershell"}
# serve_compare_transfer.sh — portiert nach powershell
# Quelle: shell, OpenClaw@gateway1:scripts/serve_compare_transfer.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

$COMPARE_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare"
$TRANSFER_DIR = "/home/openclaw/.openclaw/workspace/vscode/compare/transfer"
$HOST_IP = "152.53.145.65"
$PORT = "80"
$SELF_PATH = $MyInvocation.MyCommand.Source

$files = Get-ChildItem -Path $COMPARE_DIR -File | Where-Object { $_.FullName -ne $SELF_PATH } | Sort-Object Name

if ($files.Count -eq 0) {
    Write-Host "Keine Dateien in ${COMPARE_DIR} gefunden."
    exit 1
}

Write-Host ""
Write-Host "Bereitgestellte Dateien aus ${COMPARE_DIR}:"
foreach ($src in $files) {
    Write-Host "- $($src.Name)"
}

Write-Host ""
Write-Host "Copy/Paste auf anderem Gateway (Download nach ${TRANSFER_DIR}):"
foreach ($src in $files) {
    $file = $src.Name
    Write-Host "curl -fL --retry 3 --connect-timeout 10 -o ${TRANSFER_DIR}/${file} http://${HOST_IP}:${PORT}/${file}"
}

Write-Host ""
Write-Host "Server auf Port ${PORT} aktiv. Beenden mit STRG+C."
Write-Host ""

Set-Location $COMPARE_DIR
python3 -m http.server $PORT --bind 0.0.0.0
