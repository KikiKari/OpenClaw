// abstraction-provenance: {"artifact_sha256": "7c24eac36cf0debc6853c25f7b7f17413fb28b1a2df411b148aecfbf96de97d0", "source_sha256": "6d4e147e945237ebfaf12074a7a6dc2a6d4af3b7c9b9331248f7400e2a23b4fc", "target_language": "fsharp"}
// sandbox-browser-setup.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-browser-setup.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics

let imageName = "openclaw-sandbox-browser:bookworm-slim"

let startInfo = ProcessStartInfo()
startInfo.FileName <- "docker"
startInfo.UseShellExecute <- false
startInfo.ArgumentList.Add("build")
startInfo.ArgumentList.Add("-t")
startInfo.ArgumentList.Add(imageName)
startInfo.ArgumentList.Add("-f")
startInfo.ArgumentList.Add("Dockerfile.sandbox-browser")
startInfo.ArgumentList.Add(".")

try
    use process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        Environment.Exit(1)
    else
        process.WaitForExit()

        if process.ExitCode <> 0 then
            Environment.Exit(process.ExitCode)

        Console.WriteLine($"Built {imageName}")
with
| :? System.ComponentModel.Win32Exception as ex ->
    Console.Error.WriteLine($"docker: {ex.Message}")
    Environment.Exit(127)
