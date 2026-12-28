// abstraction-provenance: {"artifact_sha256": "ed0acf70259e19e42b1be325a65819c949bb4ef49b53f4c5c58e2d14884ded44", "source_sha256": "55a6b11a1c41001ab69518efe2fe586d5484853fb23644218e5c4780faa3abce", "target_language": "fsharp"}
// lint.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/Swabble/scripts/lint.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics

[<EntryPoint>]
let main argv =
    let scriptDir = Directory.GetParent(__SOURCE_FILE__)
    match scriptDir with
    | Some dir ->
        let rootPath = Path.Combine(dir.Parent.FullName, "..")
        let configPath = Path.Combine(rootPath, ".swiftlint.yml")
        let swiftlintPath = "swiftlint"
        
        if not (File.Exists swiftlintPath) then
            printfn "swiftlint not installed"
            Environment.Exit 1
        
        let configExists = File.Exists configPath
        if not configExists then
            printfn "Config file not found: %s" configPath
            Environment.Exit 1
        
        let processStartInfo = new ProcessStartInfo()
        processStartInfo.FileName <- swiftlintPath
        processStartInfo.Arguments <- $"--config \"{configPath}\""
        processStartInfo.UseShellExecute <- false
        processStartInfo.RedirectStandardOutput <- true
        processStartInfo.RedirectStandardError <- true
        
        let process = Process.Start(processStartInfo)
        process.WaitForExit()
        
        if process.ExitCode <> 0 then
            printfn "SwiftLint exited with code %d" process.ExitCode
            Environment.Exit process.ExitCode
        
        0
    | None ->
        printfn "Could not determine script directory"
        Environment.Exit 1
