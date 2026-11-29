// abstraction-provenance: {"artifact_sha256": "c097a3c3c03630207ded6ac5f28ecfde63189c6b8416ef50709d95eeef58ae57", "source_sha256": "580708ba8136a21db9caeff52911141c9a4f2ed6daed6f9b9dacaaf4beae3f0b", "target_language": "fsharp"}
// setup-xvfb-node2.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/setup-xvfb-node2.sh
// auch in: OpenClaw@gateway2:scripts/setup-xvfb-node2.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics

let executeCommand (program: string) (args: string) : int =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- program
    startInfo.Arguments <- args
    startInfo.UseShellExecute <- false
    startInfo.CreateNoWindow <- true
    use process = new Process()
    process.StartInfo <- startInfo
    process.Start() |> ignore
    process.WaitForExit()
    process.ExitCode

let ensureRoot () =
    let userName = Environment.UserName
    if userName <> "root" then
        printfn "Dieses Skript muss als root ausgeführt werden."
        exit 1

let main () =
    ensureRoot ()
    
    printfn "=== Xvfb + Chromium Setup für Node 2 ==="
    
    // Update & Install
    let updateResult = executeCommand "apt-get" "update"
    if updateResult <> 0 then
        failwith "apt-get update fehlgeschlagen"
    
    let packages = [
        "xvfb"
        "chromium-browser"
        "chromium-chromedriver"
        "fonts-liberation"
        "libappindicator3-1"
        "libasound2"
        "libatk-bridge2.0-0"
        "libatk1.0-0"
        "libcups2"
        "libgtk-3-0"
        "libnspr4"
        "libnss3"
        "libxss1"
        "xdg-utils"
    ]
    
    let installResult = executeCommand "apt-get" ("-y install " + String.concat " " packages)
    if installResult <> 0 then
        failwith "Paketinstallation fehlgeschlagen"
    
    // Xvfb Systemd Service erstellen
    let serviceContent = """[Unit]
Description=X Virtual Framebuffer
After=network.target

[Service]
Type=simple
User=openclaw
ExecStart=/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -ac +extension GLX +render -noreset
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
"""
    
    File.WriteAllText("/etc/systemd/system/xvfb.service", serviceContent)
    
    // Service aktivieren
    let daemonReloadResult = executeCommand "systemctl" "daemon-reload"
    if daemonReloadResult <> 0 then
        failwith "systemctl daemon-reload fehlgeschlagen"
    
    let enableResult = executeCommand "systemctl" "enable xvfb"
    if enableResult <> 0 then
        failwith "systemctl enable xvfb fehlgeschlagen"
    
    let startResult = executeCommand "systemctl" "start xvfb"
    if startResult <> 0 then
        failwith "systemctl start xvfb fehlgeschlagen"
    
    printfn "=== Xvfb läuft auf DISPLAY :99 ==="
    printfn "Chromium Version:"
    let versionProc = Process.Start("chromium-browser", "--version")
    versionProc.WaitForExit()
    if versionProc.ExitCode <> 0 then
        printfn "Chromium nicht gefunden"

    printfn "=== Setup abgeschlossen ==="

main ()
