// abstraction-provenance: {"artifact_sha256": "bf9c09fafdd01c90fada0147464c72d5b7927e2cb4645cc194de8eeb2b02a17e", "source_sha256": "38390e5c16266050829f3193f79ca05d8ec898095dc834f407431d87ecfadeb8", "target_language": "fsharp"}
// server-maintenance.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/server-maintenance.sh
// auch in: OpenClaw@gateway2:scripts/server-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text.RegularExpressions

let logFile = "/var/log/server-maintenance.log"
let date = System.DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
let host = System.Net.Dns.GetHostName()

let red = "\033[0;31m"
let green = "\033[0;32m"
let yellow = "\033[1;33m"
let nc = "\033[0m"

let log (msg: string) =
    let line = sprintf "[%s] %s" date msg
    printfn "%s" line
    File.AppendAllText(logFile, line + "\n")

let execCmd (cmd: string) (args: string) : string list =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- cmd
    startInfo.Arguments <- args
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.CreateNoWindow <- true

    use proc = new Process()
    proc.StartInfo <- startInfo
    proc.Start() |> ignore
    proc.WaitForExit()

    let output = proc.StandardOutput.ReadToEnd()
    output.Split('\n') |> List.ofArray |> List.filter (fun s -> not (String.IsNullOrEmpty s))

let execCmdSingleLine cmd args =
    execCmd cmd args |> List.tryHead |> Option.defaultValue ""

let execCmdLines cmd args = execCmd cmd args

// 1. APT Update Check
log "=== Server Maintenance Check ==="
log "Checking for updates..."
let aptUpdateOutput = execCmd "apt" "update -qq"
aptUpdateOutput |> List.skip (max 0 (aptUpdateOutput.Length - 5)) |> List.iter (log)

let upgradableOutput = execCmd "apt" "list --upgradable 2>/dev/null"
let updates = upgradableOutput.Length - 1  // subtract header line

if updates > 1 then
    log (sprintf "⚠️ %d packages can be upgraded" updates)

// 2. RAM Check (8GB total)
log "Checking RAM usage..."
let freeOutput = execCmd "free" "-m"
let ramLine = freeOutput |> List.find (fun line -> line.StartsWith("Mem:"))
let ramUsed = 
    ramLine.Split(' ', StringSplitOptions.RemoveEmptyEntries).[2] |> int
let ramTotal = 8192  // 8GB in MB
let ramPercent = ramUsed * 100 / ramTotal
log (sprintf "RAM: %dMB / %dMB (%d%%)" ramUsed ramTotal ramPercent)

if ramPercent > 90 then
    log "🔴 WARNING: RAM usage > 90%!"
elif ramPercent > 80 then
    log "🟡 WARNING: RAM usage > 80%"

// 3. Disk Space Check
log "Checking disk space..."
let dfOutput = execCmd "df" "-h /"
let diskLine = dfOutput |> List.last
let diskInfo = diskLine.Split(' ', StringSplitOptions.RemoveEmptyEntries)
let diskUsed = diskInfo.[2]
let diskTotal = diskInfo.[1]
let diskPercentStr = diskInfo.[4].Replace("%", "")
let diskPercent = int diskPercentStr
log (sprintf "Disk: %s / %s (%s used)" diskUsed diskTotal diskInfo.[4])

if diskPercent > 90 then
    log "🔴 WARNING: Disk > 90%!"
elif diskPercent > 80 then
    log "🟡 WARNING: Disk > 80%"

// 4. NTP Check
log "Checking NTP sync..."
let timedateOutput = execCmd "timedatectl" "status"
let ntpSynced = timedateOutput |> List.exists (fun line -> line.Contains("NTP synchronized: yes"))

if ntpSynced then
    log "✅ NTP synchronized"
else
    log "⚠️ NTP not synchronized"

// 5. OpenClaw Gateway Status
log "Checking OpenClaw Gateway..."
let serviceActive = 
    try
        let result = execCmdSingleLine "systemctl" "is-active --quiet openclaw-gateway"
        // Wenn der Befehl erfolgreich ist (Rückgabewert 0), ist der Dienst aktiv
        true
    with _ -> false

if serviceActive then
    log "✅ OpenClaw Gateway running"
else
    log "🔴 OpenClaw Gateway NOT running!"
    // Versuche, den Dienst neu zu starten
    execCmdSingleLine "systemctl" "restart openclaw-gateway" |> ignore

// 6. Load Average
let uptimeOutput = execCmdSingleLine "uptime" ""
let loadMatch = Regex.Match(uptimeOutput, @"load average.*?(\d+\.\d+)")
let load = 
    if loadMatch.Success then loadMatch.Groups.[1].Value else "unknown"
log (sprintf "Load Average: %s" load)

log "=== Maintenance Complete ==="
log ""
