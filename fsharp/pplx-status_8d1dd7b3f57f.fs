// abstraction-provenance: {"artifact_sha256": "a156d54f5c0cc83beeefbffbeef2bb0183a607e587b30a8a0153c0ba75bf0670", "source_sha256": "0d861748edb257fc44db6425a576fa977cd0d18c0ffb8eefa390f0b87a3116c8", "target_language": "fsharp"}
// pplx-status.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-status.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Quick status of the codespace Perplexity daemon session.
open System
open System.IO
open System.Text.Json
open System.Diagnostics

let getConfigDir () =
    match Environment.GetEnvironmentVariable "PERPLEXITY_CONFIG_DIR" with
    | null -> Path.Combine(Environment.GetEnvironmentVariable "HOME", ".perplexity-mcp")
    | dir -> dir

let getProfile () =
    match Environment.GetEnvironmentVariable "PERPLEXITY_PROFILE" with
    | null -> "codespace"
    | profile -> profile

let configDir = getConfigDir ()
let profile = getProfile ()
let statFile = Path.Combine(configDir, "profiles", profile, "daemon-status.json")

if File.Exists(statFile) then
    try
        let jsonContent = File.ReadAllText(statFile)
        use document = JsonDocument.Parse(jsonContent)
        use stream = Console.OpenStandardOutput()
        let options = JsonSerializerOptions(WriteIndented = true)
        JsonSerializer.Serialize(document.RootElement, options).ToCharArray()
        |> Array.iter (fun c -> stream.WriteByte(byte c))
        stream.WriteByte(byte '\n')
    with
    | ex -> Console.WriteLine($"Error parsing JSON: {ex.Message}")
else
    Console.WriteLine($"no daemon-status.json at {statFile}")

Console.WriteLine("--- recent auth lines ---")

let logFile = Path.Combine(configDir, "daemon.log")
if File.Exists(logFile) then
    try
        let process = new Process()
        process.StartInfo.FileName <- "grep"
        process.StartInfo.Arguments <- "-iE 'Authenticated as user|Account tier|Injected .* cookies|Reinit requested|not-logged-in' " + logFile
        process.StartInfo.UseShellExecute <- false
        process.StartInfo.RedirectStandardOutput <- true
        process.Start() |> ignore

        let output = process.StandardOutput.ReadToEnd()
        process.WaitForExit()

        // Take last 6 lines
        let lines = output.Split('\n') |> Array.filter (fun line -> not (String.IsNullOrEmpty(line)))
        let recentLines = 
            if lines.Length <= 6 then lines
            else lines.[lines.Length - 6..]
        
        recentLines |> Array.iter Console.WriteLine
    with
    | _ -> () // Ignore errors like grep not found
