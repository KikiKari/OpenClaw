// abstraction-provenance: {"artifact_sha256": "51336db6c840f3c4f11e5c670d9377cb2cf9ed3cbb1a5c463959dfddc54a85d9", "source_sha256": "0ea45de4496e55f73aa9b10188cc6a04921d74e1cadbe0ac04a948d0f2772243", "target_language": "fsharp"}
// node_health.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:skills/node-health-monitor/scripts/node_health.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module NodeHealthMonitor

open System
open System.IO
open System.Diagnostics
open System.Text.Json
open System.Collections.Generic

// Konfiguration
let workspace = Path.Combine(Environment.GetEnvironmentVariable("HOME"), ".openclaw/workspace")
let healthDb = Path.Combine(workspace, "db/health.db")
let logFile = Path.Combine(workspace, "logs/node-health.log")

// Node-Definitionen
let nodes = dict [
    ("node1", dict [
        ("name", "Node 1")
        ("host", "localhost")
        ("user", "openclaw")
        ("critical", "true")
    ])
    ("node2", dict [
        ("name", "Node 2")
        ("host", "10.10.0.2")
        ("user", "root")
        ("ssh_key", "~/.ssh/id_rsa")
        ("ssh_opts", "-o ConnectTimeout=10 -o BatchMode=yes")
    ])
    ("node3", dict [
        ("name", "Node 3")
        ("host", "localhost")
        ("user", "root")
        ("port", "18794")
        ("ssh_opts", "-p 18794 -o ConnectTimeout=10 -o BatchMode=yes")
        ("disk_warning", "85")
    ])
    ("node5", dict [
        ("name", "Redmi")
        ("host", "192.168.1.x")
        ("user", "openclaw")
        ("optional", "true")
    ])
]

let log (message: string) (level: string) =
    let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
    let entry = sprintf "[%s] [%s] %s" timestamp level message
    printfn "%s" entry
    Directory.CreateDirectory(Path.GetDirectoryName(logFile)) |> ignore
    File.AppendAllText(logFile, entry + "\n")

let checkPing (host: string) (timeout: int) =
    try
        let psi = ProcessStartInfo("ping", sprintf "-c 1 -W %d %s" timeout host)
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        let proc = Process.Start(psi)
        proc.WaitForExit()
        proc.ExitCode = 0
    with _ ->
        false

let checkSsh (nodeConfig: IDictionary<string, string>) =
    let host = nodeConfig.["host"]
    let user = if nodeConfig.ContainsKey("user") then nodeConfig.["user"] else "root"
    let sshOpts = if nodeConfig.ContainsKey("ssh_opts") then nodeConfig.["ssh_opts"] else ""
    let port = if nodeConfig.ContainsKey("port") then Some(nodeConfig.["port"]) else None
    
    let cmdArgs = [
        yield "ssh"
        if sshOpts <> "" then yield! sshOpts.Split(' ')
        match port with
        | Some p -> yield "-p"; yield p
        | None -> ()
        yield "-o"
        yield "ConnectTimeout=10"
        yield "-o"
        yield "BatchMode=yes"
        yield sprintf "%s@%s" user host
        yield "echo"
        yield "\"OK\""
    ]
    
    try
        let psi = ProcessStartInfo("ssh")
        psi.Arguments <- String.concat " " cmdArgs
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        let proc = Process.Start(psi)
        let output = proc.StandardOutput.ReadToEnd()
        proc.WaitForExit()
        proc.ExitCode = 0 && output.Contains("OK")
    with _ ->
        false

