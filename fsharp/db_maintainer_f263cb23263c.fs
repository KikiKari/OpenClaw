// abstraction-provenance: {"artifact_sha256": "85ba3d8c57ce1c6618c9e3aa06af75ec706322137cf1624c9c729d32ffcdeb40", "source_sha256": "3ee904e4ee842489bd9bef8522f5a93fc06583e6cb1c3c5243afae19a4e2ed5f", "target_language": "fsharp"}
// db_maintainer.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/db_maintainer.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Database Maintainer Sub-Agent
// Automated database maintenance with 30min checks, hourly backups (3 days retention),
// band tree command execution for important/openclaw-tree.txt

open System
open System.IO
open System.Text
open System.Security.Cryptography
open System.Diagnostics
open Newtonsoft.Json

let WORKSPACE = Path.Combine(Environment.GetEnvironmentVariable("HOME"), ".openclaw", "workspace")
let DB_DIR = Path.Combine(WORKSPACE, "db")
let BACKUP_DIR = Path.Combine(DB_DIR, "backups")
let LOG_DIR = Path.Combine(WORKSPACE, "logs", "db-maintainer")
let IMPORTANT_DIR = Path.Combine(WORKSPACE, "important")

// Create directories
Directory.CreateDirectory(BACKUP_DIR) |> ignore
Directory.CreateDirectory(LOG_DIR) |> ignore

type Logger() =
    let logFile = 
        let today = DateTime.Now.ToString("yyyy-MM-dd")
        Path.Combine(LOG_DIR, $"{today}.log")

    member this.Log(level: string, message: string) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = $"[{timestamp}] [{level}] {message}"
        printfn "%s" line
        File.AppendAllLines(logFile, [line])

    member this.Info(msg) = this.Log("INFO", msg)
    member this.Warn(msg) = this.Log("WARN", msg)
    member this.Error(msg) = this.Log("ERROR", msg)

type State = {
    last_check: string option
    last_backup: string option
    last_tree_update: string option
    file_hashes: Map<string, string>
}

