// abstraction-provenance: {"artifact_sha256": "43527f2b2b9a583b000a968a689131f706e8edcef89266f7eee31cbe972f531e", "source_sha256": "da890cc26fb848b78b6a85373d6cfa4e08f6e7c2002921e1c0247960b8b361d7", "target_language": "fsharp"}
// collect_ist_gateway_b.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway2:scripts/collect_ist_gateway_b.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Net.Http
open System.Text.RegularExpressions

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
    if proc.ExitCode <> 0 then
        ""
    else
        output.Trim()

let getEnvVar var = Environment.GetEnvironmentVariable(var)

let baseDir = Path.Combine(getEnvVar "HOME", ".openclaw")
let outDir = Path.Combine(baseDir, "workspace", "vscode")
let nowUtc = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
let nowLocal = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss zzz")
let ts = DateTime.Now.ToString("yyyyMMdd-HHmmss")

Directory.CreateDirectory(outDir) |> ignore

let istFile = Path.Combine(outDir, "IST-ZUSTAND_GATEWAY-B_NODE7.md")
let invFile = Path.Combine(outDir, "ARTEFAKT-INVENTAR_GATEWAY-B_NODE7.md")
let cfgFile = Path.Combine(outDir, "OPENCLAW-CONFIG-SNAPSHOT_GATEWAY-B_NODE7.md")
let envFile = Path.Combine(outDir, "ENV-STATUS_GATEWAY-B_NODE7.md")
let runFile = Path.Combine(outDir, $"RUN-{ts}.md")

let openclawJson = Path.Combine(baseDir, "openclaw.json")
let envDot = Path.Combine(baseDir, ".env")
let envSystemd = Path.Combine(baseDir, "gateway.systemd.env")
let vscodeDir = Path.Combine(baseDir, ".vscode")

let hostnameFqdn = 
    try
        runCmd "hostname" "-f"
    with _ ->
        runCmd "hostname" ""

let hostnameShort = runCmd "hostname" ""
let arch = runCmd "uname" "-m"
let kernel = runCmd "uname" "-r"
let osPretty = 
    try
        let content = File.ReadAllText("/etc/os-release")
        let m = Regex.Match(content, @"^PRETTY_NAME=(.*)$", RegexOptions.Multiline)
        if m.Success then
            m.Groups.[1].Value.Trim('"')
        else
            ""
    with _ -> ""

let ipv4All = 
    try
        runCmd "hostname" "-I"
    with _ -> ""

let httpClient = new HttpClient()
httpClient.Timeout <- TimeSpan.FromSeconds(4.0)

let publicIp = 
    try
        async {
            let! ct = Async.CancellationToken
            let! response = httpClient.GetStringAsync("https://ifconfig.me/ip", ct)
            return response.Trim()
        } |> Async.RunSynchronously
    with _ -> ""

let tailscaleIp = 
    try
        runCmd "tailscale" "ip -4"
    with _ -> ""

let openclawVer = 
    try
        runCmd "openclaw" "--version"
    with _ -> ""

let nodeVer = 
    try
        runCmd "node" "-v"
    with _ -> ""

let publicIpFinal = if String.IsNullOrEmpty(publicIp) then "(nicht ermittelt)" else publicIp
let tailscaleIpFinal = if String.IsNullOrEmpty(tailscaleIp) then "(nicht ermittelt)" else tailscaleIp
let openclawVerFinal = if String.IsNullOrEmpty(openclawVer) then "(nicht ermittelt)" else openclawVer
let nodeVerFinal = if String.IsNullOrEmpty(nodeVer) then "(nicht ermittelt)" else nodeVer

let checkFileExists path = if File.Exists(path) then "vorhanden" else "fehlt"
let checkDirExists path = if Directory.Exists(path) then "vorhanden" else "fehlt"

let istContent = $"""
# IST-Zustand: Gateway B / Node 7

Stand (lokal): {nowLocal}  
Stand (UTC): {nowUtc}

## 1) Identität & System

- Gateway: **B**
- Node: **7**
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

- `{openclawJson}`: {checkFileExists openclawJson}
- `{envDot}`: {checkFileExists envDot}
- `{envSystemd}`: {checkFileExists envSystemd}
- `{Path.Combine(baseDir, "plugins/installs.json")}`: {checkFileExists (Path.Combine(baseDir, "plugins/installs.json"))}
- `{Path.Combine(baseDir, "plugin-skills")}`: {checkDirExists (Path.Combine(baseDir, "plugin-skills"))}

## 4) Hinweis

Diese Datei wird bei jedem Lauf neu geschrieben.
Zusätzlich wird ein Laufprotokoll als `RUN-*.md` erzeugt.
"""

File.WriteAllText(istFile, istContent)

let invContent = [
    "# Artefakt-Inventar: Gateway B / Node 7"
    ""
    $"Stand: {nowLocal}"
    ""
    "## Top-Level in ~/.openclaw"
    ""
    "```text"
]

let topLevelItems = 
    try
        Directory.GetFileSystemEntries(baseDir) 
        |> Array.map (fun p -> Path.GetFileName(p))
        |> Array.toList
    with _ -> []

let invContent2 = [
    yield! invContent
    yield! topLevelItems
    "```"
    ""
    "## ~/.openclaw/.vscode"
    ""
    "```text"
]

let vscodeItems = 
    if Directory.Exists(vscodeDir) then
        try
            Directory.GetFileSystemEntries(vscodeDir) 
            |> Array.map (fun p -> 
                let info = new DirectoryInfo(p)
                $"{info.Name} ({info.Length} bytes)")
            |> Array.toList
        with _ -> ["(Fehler beim Lesen)"]
    else
        ["(nicht vorhanden)"]

