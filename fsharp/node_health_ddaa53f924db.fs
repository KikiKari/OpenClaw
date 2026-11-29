// abstraction-provenance: {"artifact_sha256": "bb1a5f5b6e222e31ce503b60cd903925e87a419982036b0e36dab3a26deca84e", "source_sha256": "8cb73cb9ea3a2ccee09205fcea5d8d2e1f29c369b21a3dfcf948b8029436a339", "target_language": "fsharp"}
// node_health.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/node-health-monitor/scripts/node_health.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Node Health Monitor - Multi-Node Gesundheitsüberwachung

open System
open System.IO
open System.Diagnostics
open System.Text.Json
open System.Collections.Generic

// Konfiguration
let WORKSPACE = Path.Combine("/home/openclaw/.openclaw/workspace")
let HEALTH_DB = Path.Combine(WORKSPACE, "db/health.db")
let LOG_FILE = Path.Combine(WORKSPACE, "logs/node-health.log")

// Node-Definitionen
let NODES = dict [
    ("node1", dict [
        ("name", "Gateway")
        ("host", "localhost")
        ("user", "openclaw")
        ("critical", "True")
    ])
    ("node2", dict [
        ("name", "Worker")
        ("host", "100.92.155.34")
        ("user", "root")
        ("ssh_key", "~/.ssh/id_rsa")
    ])
    ("node3", dict [
        ("name", "Relay")
        ("host", "185.242.xxx.xxx")
        ("user", "root")
        ("disk_warning", "85")
    ])
    ("node5", dict [
        ("name", "Redmi")
        ("host", "192.168.1.x")
        ("user", "openclaw")
        ("optional", "True")
    ])
]

let log (message: string) (level: string) =
    // Logging
    let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
    let entry = sprintf "[%s] [%s] %s" timestamp level message
    printfn "%s" entry
    let logDir = Path.GetDirectoryName(LOG_FILE)
    Directory.CreateDirectory(logDir) |> ignore
    File.AppendAllText(LOG_FILE, entry + "\n")

let checkPing (host: string) (timeout: int) =
    // Prüft Erreichbarkeit
    try
        let startInfo = ProcessStartInfo("ping", sprintf "-c 1 -W %d %s" timeout host)
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        use proc = Process.Start(startInfo)
        proc.WaitForExit()
        proc.ExitCode = 0
    with
    | _ -> false

let checkSsh (nodeConfig: IDictionary<string, string>) =
    // Prüft SSH-Verbindung
    let host = nodeConfig.["host"]
    let user = if nodeConfig.ContainsKey("user") then nodeConfig.["user"] else "root"
    
    let cmd = ["ssh"; "-o"; "ConnectTimeout=10"; "-o"; "BatchMode=yes";
               sprintf "%s@%s" user host; "echo \"OK\""]
    
    try
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- "ssh"
        startInfo.Arguments <- String.Join(" ", cmd.[1..])
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        use proc = Process.Start(startInfo)
        let output = proc.StandardOutput.ReadToEnd()
        proc.WaitForExit()
        proc.ExitCode = 0 && output.Contains("OK")
    with
    | _ -> false

