// abstraction-provenance: {"artifact_sha256": "c73d39c170844d3ff594caf461eb376bd50361f7a03abf12ae82311f34c1e57c", "source_sha256": "5aa602a80e57cbc63f54485d4cd66e205c54bd9f32bc03434218ff9bd388b3ab", "target_language": "fsharp"}
// collect_compare_bundle.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/collect_compare_bundle.sh
// auch in: OpenClaw@gateway2:scripts/collect_compare_bundle.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Text

let root = "/home/openclaw/.openclaw"
let outDir = Path.Combine(root, "workspace/vscode/compare")
let transferDir = Path.Combine(outDir, "transfer")
let mdFile = Path.Combine(outDir, "local-gateway-config.md")
let treeFile = Path.Combine(outDir, "tree.txt")
let backupFile = "/home/openclaw/openclaw-backup.tar.gz"

let nowLocal = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss zzz")
let nowUtc = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
let host = 
    try
        Dns.GetHostName()
    with _ ->
        "unknown"

let openclawJson = Path.Combine(root, "openclaw.json")
let execApprovalsJson = Path.Combine(root, "exec-approvals.json")
let gatewaySystemdEnv = Path.Combine(root, "gateway.systemd.env")
let dotEnv = Path.Combine(root, ".env")
let configDir = Path.Combine(root, ".config")
let agentsDir = Path.Combine(root, "agents")

let ensureDirectory dir =
    if not (Directory.Exists(dir)) then
        Directory.CreateDirectory(dir) |> ignore

ensureDirectory outDir
ensureDirectory transferDir

let runCommand cmd args =
    let startInfo = ProcessStartInfo(
        FileName = cmd,
        Arguments = args,
        RedirectStandardOutput = true,
        UseShellExecute = false
    )
    use proc = new Process(StartInfo = startInfo)
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd()
    proc.WaitForExit()
    output

let appendFileVerbatim (writer: StreamWriter) label path lang =
    writer.WriteLine()
    writer.WriteLine($"## {label}")
    writer.WriteLine()
    writer.WriteLine($"Pfad: `{path}`")
    writer.WriteLine()
    writer.WriteLine($"```{lang}")
    if File.Exists(path) then
        use reader = new StreamReader(path)
        writer.Write(reader.ReadToEnd())
    else
        writer.WriteLine($"[FEHLT] {path}")
    writer.WriteLine()
    writer.WriteLine("```")

let appendEnvVerbatim (writer: StreamWriter) =
    writer.WriteLine()
    writer.WriteLine("## Umgebungsvariablen (env)")
    writer.WriteLine()
    writer.WriteLine("```text")
    Environment.GetEnvironmentVariables()
    |> Seq.cast<System.Collections.DictionaryEntry>
    |> Seq.iter (fun entry -> writer.WriteLine($"{entry.Key}={entry.Value}"))
    writer.WriteLine("```")

let appendDirFilesVerbatim (writer: StreamWriter) section dir =
    writer.WriteLine()
    writer.WriteLine($"## {section}")
    writer.WriteLine()
    if not (Directory.Exists(dir)) then
        writer.WriteLine($"[FEHLT] {dir}")
        ()
    else
        writer.WriteLine($"Basisverzeichnis: `{dir}`")
        let files = Directory.GetFiles(dir, "*", SearchOption.AllDirectories)
                    |> Array.sort
        for file in files do
            writer.WriteLine()
            writer.WriteLine($"### Datei: `{file}`")
            writer.WriteLine()
            writer.WriteLine("```text")
            if File.Exists(file) then
                use reader = new StreamReader(file)
                writer.Write(reader.ReadToEnd())
            writer.WriteLine()
            writer.WriteLine("```")

use writer = new StreamWriter(mdFile, false, Encoding.UTF8)
writer.WriteLine("# Lokaler Gateway-Konfigurationsstand")
writer.WriteLine()
writer.WriteLine($"Generiert: {nowLocal}")
writer.WriteLine($"UTC: {nowUtc}")
writer.WriteLine($"Host: {host}")
writer.WriteLine()
writer.WriteLine("Diese Datei enthaelt den lokalen Stand mit unveraenderten Inhalten.")

appendFileVerbatim writer "openclaw.json" openclawJson "json"
appendFileVerbatim writer "exec-approvals.json" execApprovalsJson "json"
appendFileVerbatim writer "gateway.systemd.env" gatewaySystemdEnv "dotenv"
appendFileVerbatim writer ".env" dotEnv "dotenv"
appendEnvVerbatim writer
appendDirFilesVerbatim writer ".config (alle Dateien rekursiv)" configDir
appendDirFilesVerbatim writer "agents (alle Dateien rekursiv)" agentsDir

try
    let treeOutput = runCommand "tree" $"-a -L 6 \"{root}\""
    File.WriteAllText(treeFile, treeOutput)
with _ ->
    Console.Error.WriteLine("Warnung: 'tree' konnte nicht ausgeführt werden.")

// Backup erstellen
let backupProcess = ProcessStartInfo(
    FileName = "openclaw",
    Arguments = $"backup create --output \"{backupFile}\" --verify",
    UseShellExecute = false
)
use backupProc = Process.Start(backupProcess)
backupProc.WaitForExit()

if backupProc.ExitCode <> 0 then
    failwith "Backup-Prozess fehlgeschlagen"

File.Copy(backupFile, Path.Combine(outDir, Path.GetFileName(backupFile)), true)

Console.WriteLine("OK")
Console.WriteLine("Erzeugt:")
Console.WriteLine($"- {mdFile}")
Console.WriteLine($"- {treeFile}")
Console.WriteLine($"- {backupFile}")
Console.WriteLine($"- {transferDir} (leer)")
