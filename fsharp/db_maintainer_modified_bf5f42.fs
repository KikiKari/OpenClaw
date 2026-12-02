// abstraction-provenance: {"artifact_sha256": "8cd60d6c18528cc9ee54d0ba8da71bb8ef52f5d7dbc8286ceed7d248aeed0ebe", "source_sha256": "bf5f42b163736e39ac6cc25962a1fa20d11c1e128ce31df62325be06a905b8bb", "target_language": "fsharp"}
// db_maintainer_modified.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_modified.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

module DbMaintainerModified

open System
open System.IO
open System.Diagnostics
open System.Security.Cryptography
open System.Text.Json
open System.Text.Json.Nodes

// Aktualisierter Workspace-Pfad für die aktuelle Sandbox-Umgebung
let WORKSPACE = "/workspace"
let DB_DIR = Path.Combine(WORKSPACE, "db")
let BACKUP_DIR = Path.Combine(DB_DIR, "backups")
let LOG_DIR = Path.Combine(WORKSPACE, "logs", "db-maintainer")
let IMPORTANT_DIR = Path.Combine(WORKSPACE, "important")

// Verzeichnisse erstellen
Directory.CreateDirectory(BACKUP_DIR) |> ignore
Directory.CreateDirectory(LOG_DIR) |> ignore


type Logger() =
    // Einfacher Logger mit Datei-Ausgabe
    let today = DateTime.Now.ToString("yyyy-MM-dd")
    let logFile = Path.Combine(LOG_DIR, today + ".log")

    member _.LogFile = logFile

    member this.Log(level: string, message: string) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = sprintf "[%s] [%s] %s" timestamp level message
        printfn "%s" line
        File.AppendAllText(logFile, line + "\n")

    member this.Info(msg: string) = this.Log("INFO", msg)
    member this.Warn(msg: string) = this.Log("WARN", msg)
    member this.Error(msg: string) = this.Log("ERROR", msg)


type DatabaseMaintainer() =
    let logger = Logger()
    let stateFile = Path.Combine(DB_DIR, "maintainer_state.json")
    let retentionDays = 3 // 3 Tage Backup-Aufbewahrung

    member _.Logger = logger
    member _.StateFile = stateFile
    member _.RetentionDays = retentionDays

    static member DefaultState() : JsonObject =
        let o = JsonObject()
        o.Add("last_check", (null: JsonNode))
        o.Add("last_backup", (null: JsonNode))
        o.Add("last_tree_update", (null: JsonNode))
        o.Add("file_hashes", JsonObject())
        o

    // Lädt letzten Check-Zustand
    member _.LoadState() : JsonObject =
        if File.Exists(stateFile) then
            let text = File.ReadAllText(stateFile)
            match JsonNode.Parse(text) with
            | :? JsonObject as o -> o
            | _ -> DatabaseMaintainer.DefaultState()
        else
            DatabaseMaintainer.DefaultState()

    // Speichert aktuellen Zustand
    member _.SaveState(state: JsonObject) =
        let options = JsonSerializerOptions(WriteIndented = true)
        File.WriteAllText(stateFile, state.ToJsonString(options))

    // Berechnet MD5-Hash einer Datei
    member _.GetFileHash(filepath: string) : string option =
        try
            use md5 = MD5.Create()
            let bytes = File.ReadAllBytes(filepath)
            let hash = md5.ComputeHash(bytes)
            Some(Convert.ToHexString(hash).ToLowerInvariant())
        with _ ->
            None

    // Führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück
    member _.RunTreeCommand() : string option =
        try
            let psi = ProcessStartInfo()
            psi.FileName <- "tree"
            psi.ArgumentList.Add("-a")
            psi.ArgumentList.Add("-L")
            psi.ArgumentList.Add("8")
            psi.ArgumentList.Add(WORKSPACE)
            psi.RedirectStandardOutput <- true
            psi.RedirectStandardError <- true
            psi.UseShellExecute <- false

            use proc = new Process()
            proc.StartInfo <- psi
            proc.Start() |> ignore

            let stdoutTask = proc.StandardOutput.ReadToEndAsync()
            let stderrTask = proc.StandardError.ReadToEndAsync()

            if proc.WaitForExit(60000) then
                let stdout = stdoutTask.Result
                let stderr = stderrTask.Result
                if proc.ExitCode = 0 then
                    logger.Info("tree -a -L 8 erfolgreich ausgeführt")
                    Some stdout
                else
                    logger.Error(sprintf "tree command fehlgeschlagen: %s" stderr)
                    None
            else
                try proc.Kill() with _ -> ()
                logger.Error("tree command timeout")
                None
        with e ->
            logger.Error(e.Message)
            None
