// abstraction-provenance: {"artifact_sha256": "442a4c6c97ef880d32473c25a3e83f5c1e9f09668470fa69b652bda60c18352e", "source_sha256": "ee91c6d59c97c113be329cbf6d85d5b60f185a132a531636ae9e2b7b5200119a", "target_language": "fsharp"}
// sandbox-setup.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-setup.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

openclaw-sandbox.fs

open System
open System.Diagnostics
open System.IO

let imageName = "openclaw-sandbox:bookworm-slim"

let buildDockerImage () =
    let dockerfilePath = "Dockerfile.sandbox"
    let currentDir = Directory.GetCurrentDirectory()
    let dockerfilePath = Path.Combine(currentDir, dockerfilePath)

    if not (File.Exists dockerfilePath) then
        failwith $"Dockerfile not found at {dockerfilePath}"

    let buildArgs = sprintf "-t \"%s\" -f %s ." imageName dockerfilePath
    let process = Process.Start("docker", buildArgs)
    process.WaitForExit()

    if process.ExitCode <> 0 then
        failwith "Docker build failed"

    printfn $"Built {imageName}"

[<EntryPoint>]
let main argv =
    buildDockerImage()
    0