let getNodeMetrics (nodeConfig: IDictionary<string, string>) =
    let host = nodeConfig.["host"]
    let user = if nodeConfig.ContainsKey("user") then nodeConfig.["user"] else "root"
    
    let mutable metrics = dict [
        ("timestamp", DateTime.Now.ToString("o"))
        ("available", "false")
        ("cpu", "null")
        ("ram", "null")
        ("disk", "null")
        ("load", "null")
    ]
    
    let cmd = sprintf """
        ssh -o ConnectTimeout=10 %s@%s '
            # CPU
            echo "CPU:$(top -bn1 | grep \"Cpu(s)\" | awk \"{print \$2}\" | cut -d\"%%\" -f1)"
            
            # RAM
            echo "RAM:$(free | grep Mem | awk \"{print (\$3/\$2) * 100.0}\")"
            
            # Disk
            echo "DISK:$(df -h / | tail -1 | awk \"{print \$5}\" | tr -d \"%%\")"
            
            # Load
            echo "LOAD:$(uptime | awk -F\"load average:\" \"{print \$2}\" | awk \"{print \$1}\" | tr -d \",\")"
            
            # Gateway Status
            if command -v openclaw >/dev/null 2>&1; then
                systemctl is-active openclaw-gateway 2>/dev/null || echo "GATEWAY:inactive"
            fi
        '
    """ user host
    
    try
        let psi = ProcessStartInfo("bash")
        psi.Arguments <- sprintf "-c \"%s\"" cmd
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        let proc = Process.Start(psi)
        let output = proc.StandardOutput.ReadToEnd()
        proc.WaitForExit(15000) |> ignore // 15 second timeout
        
        if proc.ExitCode = 0 then
            metrics.["available"] <- "true"
            
            for line in output.Trim().Split('\n') do
                if line.Contains(":") then
                    let parts = line.Split(':')
                    if parts.Length = 2 then
                        let key = parts.[0].Trim()
                        let value = parts.[1].Trim()
                        match key with
                        | "CPU" -> metrics.["cpu"] <- value
                        | "RAM" -> metrics.["ram"] <- value
                        | "DISK" -> metrics.["disk"] <- value
                        | "LOAD" -> metrics.["load"] <- value
                        | "GATEWAY" -> metrics.["gateway_status"] <- value
                        | _ -> ()
        metrics
    with
    | :? TimeoutException -> 
        log (sprintf "SSH timeout for %s" nodeConfig.["name"]) "WARN"
        metrics
    | ex -> 
        log (sprintf "Error checking %s: %s" nodeConfig.["name"] ex.Message) "ERROR"
        metrics

let checkAlerts (nodeId: string) (nodeConfig: IDictionary<string, string>) (metrics: IDictionary<string, string>) =
    let alerts = ResizeArray<Dictionary<string, string>>()
    
    // Verfügbarkeit
    if metrics.["available"] <> "true" then
        if not (nodeConfig.ContainsKey("optional") && nodeConfig.["optional"] = "true") then
            let alert = Dictionary()
            alert.Add("level", "CRITICAL")
            alert.Add("message", sprintf "Node %s nicht erreichbar!" nodeConfig.["name"])
            alerts.Add(alert)
    else
        // CPU
        if metrics.ContainsKey("cpu") && metrics.["cpu"] <> "null" then
            let cpu = float metrics.["cpu"]
            if cpu > 90.0 then
                let alert = Dictionary()
                alert.Add("level", "WARNING")
                alert.Add("message", sprintf "Node %s: CPU bei %.1f%%" nodeConfig.["name"] cpu)
                alerts.Add(alert)
        
        // RAM
        if metrics.ContainsKey("ram") && metrics.["ram"] <> "null" then
            let ram = float metrics.["ram"]
            if ram > 90.0 then
                let alert = Dictionary()
                alert.Add("level", "WARNING")
                alert.Add("message", sprintf "Node %s: RAM bei %.1f%%" nodeConfig.["name"] ram)
                alerts.Add(alert)
        
        // Disk
        let diskThreshold = if nodeConfig.ContainsKey("disk_warning") then int nodeConfig.["disk_warning"] else 85
        if metrics.ContainsKey("disk") && metrics.["disk"] <> "null" then
            let disk = int metrics.["disk"]
            if disk > diskThreshold then
                let level = if disk > 95 then "CRITICAL" else "WARNING"
                let alert = Dictionary()
                alert.Add("level", level)
                alert.Add("message", sprintf "Node %s: Disk bei %d%%" nodeConfig.["name"] disk)
                alerts.Add(alert)
        
        // Gateway
        if nodeConfig.ContainsKey("critical") && nodeConfig.["critical"] = "true" && 
           metrics.ContainsKey("gateway_status") && metrics.["gateway_status"] = "inactive" then
            let alert = Dictionary()
            alert.Add("level", "CRITICAL")
            alert.Add("message", sprintf "Node %s: OpenClaw Gateway nicht aktiv!" nodeConfig.["name"])
            alerts.Add(alert)
    
    alerts

