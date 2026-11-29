// abstraction-provenance: {"artifact_sha256": "16a36954c8d4623edb1ae3bf1d013e56b9e3d8510eac016a17a34ce921fa6d40", "source_sha256": "1b01ca0f5943b16d3905faf557953600ee54f15ecf1dc18c1461585eba94d376", "target_language": "fsharp"}
// abstractions-manager-cron.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Collections.Generic

let private envFile = "/home/openclaw/.openclaw/.env"
let private lockFile = "/home/openclaw/.openclaw/locks/abstractions-manager.lock"
let private pythonScript = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py"

// Set PATH
Environment.SetEnvironmentVariable("PATH", "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin")

// Load environment variables from file
if File.Exists(envFile) then
    for line in File.ReadLines(envFile) do
        if not (line.Trim().StartsWith("#")) && line.Contains("=") then
            let parts = line.Split('=', 2)
            if parts.Length = 2 then
                Environment.SetEnvironmentVariable(parts.[0].Trim(), parts.[1].Trim())

// Ensure OPENROUTER_API_KEY is set
match Environment.GetEnvironmentVariable("OPENROUTER_API_KEY") with
| null | "" -> 
    Console.Error.WriteLine("OPENROUTER_API_KEY fehlt")
    exit 1
| _ -> ()

// Set GITHUB_TOKEN from alternatives
let ghToken = 
    Environment.GetEnvironmentVariable("GITHUB_TOKEN") |> function
    | null | "" -> 
        Environment.GetEnvironmentVariable("GH_TOKEN") |> function
        | null | "" -> Environment.GetEnvironmentVariable("GH_ACCESS_TOKEN")
        | token -> token
    | token -> token

if not (String.IsNullOrEmpty(ghToken)) then
    Environment.SetEnvironmentVariable("GITHUB_TOKEN", ghToken)

// Try to acquire lock and execute Python script
try
    use fileStream = new FileStream(lockFile, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None)
    use process = new Process()
    
    process.StartInfo <- ProcessStartInfo(
        FileName = "/usr/bin/python3",
        Arguments = pythonScript + " " + (Array.skip 1 Environment.GetCommandLineArgs() |> String.concat " "),
        UseShellExecute = false
    )
    
    process.Start() |> ignore
    process.WaitForExit()
    exit process.ExitCode
    
with
| :? IOException -> 
    // Lock file is already locked by another process
    exit 0
| ex -> 
    Console.Error.WriteLine($"Error: {ex.Message}")
    exit 1