let invContent3 = [
    yield! invContent2
    yield! vscodeItems
    "```"
    ""
    "## plugin-skills/"
    ""
    "```text"
]

let pluginSkillsItems = 
    let dir = Path.Combine(baseDir, "plugin-skills")
    if Directory.Exists(dir) then
        try
            Directory.GetDirectories(dir) 
            |> Array.map Path.GetFileName
            |> Array.toList
        with _ -> ["(Fehler beim Lesen)"]
    else
        ["(nicht vorhanden)"]

let invContent4 = [
    yield! invContent3
    yield! pluginSkillsItems
    "```"
    ""
    "## openclaw.json Backups"
    ""
    "```text"
]

let backupFiles = 
    try
        let pattern = Path.Combine(baseDir, "openclaw.json.bak*")
        let di = DirectoryInfo(baseDir)
        di.GetFiles("openclaw.json.bak*") 
        |> Array.map (fun f -> f.Name)
        |> Array.toList
    with _ -> []

let finalBackupLines = 
    if List.isEmpty backupFiles then
        ["(keine gefunden)"]
    else
        backupFiles

let invFinalContent = String.concat Environment.NewLine (List.append invContent4 finalBackupLines @ ["```"])

File.WriteAllText(invFile, invFinalContent)

let cfgContent = [
    "# OpenClaw Config Snapshot: Gateway B / Node 7"
    ""
    $"Stand: {nowLocal}"
    ""
    "## Schlüsselpositionen (grep)"
    ""
    "```text"
]

let keyLines = 
    if File.Exists(openclawJson) then
        try
            let content = File.ReadAllText(openclawJson)
            let lines = content.Split('\n')
            lines 
            |> Array.mapi (fun i line -> (i+1, line))
            |> Array.filter (fun (_, line) -> 
                line.Contains("\"gateway\"") || 
                line.Contains("\"session\"") || 
                line.Contains("\"dmScope\"") || 
                line.Contains("\"auth\"") || 
                line.Contains("\"secrets\"") || 
                line.Contains("\"tools\"") || 
                line.Contains("\"plugins\"") || 
                line.Contains("\"profile\"") || 
                line.Contains("\"alsoAllow\"") || 
                line.Contains("\"denyCommands\""))
            |> Array.map (fun (lineNum, line) -> $"{lineNum}: {line}")
            |> Array.toList
        with _ -> []
    else
        ["openclaw.json fehlt"]

let cfgContent2 = [
    yield! cfgContent
    yield! keyLines
    "```"
    ""
    "## Ausschnitt gateway/session/auth (ungefiltert, betriebsnah)"
    ""
    "```json"
]

let sessionSnippet = 
    if File.Exists(openclawJson) then
        try
            let lines = File.ReadAllLines(openclawJson)
            if lines.Length >= 780 then
                lines.[579..779] |> Array.toList
            else
                ["{ \"error\": \"Datei zu kurz\" }"]
        with _ -> ["{ \"error\": \"Lesefehler\" }"]
    else
        ["{ \"error\": \"openclaw.json fehlt\" }"]

let cfgFinalContent = String.concat Environment.NewLine (List.append cfgContent2 sessionSnippet @ ["```"])

File.WriteAllText(cfgFile, cfgFinalContent)

let envContent = [
    "# ENV-Status: Gateway B / Node 7"
    ""
    $"Stand: {nowLocal}"
    ""
    "## Dateien"
    ""
    "```text"
]

let envFileInfo = 
    try
        [envDot; envSystemd]
        |> List.filter File.Exists
        |> List.map (fun path -> 
            let info = new FileInfo(path)
            $"{info.Name}: {info.Length} bytes, last modified {info.LastWriteTime}")
    with _ -> []

let envContent2 = [
    yield! envContent
    yield! envFileInfo
    "```"
    ""
    "## .env (vollständig, ungefiltert)"
    ""
    "```dotenv"
]

let envDotContent = 
    if File.Exists(envDot) then
        try
            File.ReadAllLines(envDot) |> Array.toList
        with _ -> ["# Fehler beim Lesen"]
    else
        ["# .env fehlt"]

let envContent3 = [
    yield! envContent2
    yield! envDotContent
    "```"
    ""
    "## gateway.systemd.env (vollständig, ungefiltert)"
    ""
    "```dotenv"
]

let envSystemdContent = 
    if File.Exists(envSystemd) then
        try
            File.ReadAllLines(envSystemd) |> Array.toList
        with _ -> ["# Fehler beim Lesen"]
    else
        ["# gateway.systemd.env fehlt"]

let envFinalContent = String.concat Environment.NewLine (List.append envContent3 envSystemdContent @ ["```"])

File.WriteAllText(envFile, envFinalContent)

let runContent = $"""
# Laufprotokoll Gateway B / Node 7

- Zeit (lokal): {nowLocal}
- Zeit (UTC): {nowUtc}
- Script: {System.Reflection.Assembly.GetEntryAssembly().Location}

## Erzeugte Dateien

- {Path.GetFileName(istFile)}
- {Path.GetFileName(invFile)}
- {Path.GetFileName(cfgFile)}
- {Path.GetFileName(envFile)}

"""

File.WriteAllText(runFile, runContent)

printfn "OK: IST-Zustand erfasst."
printfn "Ausgabeordner: %s" outDir
printfn "Dateien:"
try
    for file in Directory.GetFiles(outDir) do
        printfn "- %s" (Path.GetFileName(file))
with _ ->
    printfn "- (konnte Verzeichnis nicht lesen)"
