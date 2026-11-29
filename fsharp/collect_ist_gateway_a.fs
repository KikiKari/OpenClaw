// abstraction-provenance: {"artifact_sha256": "ef568bf87dcc8e68fd65c5bfc6892f0412bd3476d8208aa64b5846cb942977ab", "source_sha256": "47064dbc7b32c01d57d42222f8cc3ac7caf9c8d82b98029dc5fc6ecb0d32f2c9", "target_language": "fsharp"}
// collect_ist_gateway_a.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/collect_ist_gateway_a.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Net.Http
open System.Text.RegularExpressions

let homeDir = Environment.GetEnvironmentVariable("HOME")
let baseDir = Path.Combine(homeDir, ".openclaw")
let outDir = Path.Combine(baseDir, "workspace", "vscode")
let nowUtc = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
let nowLocal = $"{DateTime.Now:yyyy-MM-dd HH:mm:ss} {TimeZoneInfo.Local.DisplayName.Split(',')[0]}"
let ts = DateTime.Now.ToString("yyyyMMdd-HHmmss")

let runCmd (cmd: string) (args: string) =
    let psi = ProcessStartInfo(cmd, args)
    psi.RedirectStandardOutput <- true
    psi.RedirectStandardError <- true
    psi.UseShellExecute <- false
    use proc = new Process()
    proc.StartInfo <- psi
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd()
    let error = proc.StandardError.ReadToEnd()
    proc.WaitForExit()
    if String.IsNullOrWhiteSpace(output) then "" else output.Trim()

let safeRunCmd cmd args =
    try
        runCmd cmd args
    with _ -> ""

let readFile path =
    if File.Exists(path) then File.ReadAllText(path).Trim()
    else ""

let fileExists path = File.Exists(path)
let dirExists path = Directory.Exists(path)

let listDir path =
    if Directory.Exists(path) then
        Directory.GetFileSystemEntries(path) |> Array.map Path.GetFileName
    else [||]

let inline trimQuotes (s: string) = s.Trim('"')

Directory.CreateDirectory(outDir) |> ignore

let istFile = Path.Combine(outDir, "IST-ZUSTAND_GATEWAY-A_NODE1.md")
let invFile = Path.Combine(outDir, "ARTEFAKT-INVENTAR_GATEWAY-A_NODE1.md")
let cfgFile = Path.Combine(outDir, "OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-A_NODE1.md")
let envFile = Path.Combine(outDir, "ENV-STATUS_GATEWAY-A_NODE1.md")
let runFile = Path.Combine(outDir, $"RUN-{ts}.md")

let openclawJson = Path.Combine(baseDir, "openclaw.json")
let envDot = Path.Combine(baseDir, ".env")
let envSystemd = Path.Combine(baseDir, "gateway.systemd.env")
let vscodeDir = Path.Combine(baseDir, ".vscode")

let hostnameFqdn = 
    try
        runCmd "hostname" "-f"
    with _ -> runCmd "hostname" ""

let hostnameShort = runCmd "hostname" ""
let arch = runCmd "uname" "-m"
let kernel = runCmd "uname" "-r"

let osPretty =
    if File.Exists("/etc/os-release") then
        try
            let content = File.ReadAllText("/etc/os-release")
            let m = Regex.Match(content, @"^PRETTY_NAME=(.*)")
            if m.Success then trimQuotes m.Groups.[1].Value
            else ""
        with _ -> ""
    else ""

let ipv4All = safeRunCmd "hostname" "-I"
let publicIp = try safeRunCmd "curl" "-4 -s --max-time 4 ifconfig.me" with _ -> ""
let tailscaleIp = try safeRunCmd "tailscale" "ip -4" with _ -> ""
let openclawVer = try safeRunCmd "openclaw" "--version" with _ -> ""
let nodeVer = try safeRunCmd "node" "-v" with _ -> ""

let publicIpFinal = if String.IsNullOrEmpty(publicIp) then "(nicht ermittelt)" else publicIp
let tailscaleIpFinal = if String.IsNullOrEmpty(tailscaleIp) then "(nicht ermittelt)" else tailscaleIp
let openclawVerFinal = if String.IsNullOrEmpty(openclawVer) then "(nicht ermittelt)" else openclawVer
let nodeVerFinal = if String.IsNullOrEmpty(nodeVer) then "(nicht ermittelt)" else nodeVer

let istContent = $"""
# IST-Zustand: Gateway A / Node 1

Stand (lokal): {nowLocal}  
Stand (UTC): {nowUtc}

## 1) Identitaet & System

- Gateway: **A**
- Node: **1**
- Hostname (short): `{hostnameShort}`
- Hostname (FQDN): `{hostnameFqdn}`
- Architektur: `{arch}`
- Kernel: `{kernel}`
- OS: `{osPretty}`
- IPv4 (lokal): `{ipv4All}`
- Public IPv4: `{publicIpFinal}`
- Tailscale IPv4: `{tailscaleIpFinal}`
- OpenClaw Version: `{openclawVerFinal}`
- Node.js Version: `{nodeVerFinal}`

## 2) Arbeitsverzeichnisse

- Basis: `{baseDir}`
- Funktionell VSCode: `{vscodeDir}`
- Workspace Doku: `{outDir}`

## 3) Kernartefakte (Existenz)

- `{openclawJson}`: {(if fileExists openclawJson then "vorhanden" else "fehlt")}
- `{envDot}`: {(if fileExists envDot then "vorhanden" else "fehlt")}
- `{envSystemd}`: {(if fileExists envSystemd then "vorhanden" else "fehlt")}
- `{Path.Combine(baseDir, "plugins/installs.json")}`: {(if fileExists (Path.Combine(baseDir, "plugins/installs.json")) then "vorhanden" else "fehlt")}
- `{Path.Combine(baseDir, "plugin-skills")}`: {(if dirExists (Path.Combine(baseDir, "plugin-skills")) then "vorhanden" else "fehlt")}
"""

