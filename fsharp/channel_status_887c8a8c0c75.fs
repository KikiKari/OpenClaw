// abstraction-provenance: {"artifact_sha256": "9be0ae04727271014ae285a67f3932afcc9bdd87f111a5ad378c14f459e38364", "source_sha256": "705cb2cc5900c507db1038d107f06e2f8452a95c37d0611cd27dfe2ed61dd498", "target_language": "fsharp"}
// channel_status.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/channel-status-agent/scripts/channel_status.py
// auch in: OpenClaw@gateway2:skills/channel-status-agent/scripts/channel_status.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module ChannelStatus

open System
open System.Diagnostics
open System.IO
open System.Text.Json
open System.Text.Json.Serialization

// Konfiguration
let WORKSPACE = Path.Combine("/home/openclaw/.openclaw/workspace")
let LOGS_DB = Path.Combine(WORKSPACE, "db/logs.db")
let CONFIG_FILE = Path.Combine(WORKSPACE, "config/channel-status.json")
let LOG_FILE = Path.Combine(WORKSPACE, "logs/channel-status.log")

type NodeStatus = {
    name: string
    status: string
    reason: string option
}

type SystemInfo = {
    disk_used: string option
    ram_total: string option
    ram_used: string option
}

type StatusInfo = {
    timestamp: string
    nodes: Map<string, NodeStatus>
    agents: Map<string, obj>
    system: SystemInfo
}

let log (message: string) (level: string) =
    let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
    let entry = $"[{timestamp}] [{level}] {message}"
    printfn "%s" entry
    Directory.CreateDirectory(Path.GetDirectoryName(LOG_FILE)) |> ignore
    File.AppendAllText(LOG_FILE, entry + "\n")

let runCommand (cmd: string) (args: string) =
    let startInfo = ProcessStartInfo(cmd, args)
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.UseShellExecute <- false
    use proc = new Process()
    proc.StartInfo <- startInfo
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd()
    let error = proc.StandardError.ReadToEnd()
    proc.WaitForExit()
    (proc.ExitCode, output, error)

let getSystemStatus () =
    let status = {
        timestamp = DateTime.Now.ToString("o")
        nodes = Map.empty
        agents = Map.empty
        system = { disk_used = None; ram_total = None; ram_used = None }
    }

    // Node-Status (vereinfacht)
    let nodes = [
        ("node1", { name = "Gateway"; status = "online"; reason = None })
        ("node2", { name = "Worker"; status = "online"; reason = None })
        ("node3", { name = "Relay"; status = "offline"; reason = Some "disk full" })
        ("node5", { name = "Redmi"; status = "intermittent"; reason = None })
        ("node7", { name = "Docker"; status = "planned"; reason = None })
    ] |> Map.ofList

    let mutable activeCrons = "unknown"
    try
        let (exitCode, stdout, _) = runCommand "crontab" "-l"
        if exitCode = 0 then
            let lines = stdout.Split('\n')
            let count = lines |> Array.filter (fun line -> not (line.StartsWith("#")) && not (String.IsNullOrWhiteSpace(line))) |> Array.length
            activeCrons <- string count
    with _ ->
        ()

    let mutable systemInfo = { disk_used = None; ram_total = None; ram_used = None }

    try
        let (dfCode, dfOut, _) = runCommand "df" "-h /"
        if dfCode = 0 then
            for line in dfOut.Split('\n') do
                if line.Contains("/") && line.Contains("%") then
                    let parts = line.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                    if parts.Length >= 5 then
                        systemInfo <- { systemInfo with disk_used = Some parts.[4] }
                        break
    with _ -> ()

    try
        let (freeCode, freeOut, _) = runCommand "free" "-h"
        if freeCode = 0 then
            for line in freeOut.Split('\n') do
                if line.Contains("Mem:") then
                    let parts = line.Split(' ', StringSplitOptions.RemoveEmptyEntries)
                    if parts.Length >= 3 then
                        systemInfo <- { systemInfo with ram_total = Some parts.[1]; ram_used = Some parts.[2] }
                        break
    with _ -> ()

    { status with 
        nodes = nodes
        agents = Map [("active_crons", activeCrons :> obj)]
        system = systemInfo
    }

