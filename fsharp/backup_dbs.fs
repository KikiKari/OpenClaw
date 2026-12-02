// abstraction-provenance: {"artifact_sha256": "45a311eb651bb15c2fa288ea6a8d2e7e0c650fda65c73193851ad77012ccc0d2", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "fsharp"}
// backup_dbs.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// Backup docs.db and tree.db with timestamp into /workspace/db/backups
open System
open System.IO

let workspace = 
    match Environment.GetEnvironmentVariable("OPENCLAW_WORKSPACE") with
    | null -> "/workspace"
    | path -> path

let backupDir = Path.Combine(workspace, "db", "backups")

// Ensure backupDir exists
Directory.CreateDirectory(backupDir) |> ignore

let timestamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm")

for dbName in ["docs.db"; "tree.db"] do
    let src = Path.Combine(workspace, dbName)
    if File.Exists(src) then
        let dest = Path.Combine(backupDir, sprintf "%s_%s.bak" timestamp dbName)
        File.Copy(src, dest, true)
        printfn "Backup created: %s" dest
    else
        printfn "Source db not found: %s" src
