// abstraction-provenance: {"artifact_sha256": "c8f6a90af2ad797d80131da1757c08d9676195d729ec019fbd1bda73e3efea45", "source_sha256": "76a9327ec4d8b7b9abcabfcbbbf89350cb4a3a4fdc0c949a0b343fe059dc87a8", "target_language": "fsharp"}
// abstractions-manager.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway2:scripts/abstractions-manager.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// This script is a wrapper that executes the abstractions manager cron script
// with the provided arguments.

open System
open System.Diagnostics

let execCommandLine (cmd: string) (args: string[]) =
    let startInfo = ProcessStartInfo(cmd, args |> String.concat " ")
    startInfo.UseShellExecute <- false
    let process = Process.Start(startInfo)
    process.WaitForExit()
    process.ExitCode

[<EntryPoint>]
let main argv =
    let scriptPath = "/home/openclaw/.openclaw/scripts/abstractions-manager-cron.sh"
    let exitCode = execCommandLine scriptPath argv
    exitCode