File.WriteAllText(istFile, istContent)

let invContent = [
    "# Artefakt-Inventar: Gateway A / Node 1"
    ""
    $"Stand: {nowLocal}"
    ""
    "## Top-Level in ~/.openclaw"
    ""
    "```text"
    yield! listDir baseDir
    "```"
    ""
    "## ~/.openclaw/.vscode"
    ""
    "```text"
    if dirExists vscodeDir then
        for file in Directory.GetFiles(vscodeDir) do
            let info = File.GetAttributes(file)
            let name = Path.GetFileName(file)
            let size = (FileInfo(file)).Length
            yield $"{(if info.HasFlag(FileAttributes.Directory) then "d" else "-")}{name} ({size} bytes)"
    else
        yield "(nicht vorhanden)"
    "```"
    ""
    "## plugin-skills/"
    ""
    "```text"
    if dirExists (Path.Combine(baseDir, "plugin-skills")) then
        yield! listDir (Path.Combine(baseDir, "plugin-skills"))
    else
        yield "(nicht vorhanden)"
    "```"
    ""
    "## openclaw.json Backups"
    ""
    "```text"
    try
        let backups = Directory.GetFiles(baseDir, "openclaw.json.bak*")
        if backups.Length > 0 then
            yield! backups |> Array.map Path.GetFileName
        else
            yield "(keine gefunden)"
    with _ ->
        yield "(keine gefunden)"
    "```"
] |> String.concat "\n"

File.WriteAllText(invFile, invContent)

let cfgContent = [
    "# OpenClaw Config Snapshot: Gateway A / Node 1"
    ""
    $"Stand: {nowLocal}"
    ""
    "## Schluesselpositionen (grep)"
    ""
    "```text"
    if fileExists openclawJson then
        try
            let content = File.ReadAllText(openclawJson)
            let lines = content.Split('\n')
            for i = 0 to lines.Length - 1 do
                let line = lines.[i]
                if Regex.IsMatch(line, @"""gateway""|\""session\""|\""dmScope\""|\""auth\""|\""secrets\""|\""tools\""|\""plugins\""|\""profile\""|\""alsoAllow\""|\""denyCommands\""") then
                    yield $"{i + 1}: {line}"
        with _ -> ()
    else
        yield "openclaw.json fehlt"
    "```"
    ""
    "## Ausschnitt gateway/session/auth"
    ""
    "```json"
    if fileExists openclawJson then
        try
            let lines = File.ReadAllLines(openclawJson)
            let startLine = Math.Max(0, Math.Min(579, lines.Length - 1))
            let endLine = Math.Min(779, lines.Length - 1)
            for i in startLine..endLine do
                yield lines.[i]
        with _ ->
            yield """{ "error": "Fehler beim Lesen" }"""
    else
        yield """{ "error": "openclaw.json fehlt" }"""
    "```"
] |> String.concat "\n"

File.WriteAllText(cfgFile, cfgContent)

let envContent = [
    "# ENV-Status: Gateway A / Node 1"
    ""
    $"Stand: {nowLocal}"
    ""
    "## Dateien"
    ""
    "```text"
    try
        let files = [|envDot; envSystemd|]
        for file in files do
            if File.Exists(file) then
                let info = FileInfo(file)
                yield $"{info.Name}: {info.Length} bytes, last modified {info.LastWriteTime}"
    with _ -> ()
    "```"
    ""
    "## .env (vollstaendig)"
    ""
    "```dotenv"
    if fileExists envDot then
        yield readFile envDot
    else
        yield "# .env fehlt"
    "```"
    ""
    "## gateway.systemd.env (vollstaendig)"
    ""
    "```dotenv"
    if fileExists envSystemd then
        yield readFile envSystemd
    else
        yield "# gateway.systemd.env fehlt"
    "```"
] |> String.concat "\n"

File.WriteAllText(envFile, envContent)

let scriptPath = System.Reflection.Assembly.GetEntryAssembly().Location
let runContent = $"""
# Laufprotokoll Gateway A / Node 1

- Zeit (lokal): {nowLocal}
- Zeit (UTC): {nowUtc}
- Script: {scriptPath}

## Erzeugte Dateien

- {Path.GetFileName(istFile)}
- {Path.GetFileName(invFile)}
- {Path.GetFileName(cfgFile)}
- {Path.GetFileName(envFile)}
"""

File.WriteAllText(runFile, runContent)

printfn "OK: IST-Zustand erfasst."

try
    for file in Directory.GetFiles(outDir) do
        printfn "- %s" (Path.GetFileName(file))
with _ -> ()
