// abstraction-provenance: {"artifact_sha256": "5a3833a71becc1596567c1c670a19f6c260ece44f4cfbc95c994515fa92d1fd8", "source_sha256": "d32ac11e0dc05ad59745834c2a59aec92d846417b8f7f07d0d21d66ae469c743", "target_language": "fsharp"}
// pplx-setup.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-setup.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// One-time (idempotent): make sure the Perplexity VS Code extension daemon can
// find a Chromium. The daemon uses its OWN bundled patchright, which pins a
// specific chromium revision; install exactly that revision.
open System
open System.IO
open System.Diagnostics

let homeDir = Environment.GetEnvironmentVariable("HOME")
let extensionsPath = Path.Combine(homeDir, ".vscode-remote", "extensions")
let extensionPattern = "nskha.perplexity-vscode-*"
let patchrightSubPath = Path.Combine("dist", "node_modules", "patchright")

let getLatestExtensionPath () =
    try
        let extensionDirs = Directory.GetDirectories(extensionsPath, extensionPattern)
        if extensionDirs.Length = 0 then None
        else
            let latest = extensionDirs |> Array.sort |> Array.last
            let patchrightPath = Path.Combine(latest, patchrightSubPath)
            if Directory.Exists(patchrightPath) then Some patchrightPath else None
    with
    | _ -> None

let runNodeScript script =
    let startInfo = ProcessStartInfo(
        FileName = "node",
        Arguments = $"-e \"{script}\"",
        UseShellExecute = false,
        RedirectStandardOutput = true,
        RedirectStandardError = true
    )
    
    use proc = new Process()
    proc.StartInfo <- startInfo
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd().Trim()
    proc.WaitForExit()
    
    if proc.ExitCode = 0 then Some output else None

let getExecutablePath patchrightPath =
    let script = $"const {{chromium}}=require('{patchrightPath.Replace("\\", "\\\\")}');console.log(chromium.executablePath())"
    runNodeScript script

let installChromium patchrightPath =
    let startInfo = ProcessStartInfo(
        FileName = "node",
        Arguments = $"\"{Path.Combine(patchrightPath, "cli.js")}\" install chromium",
        UseShellExecute = false
    )
    
    use proc = new Process()
    proc.StartInfo <- startInfo
    proc.Start() |> ignore
    proc.WaitForExit()

[<EntryPoint>]
let main _ =
    match getLatestExtensionPath () with
    | None ->
        printfn "[setup] extension patchright not found — is the Perplexity extension installed?"
        0
    | Some extPR ->
        match getExecutablePath extPR with
        | Some exp when File.Exists(exp) ->
            printfn $"[setup] daemon browser already present: {exp}"
            0
        | _ ->
            printfn $"[setup] installing matching chromium for the extension daemon (expected: unknown)..."
            installChromium extPR
            printfn "[setup] done."
            0