let formatDailyStatus (status: StatusInfo) =
    let nodes = status.nodes
    let onlineCount = nodes |> Map.filter (fun _ v -> v.status = "online") |> Map.count

    let mutable message = $"📊 **Täglicher Status-Report**\n🗓️ {DateTime.Now.ToString("yyyy-MM-dd HH:mm")}\n\n**🖥️ Nodes ({onlineCount}/5 online):**\n"

    nodes |> Map.iter (fun nodeId info ->
        let emoji = 
            match info.status with
            | "online" -> "🟢"
            | "offline" -> "🔴"
            | _ -> "🟡"
        message <- message + $"{emoji} {info.name}: {info.status}"
        match info.reason with
        | Some r -> message <- message + $" ({r})\n"
        | None -> message <- message + "\n"
    )

    message <- message + $"\n**🤖 Agents:**\nAktive Cron-Jobs: {status.agents.["active_crons"]}\n"

    match status.system.disk_used with
    | Some _ ->
        message <- message + "\n**💾 System:**\n"
        message <- message + $"Disk: {status.system.disk_used.Value} belegt\n"
        message <- message + $"RAM: {status.system.ram_used.Value} / {status.system.ram_total.Value}\n"
    | None -> ()

    message

let formatWeeklyStatus (status: StatusInfo) =
    let weekNum = DateTime.Now.ToString("yyyy-ww")
    $"""📈 **Wöchentlicher Report**
📅 Woche {DateTime.Now.ToString("%V")} - {DateTime.Now.Year}

**Zusammenfassung:**
- 5 aktive Sub-Agents
- 11 Skills synchronisiert
- 3 neue Features implementiert

**Top-Ereignisse:**
1. ClawHub-Git Sync implementiert ✅
2. Node 3 Disk voll (95%) ⚠️
3. Channel-Status-Agent aktiviert 🆕

**Geplante Wartungen:**
- Node 3: Disk-Cleanup erforderlich
- Node 7: Docker-Setup ausstehend
"""

let sendToChannel (message: string) (channelType: string) (channelId: string) =
    if channelType = "telegram" then
        let cmdArgs = $"message send --target {channelId} --message \"{message}\""
        try
            let (exitCode, _, stderr) = runCommand "openclaw" cmdArgs
            if exitCode = 0 then
                log $"Message sent to {channelType} {channelId}" "INFO"
                true
            else
                log $"Failed to send: {stderr}" "ERROR"
                false
        with ex ->
            log $"Send error: {ex.Message}" "ERROR"
            false
    else
        log $"Channel type {channelType} not implemented" "WARN"
        false

type Arguments = {
    Type: string
    Message: string option
    Channel: string
    DryRun: bool
}

let parseArguments (args: string[]) =
    let mutable ``type`` = ""
    let mutable message = None
    let mutable channel = "-1002381931352"
    let mutable dryRun = false

    let rec parse args idx =
        if idx < args.Length then
            match args.[idx] with
            | "--type" when idx + 1 < args.Length -> ``type`` <- args.[idx + 1]; parse args (idx + 2)
            | "--message" when idx + 1 < args.Length -> message <- Some args.[idx + 1]; parse args (idx + 2)
            | "--channel" when idx + 1 < args.Length -> channel <- args.[idx + 1]; parse args (idx + 2)
            | "--dry-run" -> dryRun <- true; parse args (idx + 1)
            | _ -> parse args (idx + 1)
        else
            { Type = ``type``; Message = message; Channel = channel; DryRun = dryRun }

    parse args 0

[<EntryPoint>]
let main argv =
    Directory.CreateDirectory(Path.GetDirectoryName(LOG_FILE)) |> ignore
    
    let args = parseArguments argv
    log $"Starting {args.Type} status update" "INFO"

    // Status sammeln
    let status = getSystemStatus()

    // Message formatieren
    let message = 
        match args.Type with
        | "daily" -> formatDailyStatus status
        | "weekly" -> formatWeeklyStatus status
        | "alert" -> $"🚨 **ALERT**\n{defaultArg args.Message "Manual alert"}"
        | _ -> failwith "Invalid type"

    // Senden oder Dry-Run
    if args.DryRun then
        printfn "\n--- DRY RUN ---"
        printfn "%s" message
        printfn "--- END ---"
    else
        sendToChannel message "telegram" args.Channel |> ignore

    log "Status update completed" "INFO"
    0