let getNodeMetrics (nodeConfig: IDictionary<string, string>) =
    // Holt Metriken via SSH
    let host = nodeConfig.["host"]
    let user = if nodeConfig.ContainsKey("user") then nodeConfig.["user"] else "root"
    
    let metrics = Dictionary<string, obj>()
    metrics.["timestamp"] <- DateTime.Now.ToString("o")
    metrics.["available"] <- box false
    metrics.["cpu"] <- null
    metrics.["ram"] <- null
    metrics.["disk"] <- null
    metrics.["load"] <- null
    
    // SSH-Command für alle Metriken
    let cmd = sprintf """ssh -o ConnectTimeout=10 %s@%s '
        # CPU
        echo "CPU:$(top -bn1 | grep "Cpu(s)" | awk "{print \$2}" | cut -d"%%" -f1)"
        
        # RAM
        echo "RAM:$(free | grep Mem | awk "{print (\$3/\$2) * 100.0}")"
        
        # Disk
        echo "DISK:$(df -h / | tail -1 | awk "{print \$5}" | tr -d "%%")"
        
        # Load
        echo "LOAD:$(uptime | awk -F"load average:" "{print \$2}" | awk "{print \$1}" | tr -d ",")"
        
        # Gateway Status
        if command -v openclaw >/dev/null 2>&1; then
            systemctl is-active openclaw-gateway 2>/dev/null || echo "GATEWAY:inactive"
        fi
    '""" user host
    
    try
        let startInfo = ProcessStartInfo("bash", sprintf "-c \"%s\"" cmd)
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.StandardOutputEncoding <- Text.Encoding.UTF8
        use proc = Process.Start(startInfo)
        proc.StandardInput.Close()
        let outputTask = proc.StandardOutput.ReadToEndAsync()
        let errorTask = proc.StandardError.ReadToEndAsync()
        if proc.WaitForExit(15000) then
            if proc.ExitCode = 0 then
                metrics.["available"] <- box true
                let output = outputTask.Result
                for line in output.Trim().Split('\n') do
                    if line.Contains(":") then
                        let parts = line.Split(':')
                        let key = parts.[0]
                        let value = String.Join(":", parts.[1..])
                        match key with
                        | "CPU" -> 
                            let floatValue = Double.Parse(value)
                            metrics.["cpu"] <- box floatValue
                        | "RAM" -> 
                            let floatValue = Double.Parse(value)
                            metrics.["ram"] <- box floatValue
                        | "DISK" -> 
                            let intValue = Int32.Parse(value)
                            metrics.["disk"] <- box intValue
                        | "LOAD" -> 
                            let floatValue = Double.Parse(value)
                            metrics.["load"] <- box floatValue
                        | "GATEWAY" -> 
                            metrics.["gateway_status"] <- box value
                        | _ -> ()
        else
            log (sprintf "SSH timeout for %s" nodeConfig.["name"]) "WARN"
    with
    | ex -> log (sprintf "Error checking %s: %s" nodeConfig.["name"] ex.Message) "ERROR"
    
    metrics

let checkAlerts (nodeId: string) (nodeConfig: IDictionary<string, string>) (metrics: IDictionary<string, obj>) =
    // Prüft Schwellwerte und generiert Alerts
    let alerts = ResizeArray<Dictionary<string, string>>()
    
    // Verfügbarkeit
    let available = unbox<bool> metrics.["available"]
    if not available then
        let optional = if nodeConfig.ContainsKey("optional") then Boolean.Parse(nodeConfig.["optional"]) else false
        if not optional then
            let alert = Dictionary<string, string>()
            alert.["level"] <- "CRITICAL"
            alert.["message"] <- sprintf "Node %s nicht erreichbar!" nodeConfig.["name"]
            alerts.Add(alert)
    else
        // CPU
        if metrics.["cpu"] <> null then
            let cpuValue = unbox<float> metrics.["cpu"]
            if cpuValue > 90.0 then
                let alert = Dictionary<string, string>()
                alert.["level"] <- "WARNING"
                alert.["message"] <- sprintf "Node %s: CPU bei %.1f%%" nodeConfig.["name"] cpuValue
                alerts.Add(alert)
        
        // RAM
        if metrics.["ram"] <> null then
            let ramValue = unbox<float> metrics.["ram"]
            if ramValue > 90.0 then
                let alert = Dictionary<string, string>()
                alert.["level"] <- "WARNING"
                alert.["message"] <- sprintf "Node %s: RAM bei %.1f%%" nodeConfig.["name"] ramValue
                alerts.Add(alert)
        
        // Disk
        let diskThreshold = if nodeConfig.ContainsKey("disk_warning") then Int32.Parse(nodeConfig.["disk_warning"]) else 85
        if metrics.["disk"] <> null then
            let diskValue = unbox<int> metrics.["disk"]
            if diskValue > diskThreshold then
                let level = if diskValue > 95 then "CRITICAL" else "WARNING"
                let alert = Dictionary<string, string>()
                alert.["level"] <- level
                alert.["message"] <- sprintf "Node %s: Disk bei %d%%" nodeConfig.["name"] diskValue
                alerts.Add(alert)
        
        // Gateway
        let critical = if nodeConfig.ContainsKey("critical") then Boolean.Parse(nodeConfig.["critical"]) else false
        if critical && metrics.ContainsKey("gateway_status") then
            let gatewayStatus = unbox<string> metrics.["gateway_status"]
            if gatewayStatus = "inactive" then
                let alert = Dictionary<string, string>()
                alert.["level"] <- "CRITICAL"
                alert.["message"] <- sprintf "Node %s: OpenClaw Gateway nicht aktiv!" nodeConfig.["name"]
                alerts.Add(alert)
    
    alerts

