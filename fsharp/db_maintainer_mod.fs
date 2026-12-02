// abstraction-provenance: {"artifact_sha256": "78ae93f4ac71feeddc8fc0350afc35dc05d87189a7f68ec04fa7a09a455a44d3", "source_sha256": "a31945a81504b911c77559a9bed77b74bf3d3be4f62892c7c85a3398598ddd53", "target_language": "fsharp"}
// db_maintainer_mod.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_mod.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO

let workspace = "/workspace"
let dbDir = Path.Combine(workspace, "db")
let backupDir = Path.Combine(dbDir, "backups")
let logDir = Path.Combine(workspace, "logs", "db-maintainer")
let importantDir = Path.Combine(workspace, "important")

// Verzeichnisse erstellen
Directory.CreateDirectory(backupDir) |> ignore
Directory.CreateDirectory(logDir) |> ignore

type Logger() =
    let today = DateTime.Now.ToString("yyyy-MM-dd")
    let logFile = Path.Combine(logDir, today + ".log")

    member this.Log(level: string, message: string) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = sprintf "[%s] [%s] %s" timestamp level message
        printfn "%s" line
        File.AppendAllText(logFile, line + "\n")