type DatabaseMaintainer() =
    let logger = Logger()
    let stateFile = Path.Combine(DB_DIR, "maintainer_state.json")
    let retentionDays = 3 // 3 days backup retention

    member private this.LoadState(): State =
        if File.Exists(stateFile) then
            let json = File.ReadAllText(stateFile)
            JsonConvert.DeserializeObject<State>(json)
        else
            { last_check = None; last_backup = None; last_tree_update = None; file_hashes = Map.empty }

    member private this.SaveState(state: State) =
        let json = JsonConvert.SerializeObject(state, Formatting.Indented)
        File.WriteAllText(stateFile, json)

    member private this.GetFileHash(filepath: string): string option =
        try
            use stream = File.OpenRead(filepath)
            use md5 = MD5.Create()
            let hash = md5.ComputeHash(stream)
            Some(Convert.ToBase64String(hash))
        with
        | _ -> None

    member private this.RunTreeCommand(): string option =
        try
            let startInfo = ProcessStartInfo("tree", $"-a -L 8 {WORKSPACE}")
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            
            use process = new Process()
            process.StartInfo <- startInfo
            process.Start() |> ignore
            
            let output = process.StandardOutput.ReadToEnd()
            let error = process.StandardError.ReadToEnd()
            
            if process.WaitForExit(60000) && process.ExitCode = 0 then
                logger.Info("tree -a -L 8 erfolgreich ausgeführt")
                Some(output)
            else
                logger.Error($"tree command fehlgeschlagen: {error}")
                None
        with
        | ex -> 
            logger.Error($"tree command Exception: {ex.Message}")
            None

    member private this.UpdateTreeFile(treeOutput: string): bool =
        if String.IsNullOrEmpty(treeOutput) then
            false
        else
            let treeFile = Path.Combine(IMPORTANT_DIR, "openclaw-tree.txt")
            
            let header = $"""# OpenClaw Workspace Tree
# Generiert: {DateTime.Now:O}
# Befehl: tree -a -L 8 {WORKSPACE}
# Diese Datei wird automatisch von db-maintainer aktualisiert

"""
            
            try
                File.WriteAllText(treeFile, header + treeOutput)
                logger.Info($"openclaw-tree.txt aktualisiert: {treeFile}")
                true
            with
            | ex -> 
                logger.Error($"Fehler beim Schreiben von openclaw-tree.txt: {ex.Message}")
                false

    member private this.ScanDocumentations() =
        let docs = ResizeArray()
        
        for pattern in ["*.md"; "**/*.md"] do
            for file in Directory.GetFiles(WORKSPACE, pattern, SearchOption.AllDirectories) do
                let fileInfo = FileInfo(file)
                if fileInfo.Exists && not fileInfo.Attributes.HasFlag(FileAttributes.ReparsePoint) then
                    let relativePath = file.Replace(WORKSPACE, "").TrimStart(Path.DirectorySeparatorChar)
                    if not (relativePath.Contains("db/backups")) && not (relativePath.Contains("node_modules")) then
                        match this.GetFileHash(file) with
                        | Some hash -> 
                            docs.Add({|
                                path = relativePath
                                hash = hash
                                mtime = fileInfo.LastWriteTimeUtc.Ticks
                            |})
                        | None -> ()

        docs |> Seq.toList

    member private this.CheckForChanges() =
        let state = this.LoadState()
        let currentDocs = this.ScanDocumentations()
        
        let changes = ResizeArray()
        let currentHashes = 
            currentDocs
            |> List.map (fun doc -> doc.path, doc.hash)
            |> Map.ofList
        
        for doc in currentDocs do
            let path = doc.path
            if not (Map.containsKey path state.file_hashes) then
                changes.Add($"NEW: {path}")
            elif state.file_hashes.[path] <> doc.hash then
                changes.Add($"CHANGED: {path}")
        
        // Check for deleted files
        for oldPath in Map.keys state.file_hashes do
            if not (Map.containsKey oldPath currentHashes) then
                changes.Add($"DELETED: {oldPath}")
        
        changes |> Seq.toList, currentHashes

    member private this.UpdateDatabases(): bool =
        try
            let scriptPath = Path.Combine(WORKSPACE, "scripts", "update_docs_db.py")
            let startInfo = ProcessStartInfo("python3", scriptPath)
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            
            use process = new Process()
            process.StartInfo <- startInfo
            process.Start() |> ignore
            
            let error = process.StandardError.ReadToEnd()
            
            if process.WaitForExit(60000) && process.ExitCode = 0 then
                logger.Info("docs.db aktualisiert")
                true
            else
                logger.Error($"DB-Update fehlgeschlagen: {error}")
                false
        with
        | ex -> 
            logger.Error($"DB-Update Exception: {ex.Message}")
            false

    member private this.UpdateTreeDbV2(): bool =
        try
            let scriptPath = Path.Combine(WORKSPACE, "scripts", "tree_indexer_v2.py")
            let startInfo = ProcessStartInfo("python3", scriptPath)
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            
            use process = new Process()
            process.StartInfo <- startInfo
            process.Start() |> ignore
            
            let error = process.StandardError.ReadToEnd()
            
            if process.WaitForExit(120000) && process.ExitCode = 0 then
                logger.Info("tree.db v2 aktualisiert")
                true
            else
                logger.Error($"Tree-DB v2 fehlgeschlagen: {error}")
                false
        with
        | ex -> 
            logger.Error($"Tree-DB v2 Exception: {ex.Message}")
            false

    member private this.CreateBackup(): string =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm")
        
        for dbName in ["docs.db"; "tree.db"] do
            let source = Path.Combine(DB_DIR, dbName)
            if File.Exists(source) then
                let backupName = $"{timestamp}_{dbName}.bak"
                let backupPath = Path.Combine(BACKUP_DIR, backupName)
                File.Copy(source, backupPath, true)
                logger.Info($"Backup erstellt: {backupName}")
        
        timestamp

    member private this.CleanupOldBackups() =
        let cutoff = DateTime.Now.AddDays(-float retentionDays)
        let mutable deleted = 0
        
        for dbName in ["docs.db"; "tree.db"] do
            let backups = Directory.GetFiles(BACKUP_DIR, $"*_{dbName}.bak")
            
            for backup in backups do
                try
                    let fileName = Path.GetFileName(backup)
                    let parts = fileName.Split('_')
                    if parts.Length >= 2 then
                        let dateStr = parts.[0]
                        let timeStr = parts.[1].Split('.').[0] // Remove .bak extension
                        let backupTime = DateTime.ParseExact($"{dateStr}_{timeStr}", "yyyy-MM-dd_HH-mm", null)
                        
                        if backupTime < cutoff then
                            File.Delete(backup)
                            deleted <- deleted + 1
                            logger.Info($"Altes Backup gelöscht: {fileName}")
                with
                | _ -> logger.Warn($"Konnte Backup-Datum nicht parsen: {Path.GetFileName(backup)}")
        
        if deleted = 0 then
            logger.Info("Keine alten Backups zum Löschen")
        else
            logger.Info($"{deleted} alte Backups gelöscht (< 3 Tage)")

    member this.RunCycle() =
        logger.Info("============================================================")
        logger.Info("DB MAINTAINER CYCLE START")
        logger.Info("============================================================")
        
        let mutable state = this.LoadState()
        
        // 1. Run tree command and write to openclaw-tree.txt
        logger.Info("Führe tree -a -L 8 aus...")
        match this.RunTreeCommand() with
        | Some treeOutput ->
            if this.UpdateTreeFile(treeOutput) then
                state <- { state with last_tree_update = Some(DateTime.Now.ToString("o")) }
        | None -> ()
        
        // 2. Update tree.db (internal v2)
        logger.Info("Aktualisiere tree.db v2...")
        this.UpdateTreeDbV2() |> ignore
        
        // 3. Check for changes
        logger.Info("Prüfe auf Dokumentations-Änderungen...")
        let changes, currentHashes = this.CheckForChanges()
        
        if not changes.IsEmpty then
            logger.Info($"{changes.Length} Änderungen gefunden:")
            changes |> List.take (min 10 changes.Length) |> List.iter (fun change -> logger.Info($"  - {change}"))
            if changes.Length > 10 then
                logger.Info($"  ... und {changes.Length - 10} weitere")
            
            // 4. Update docs.db
            logger.Info("Aktualisiere docs.db...")
            if this.UpdateDatabases() then
                state <- { state with 
                            last_check = Some(DateTime.Now.ToString("o"))
                            file_hashes = currentHashes }
        else
            logger.Info("Keine Dokumentations-Änderungen gefunden")
        
        // 5. Check if backup is due (hourly)
        let doBackup = 
            match state.last_backup with
            | Some lastBackup ->
                let lastBackupTime = DateTime.Parse(lastBackup)
                DateTime.Now - lastBackupTime >= TimeSpan.FromHours(1.0)
            | None -> true
        
        if doBackup then
            logger.Info("Erstelle stündliches Backup...")
            let timestamp = this.CreateBackup()
            state <- { state with last_backup = Some(DateTime.Now.ToString("o")) }
            
            // 6. Clean up old backups (3 days retention)
            logger.Info("Räume alte Backups auf (3 Tage Retention)...")
            this.CleanupOldBackups()
        else
            logger.Info("Backup nicht nötig (letztes < 1h)")
        
        this.SaveState(state)
        
        logger.Info("============================================================")
        logger.Info("DB MAINTAINER CYCLE END")
        logger.Info("============================================================")

let main() =
    let maintainer = DatabaseMaintainer()
    
    try
        maintainer.RunCycle()
    with
    | ex -> 
        maintainer.logger.Error($"CRITICAL ERROR: {ex.Message}")
        Environment.Exit(1)

[<EntryPoint>]
let entryPoint argv =
    main()
    0
