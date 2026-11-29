// abstraction-provenance: {"artifact_sha256": "9a640025ba0a2a1584e40a92ffec03f2ce7fed198cc1e766b99ccd9747b30e49", "source_sha256": "a77f5c2629fe7fafac268cfbf2f0b3e77a194322aee8f9c06967eb6c33db043e", "target_language": "fsharp"}
// openclaw-maintenance.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway2:scripts/openclaw-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics

let runCommand (cmd: string) (args: string[]) =
    let startInfo = ProcessStartInfo(cmd, args |> String.concat " ")
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    use proc = new Process()
    proc.StartInfo <- startInfo
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd()
    let error = proc.StandardError.ReadToEnd()
    proc.WaitForExit()
    if proc.ExitCode <> 0 then
        failwith $"Command failed: %s{cmd} %s{String.concat " " args}\n%s{error}"
    output

[<EntryPoint>]
let main _ =
    let openClawBin = 
        match Environment.GetEnvironmentVariable("OPENCLAW_BIN") with
        | null | "" -> Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData) + "/bin/openclaw"
        | path -> path

    if not (System.IO.File.Exists(openClawBin)) then
        eprintfn "ERROR: OpenClaw binary not found: %s" openClawBin
        exit 1

    printfn "Using OpenClaw: %s" (runCommand openClawBin [| "--version" |])

    // === 1. Service-/Config-Drift ===
    runCommand openClawBin [| "doctor" |] |> ignore

    // === 2. Plugin-Stage (Registry refresh only; updates are explicit/manual) ===
    runCommand openClawBin [| "plugins"; "registry"; "--refresh" |] |> ignore
    match Environment.GetEnvironmentVariable("RUN_PLUGIN_UPDATE") with
    | "1" -> runCommand openClawBin [| "plugins"; "update"; "--all" |] |> ignore
    | _ -> printfn "Skipping plugin update. Run with RUN_PLUGIN_UPDATE=1 to enable."

    // === 3. Tasks ===
    runCommand openClawBin [| "tasks"; "maintenance"; "--apply" |] |> ignore

    // === 4. Sessions – alle Agents auf einmal ===
    runCommand openClawBin [| "sessions"; "cleanup"; "--enforce"; "--all-agents" |] |> ignore

    // === 5. Memory – status/index decken alle Agents ab ===
    runCommand openClawBin [| "memory"; "status"; "--deep"; "--fix" |] |> ignore
    runCommand openClawBin [| "memory"; "index"; "--force" |] |> ignore

    // === 6. Memory promote – MUSS pro Agent ===
    for agent in ["main"; "knecht"; "docs"; "ops-hub"; "cron"] do
        runCommand openClawBin [| "memory"; "promote"; "--apply"; "--agent"; agent |] |> ignore

    // === 7. Secrets ===
    runCommand openClawBin [| "secrets"; "reload" |] |> ignore

    0
