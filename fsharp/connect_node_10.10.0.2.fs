// abstraction-provenance: {"artifact_sha256": "62d71ccf5268e432a87490421e7ae1e0f120e11b9c258e2d238fad43cb17e0cb", "source_sha256": "e589b5d8038f1915b0343d851d46c3e8dd8f5dfd5bb79278bb77856f990260ec", "target_language": "fsharp"}
// connect_node_10.10.0.2.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:network/connect_node_10.10.0.2.sh
// auch in: OpenClaw@gateway2:vpn/connect_node_10.10.0.2.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// Connect Node 10.10.0.2 to Gateway as Node Mode

open System
open System.Diagnostics

let NODE_IP = "10.10.0.2"
let GATEWAY_URL = "ws://10.10.0.1:18789"
let SETUP_CODE = "eyJ1cmwiOiJ3czovLzEwLjEwLjAuMToxODc4OSIsImJvb3RzdHJhcFRva2VuIjoidG1ia1IzVWtYd3ljeENWOC1raU11SzBFVkxTejRWRlFhb2VBOHhnR1VNTSJ9"

// Helper function to execute SSH commands
let sshExec (command: string) =
    let psi = ProcessStartInfo()
    psi.FileName <- "ssh"
    psi.Arguments <- $"root@{NODE_IP} \"{command}\""
    psi.UseShellExecute <- false
    psi.RedirectStandardOutput <- true
    psi.RedirectStandardError <- true
    
    use proc = Process.Start(psi)
    let output = proc.StandardOutput.ReadToEnd()
    let error = proc.StandardError.ReadToEnd()
    proc.WaitForExit()
    
    if proc.ExitCode <> 0 then
        failwith $"SSH command failed: {error}"
    output

printfn "=== Connecting Node %s to Gateway ===" NODE_IP

// Check if openclaw is installed on node
try
    sshExec "which openclaw" |> ignore
with
| ex ->
    printfn "OpenClaw not installed on node %s, installing..." NODE_IP
    sshExec "npm install -g openclaw" |> ignore

// Install and start node service
sshExec "openclaw node install" |> ignore

// Configure node to connect to gateway
sshExec $"openclaw config set gateway.remote.url '{GATEWAY_URL}'" |> ignore
sshExec "openclaw config set gateway.mode remote" |> ignore

// Start node
sshExec "openclaw node start" |> ignore

printfn "=== Node %s should now be connecting to Gateway ===" NODE_IP
printfn "Check pending approvals with: openclaw nodes pending"