let sendAlert (alert: Dictionary<string, string>) =
    try
        let scriptPath = Path.Combine(workspace, "skills/channel-status-agent/scripts/channel_status.py")
        let psi = ProcessStartInfo("python3", sprintf "\"%s\" --type alert --message \"%s: %s\"" scriptPath alert.["level"] alert.["message"])
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        let proc = Process.Start(psi)
        proc.WaitForExit() |> ignore
        log (sprintf "Alert sent: %s" alert.["message"]) "INFO"
    with ex ->
        log (sprintf "Failed to send alert: %s" ex.Message) "ERROR"

[<EntryPoint>]
let main argv =
    let args = argv |> List.ofArray
    
    let mutable nodeArg = "all"
    let mutable checkArg = "all"
    let mutable sendAlerts = false
    
    let rec parseArgs lst =
        match lst with
        | "--node" :: value :: rest -> nodeArg <- value; parseArgs rest
        | "--check" :: value :: rest -> checkArg <- value; parseArgs rest
        | "--alert" :: rest -> sendAlerts <- true; parseArgs rest
        | _ :: rest -> parseArgs rest
        | [] -> ()
    
    parseArgs args
    
    // Nodes bestimmen
    let nodesToCheck = 
        if nodeArg = "all" then
            nodes
        else
            if nodes.ContainsKey(nodeArg) then
                dict [(nodeArg, nodes.[nodeArg])]
            else
                log (sprintf "Unknown node: %s" nodeArg) "ERROR"
                exit 1
    
    // Health-Checks durchführen
    let allAlerts = ResizeArray<Dictionary<string, string>>()
    
    for kvp in nodesToCheck do
        let nodeId = kvp.Key
        let nodeConfig = kvp.Value
        log (sprintf "Checking %s (%s)" nodeConfig.["name"] nodeId) "INFO"
        
        // Ping
        if checkArg = "ping" || checkArg = "all" then
            if nodeConfig.["host"] <> "localhost" then
                let pingOk = checkPing nodeConfig.["host"] 10
                log (sprintf "  Ping: %s" (if pingOk then "OK" else "FAILED")) "INFO"
        
        // SSH
        if checkArg = "ssh" || checkArg = "all" then
            let sshOk = checkSsh nodeConfig
            log (sprintf "  SSH: %s" (if sshOk then "OK" else "FAILED")) "INFO"
        
        // Metriken
        if checkArg = "metrics" || checkArg = "all" then
            let metrics = getNodeMetrics nodeConfig
            
            if metrics.["available"] = "true" then
                if metrics.ContainsKey("cpu") && metrics.["cpu"] <> "null" then
                    log (sprintf "  CPU: %s%%" metrics.["cpu"]) "INFO"
                else
                    log "  CPU: N/A" "INFO"
                
                if metrics.ContainsKey("ram") && metrics.["ram"] <> "null" then
                    log (sprintf "  RAM: %s%%" metrics.["ram"]) "INFO"
                else
                    log "  RAM: N/A" "INFO"
                
                if metrics.ContainsKey("disk") && metrics.["disk"] <> "null" then
                    log (sprintf "  Disk: %s%%" metrics.["disk"]) "INFO"
                else
                    log "  Disk: N/A" "INFO"
                
                if metrics.ContainsKey("load") && metrics.["load"] <> "null" then
                    log (sprintf "  Load: %s" metrics.["load"]) "INFO"
                else
                    log "  Load: N/A" "INFO"
            else
                log "  Metrics: UNAVAILABLE" "INFO"
            
            // Alerts prüfen
            let alerts = checkAlerts nodeId nodeConfig metrics
            for alert in alerts do
                allAlerts.Add(alert)
    
    // Alerts senden
    if sendAlerts && allAlerts.Count > 0 then
        log (sprintf "\nSending %d alerts..." allAlerts.Count) "INFO"
        for alert in allAlerts do
            sendAlert alert
    elif allAlerts.Count > 0 then
        log (sprintf "\n%d alerts found (use --alert to send)" allAlerts.Count) "INFO"
    else
        log "\nAll nodes healthy!" "INFO"
    
    0
