// abstraction-provenance: {"artifact_sha256": "9d174167af5ed930e1f6ceec8ededef1db7670a9621694d95d31976f54636106", "source_sha256": "e51b94641336291974fe14bf4bb7299a75ec7dcce49e1d413282c8043e9f09f1", "target_language": "fsharp"}
// openclaw-audit.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-audit.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-audit.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// OpenClaw read-only audit/diagnostic sweep
// Output: openclaw-audit-YYYY-MM-DD.log im selben Verzeichnis wie dieses Script

open System
open System.Diagnostics
open System.IO
open System.Text

let getDateStamp() = DateTime.Now.ToString("yyyy-MM-dd")
let getIsoDateTime() = DateTime.Now.ToString("yyyy-MM-ddTHH:mm:sszzz")

let getScriptDirectory() =
    Path.GetDirectoryName(System.Reflection.Assembly.GetExecutingAssembly().Location)

let runCommand (cmd: string) (args: string) =
    let startInfo = ProcessStartInfo(
        FileName = cmd,
        Arguments = args,
        UseShellExecute = false,
        RedirectStandardOutput = true,
        RedirectStandardError = true,
        CreateNoWindow = true
    )
    
    use proc = new Process()
    proc.StartInfo <- startInfo
    let output = StringBuilder()
    
    proc.OutputDataReceived.Add(fun e -> 
        if not(String.IsNullOrEmpty(e.Data)) then
            ignore <| output.AppendLine(e.Data)
    )
    
    proc.ErrorDataReceived.Add(fun e -> 
        if not(String.IsNullOrEmpty(e.Data)) then
            ignore <| output.AppendLine(e.Data)
    )
    
    proc.Start() |> ignore
    proc.BeginOutputReadLine()
    proc.BeginErrorReadLine()
    proc.WaitForExit()
    
    (proc.ExitCode, output.ToString())

let appendToFile (file: string) (content: string) =
    File.AppendAllText(file, content + Environment.NewLine)

let runCmd (outFile: string) (title: string) (cmd: string) (args: string) =
    let header = $"""
----------------------------------------------------------------
### {title}
### $ {cmd} {args}
### {getIsoDateTime()}
----------------------------------------------------------------"""

    appendToFile outFile ""
    appendToFile outFile header
    
    let (exitCode, output) = runCommand cmd args
    appendToFile outFile output
    appendToFile outFile $"[exit: {exitCode}]"

[<EntryPoint>]
let main _ =
    let scriptDir = getScriptDirectory()
    let dateStamp = getDateStamp()
    let outFile = Path.Combine(scriptDir, $"openclaw-audit-{dateStamp}.log")
    
    // Write header
    let header = $"""
================================================================
OpenClaw audit run
Started:  {getIsoDateTime()}
Host:     {Environment.MachineName}
User:     {Environment.UserName}
Version:  {(let (_, version) = runCommand "openclaw" "--version" in version.Trim())}
Output:   {outFile}
================================================================"""
    
    File.WriteAllText(outFile, header + Environment.NewLine)
    
    // Run all commands
    let oc = "openclaw"
    let ocArgs = "--no-color"
    
    [
        ("tasks audit --severity error", $"{ocArgs} tasks audit --severity error")
        ("secrets audit", $"{ocArgs} secrets audit")
        ("security audit", $"{ocArgs} security audit")
        ("plugins doctor", $"{ocArgs} plugins doctor")
        ("plugins deps", $"{ocArgs} plugins deps")
        ("plugins registry", $"{ocArgs} plugins registry")
        ("skills check", $"{ocArgs} skills check")
        ("hooks check", $"{ocArgs} hooks check")
        ("gateway status --deep", $"{ocArgs} gateway status --deep")
        ("channels status --probe", $"{ocArgs} channels status --probe")
        ("memory status --deep", $"{ocArgs} memory status --deep")
        ("sessions --all-agents", $"{ocArgs} sessions --all-agents")
        ("tasks list", $"{ocArgs} tasks list")
        ("cron list", $"{ocArgs} cron list")
    ] |> List.iter (fun (title, args) -> runCmd outFile title oc args)
    
    // Write footer
    let footer = $"""
================================================================
Audit complete: {getIsoDateTime()}
================================================================"""
    
    appendToFile outFile ""
    appendToFile outFile footer
    
    printfn $"Audit complete. Output: {outFile}"
    0