let sendAlert (alert: IDictionary<string, string>) =
    // Sendet Alert via channel-status-agent
    try
        let scriptPath = Path.Combine(WORKSPACE, "skills/channel-status-agent/scripts/channel_status.py")
        let cmd = ["python3"; scriptPath; "--type"; "alert"; "--message"; sprintf "%s: %s" alert.["level"] alert.["message"]]
        
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- "python3"
        startInfo.Arguments <- sprintf "%s --type alert --message \"%s: %s\"" scriptPath alert.["level"] alert.["message"]
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        use proc = Process.Start(startInfo)
        proc.WaitForExit()
        log (sprintf "Alert sent: %s" alert.["message"]) "INFO"
    with
    | ex -> log (sprintf "Failed to send alert: %s" ex.Message) "ERROR"

[<EntryPoint>]
let main argv =
    // Hauptfunktion
    let args = argv |> List.ofArray
    
    let mutable nodeArg = "all"
    let mutable checkArg = "all"
    let mutable alertFlag = false
    
    // Simple argument parsing
    for i in 0 .. args.Length - 1 do
        match args.[i] with
        | "--node" when i + 1 < args.Length -> nodeArg <- args.[i + 1]
        | "--check" when i + 1 < args.Length -> checkArg <- args.[i + 1]
        | "--alert" -> alertFlag <- true
        | _ -> ()
    
    // Nodes bestimmen
    let nodesToCheck = 
        if nodeArg = "all" then 
            NODES 
        else 
            if NODES.ContainsKey(nodeArg) then
                dict [(nodeArg, NODES.[nodeArg])]
            else
                log (sprintf "Unknown node: %s" nodeArg) "ERROR"
                exit 1
    
    // Health-Checks durchführen
    let allAlerts = ResizeArray<IDictionary<string, string>>()
    
    for nodeEntry in nodesToCheck do
        let nodeId = nodeEntry.Key
        let nodeConfig = nodeEntry.Value
        log (sprintf "Checking %s (%s)" nodeConfig.["name"] nodeId) "INFO"
        
        // Ping
        if checkArg = "ping" || checkArg = "all" then
            if nodeConfig.["host"] <> "localhost" then
                let pingOk = checkPing nodeConfig.["host"] 5
                log (sprintf "  Ping: %s" (if pingOk then "OK" else "FAILED")) "INFO"
        
        // SSH
        if checkArg = "ssh" || checkArg = "all" then
            let sshOk = checkSsh nodeConfig
            log (sprintf "  SSH: %s" (if sshOk then "OK" else "FAILED")) "INFO"
        
        // Metriken
        if checkArg = "metrics" || checkArg = "all" then
            let metrics = getNodeMetrics nodeConfig
            
            let available = unbox<bool> metrics.["available"]
            if available then
                if metrics.["cpu"] <> null then
                    log (sprintf "  CPU: %.1f%%" (unbox<float> metrics.["cpu"])) "INFO"
                else
                    log "  CPU: N/A" "INFO"
                
                if metrics.["ram"] <> null then
                    log (sprintf "  RAM: %.1f%%" (unbox<float> metrics.["ram"])) "INFO"
                else
                    log "  RAM: N/A" "INFO"
                
                if metrics.["disk"] <> null then
                    log (sprintf "  Disk: %d%%" (unbox<int> metrics.["disk"])) "INFO"
                else
                    log "  Disk: N/A" "INFO"
                
                if metrics.["load"] <> null then
                    log (sprintf "  Load: %f" (unbox<float> metrics.["load"])) "INFO"
                else
                    log "  Load: N/A" "INFO"
            else
                log "  Metrics: UNAVAILABLE" "INFO"
            
            // Alerts prüfen
            let alerts = checkAlerts nodeId nodeConfig metrics
            for alert in alerts do
                allAlerts.Add(alert)
    
    // Alerts senden
    if alertFlag && allAlerts.Count > 0 then
        log (sprintf "\nSending %d alerts..." allAlerts.Count) "INFO"
        for alert in allAlerts do
            sendAlert alert
    elif allAlerts.Count > 0 then
        log (sprintf "\n%d alerts found (use --alert to send)" allAlerts.Count) "INFO"
    else
        log "\nAll nodes healthy!" "INFO"
    
    0
