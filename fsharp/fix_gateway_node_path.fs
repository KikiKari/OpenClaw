// abstraction-provenance: {"artifact_sha256": "f0baf9333ae4d1d26019c6696d1db843ab7f3aeef7efaf2fd06c562955ccea29", "source_sha256": "04518825207cd6ef771c2d840daf0a025f3144f4e384f1d13b46e016570f59df", "target_language": "fsharp"}
// fix_gateway_node_path.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/fix_gateway_node_path.sh
// auch in: OpenClaw@gateway2:scripts/fix_gateway_node_path.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics

// Backup der originalen Service-Datei
let backupServiceFile () =
    let servicePath = "/etc/systemd/system/openclaw-gateway.service"
    let timestamp = DateTime.Now.ToString("yyyyMMdd_HHmmss")
    let backupPath = $"/etc/systemd/system/openclaw-gateway.service.backup-{timestamp}"
    File.Copy(servicePath, backupPath)

// Korrektur des Node.js Pfads in der Service-Datei
let fixNodePath () =
    let servicePath = "/etc/systemd/system/openclaw-gateway.service"
    let content = File.ReadAllText(servicePath)
    let updatedContent = content.Replace("/home/openclaw/.nvm/versions/node/v22.22.2/bin/node", "/usr/bin/node")
    File.WriteAllText(servicePath, updatedContent)

// Service neu laden und neu starten
let reloadAndRestartService () =
    let psi = ProcessStartInfo()
    psi.FileName <- "systemctl"
    psi.UseShellExecute <- false
    
    // daemon-reload
    psi.Arguments <- "daemon-reload"
    use proc1 = Process.Start(psi)
    proc1.WaitForExit()
    
    // restart service
    psi.Arguments <- "restart openclaw-gateway"
    use proc2 = Process.Start(psi)
    proc2.WaitForExit()

// Status prüfen
let checkStatus () =
    let psi = ProcessStartInfo()
    psi.FileName <- "systemctl"
    psi.Arguments <- "status openclaw-gateway --no-pager"
    psi.UseShellExecute <- false
    psi.RedirectStandardOutput <- true
    use proc = Process.Start(psi)
    let output = proc.StandardOutput.ReadToEnd()
    proc.WaitForExit()
    printf "%s" output

// Hauptausführung
backupServiceFile()
fixNodePath()
reloadAndRestartService()
checkStatus()
