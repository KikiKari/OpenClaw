// abstraction-provenance: {"artifact_sha256": "687c49d4c2a7a9c04a325aaac77150572ef75033fb16852c37dcce55439dfb89", "source_sha256": "8d48f51942bb1c171bbd41e0696beb0722cb4b94d6596233f54b32928b645086", "target_language": "fsharp"}
// db_maintainer.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:scripts/db_maintainer.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Database Maintainer Sub-Agent
// Automated database maintenance with 30min checks, hourly backups (3 days retention),
// band tree command execution for important/openclaw-tree.txt

open System
open System.IO
open System.Security.Cryptography
open System.Text
open System.Diagnostics
open Newtonsoft.Json

let WORKSPACE = 
    let envPath = Environment.GetEnvironmentVariable("OPENCLAW_WORKSPACE")
    if isNull envPath then Path.GetDirectoryName(Path.GetDirectoryName(System.Reflection.Assembly.GetExecutingAssembly().Location))
    else envPath |> Path.GetFullPath

let DB_DIR = WORKSPACE
let BACKUP_DIR = Path.Combine(WORKSPACE, "db", "backups")
let LOG_DIR = Path.Combine(WORKSPACE, "logs", "db-maintainer")
let IMPORTANT_DIR = Path.Combine(WORKSPACE, "important")

// Verzeichnisse erstellen
Directory.CreateDirectory(BACKUP_DIR) |> ignore
Directory.CreateDirectory(LOG_DIR) |> ignore
Directory.CreateDirectory(IMPORTANT_DIR) |> ignore

type Logger() =
    /// Einfacher Logger mit Datei-Ausgabe
    let logFile = 
        let today = DateTime.Now.ToString("yyyy-MM-dd")
        Path.Combine(LOG_DIR, sprintf "%s.log" today)
    
    member this.Log(level: string, message: string) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = sprintf "[%s] [%s] %s" timestamp level message
        printfn "%s" line
        File.AppendAllText(logFile, line + "\n")
    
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
    let retentionDays = 3  // 3 Tage Backup-Aufbewahrung
    
    member private this.LoadState(): State =
        /// Lädt letzten Check-Zustand
        if File.Exists(stateFile) then
            let json = File.ReadAllText(stateFile)
            JsonConvert.DeserializeObject<State>(json)
        else
            { last_check = None; last_backup = None; last_tree_update = None; file_hashes = Map.empty }
    
    member private this.SaveState(state: State) =
        /// Speichert aktuellen Zustand
        let json = JsonConvert.SerializeObject(state, Formatting.Indented)
        File.WriteAllText(stateFile, json)
    
    member private this.GetFileHash(filepath: string): string option =
        /// Berechnet MD5-Hash einer Datei
        try
            use stream = File.OpenRead(filepath)
            use md5 = MD5.Create()
            let hash = md5.ComputeHash(stream)
            Some(hash |> Array.map (fun b -> b.ToString("x2")) |> String.concat "")
        with
        | _ -> None
    
    member private this.PythonTreeFallback(maxDepth: int): string =
        /// Reiner Python-Fallback, falls das 'tree'-Binary fehlt (z.B. Sandbox).
        let root = DirectoryInfo(WORKSPACE)
        let lines = ResizeArray<string>()
        lines.Add(WORKSPACE)
        
        let rec walk (dirInfo: DirectoryInfo) (prefix: string) (depth: int) =
            if depth > maxDepth then () else
            try
                let entries = 
                    dirInfo.GetFileSystemInfos()
                    |> Array.sortWith (fun a b ->
                        let aIsDir = a :? DirectoryInfo
                        let bIsDir = b :? DirectoryInfo
                        match aIsDir, bIsDir with
                        | true, false -> -1
                        | false, true -> 1
                        | _, _ -> compare a.Name b.Name)
                
                for i = 0 to entries.Length - 1 do
                    let entry = entries.[i]
                    let connector = if i = entries.Length - 1 then "└── " else "├── "
                    lines.Add(prefix + connector + entry.Name)
                    if entry :? DirectoryInfo && not entry.LinkTarget.HasValue then
                        let extension = if i = entries.Length - 1 then "    " else "│   "
                        walk (entry :?> DirectoryInfo) (prefix + extension) (depth + 1)
            with
            | :? UnauthorizedAccessException -> ()
            | :? IOException -> ()
        
        walk root "" 1
        String.Join("\n", lines) + "\n"
    
    member private this.RunTreeCommand(): string option =
        /// Führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück
        try
            let startInfo = ProcessStartInfo("tree", sprintf "-a -L 8 \"%s\"" WORKSPACE)
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            startInfo.WindowStyle <- ProcessWindowStyle.Hidden
            
            use proc = Process.Start(startInfo)
            proc.WaitForExit(60000) // 60 seconds timeout
            
            if proc.ExitCode = 0 then
                logger.Info("tree -a -L 8 erfolgreich ausgeführt")
                Some(proc.StandardOutput.ReadToEnd())
            else
                let stderr = proc.StandardError.ReadToEnd().Trim()
                logger.Warn(sprintf "tree command fehlgeschlagen: %s – nutze Python-Fallback" stderr)
                Some(this.PythonTreeFallback(8))
        with
        | :? FileNotFoundException ->
            logger.Warn("tree-Binary nicht installiert – nutze Python-Fallback")
            Some(this.PythonTreeFallback(8))
        | ex ->
            logger.Error(sprintf "tree command Exception: %s" ex.Message)
            None
    
    member private this.UpdateTreeFile(treeOutput: string): bool =
        /// Schreibt tree-output in important/openclaw-tree.txt
        if String.IsNullOrEmpty(treeOutput) then
            false
        else
            let treeFile = Path.Combine(IMPORTANT_DIR, "openclaw-tree.txt")
            
            // Header mit Timestamp
            let header = 
                sprintf "# OpenClaw Workspace Tree\n# Generiert: %s\n# Befehl: tree -a -L 8 %s\n# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n" 
                    (DateTime.Now.ToString("o")) WORKSPACE
            
            try
                File.WriteAllText(treeFile, header + treeOutput)
                logger.Info(sprintf "openclaw-tree.txt aktualisiert: %s" treeFile)
                true
            with
            | ex ->
                logger.Error(sprintf "Fehler beim Schreiben von openclaw-tree.txt: %s" ex.Message)
                false
    
    member private this.ScanDocumentations(): (string * string option * DateTime) list =
        /// Scannt alle .md Dateien auf Änderungen
        let mutable docs = []
        
        let searchPatterns = ["*.md"; "**/*.md"]
        for pattern in searchPatterns do
            let files = 
                if pattern.Contains("**") then
                    let dirInfo = DirectoryInfo(WORKSPACE)
                    dirInfo.GetFiles("*.md", SearchOption.AllDirectories)
                else
                    let dirInfo = DirectoryInfo(WORKSPACE)
                    dirInfo.GetFiles("*.md", SearchOption.TopDirectoryOnly)
            
            for fileInfo in files do
                let relativePath = fileInfo.FullName.Substring(WORKSPACE.Length + 1).Replace("\\", "/")
                if not (relativePath.Contains("db/backups")) && not (relativePath.Contains("node_modules")) then
                    docs <- (relativePath, this.GetFileHash(fileInfo.FullName), fileInfo.LastWriteTime) :: docs
        
        docs
    
    member private this.CheckForChanges(): string list * Map<string, string> =
        /// Prüft auf Änderungen seit letztem Lauf
        let state = this.LoadState()
        let currentDocs = this.ScanDocumentations()
        
        let mutable changes = []
        let mutable currentHashes = Map.empty<string, string>
        
        for (path, hashOpt, _) in currentDocs do
            match hashOpt with
            | Some hash ->
                currentHashes <- currentHashes.Add(path, hash)
                
                if not (state.file_hashes.ContainsKey(path)) then
                    changes <- (sprintf "NEW: %s" path) :: changes
                elif state.file_hashes.[path] <> hash then
                    changes <- (sprintf "CHANGED: %s" path) :: changes
            | None -> ()
        
        // Prüfe auf gelöschte Dateien
        for kv in state.file_hashes do
            if not (currentHashes.ContainsKey(kv.Key)) then
                changes <- (sprintf "DELETED: %s" kv.Key) :: changes
        
        (changes, currentHashes)
    
    member private this.UpdateDatabases(): bool =
        /// Führt DB-Update-Scripts aus
        try
            let startInfo = ProcessStartInfo("python3", sprintf "\"%s\"" (Path.Combine(WORKSPACE, "scripts", "update_docs_db.py")))
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            startInfo.WindowStyle <- ProcessWindowStyle.Hidden
            
            use proc = Process.Start(startInfo)
            proc.WaitForExit(60000) // 60 seconds timeout
            
            if proc.ExitCode = 0 then
                logger.Info("docs.db aktualisiert")
                true
            else
                let stderr = proc.StandardError.ReadToEnd()
                logger.Error(sprintf "DB-Update fehlgeschlagen: %s" stderr)
                false
        with
        | ex ->
            logger.Error(sprintf "DB-Update Exception: %s" ex.Message)
            false
    
    member private this.UpdateTreeDbV2(): bool =
        /// Führt tree_indexer_v2.py aus
        try
            let startInfo = ProcessStartInfo("python3", sprintf "\"%s\"" (Path.Combine(WORKSPACE, "scripts", "tree_indexer_v2.py")))
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            startInfo.WindowStyle <- ProcessWindowStyle.Hidden
            
            use proc = Process.Start(startInfo)
            proc.WaitForExit(120000) // 120 seconds timeout
            
            if proc.ExitCode = 0 then
                logger.Info("tree.db v2 aktualisiert")
                true
            else
                let stderr = proc.StandardError.ReadToEnd()
                logger.Error(sprintf "Tree-DB v2 fehlgeschlagen: %s" stderr)
                false
        with
        | ex ->
            logger.Error(sprintf "Tree-DB v2 Exception: %s" ex.Message)
            false
    
    member private this.CreateBackup(): string =
        /// Erstellt Backup beider Datenbanken
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm")
        
        for dbName in ["docs.db"; "tree.db"] do
            let source = Path.Combine(DB_DIR, dbName)
            if File.Exists(source) then
                let backupName = sprintf "%s_%s.bak" timestamp dbName
                let backupPath = Path.Combine(BACKUP_DIR, backupName)
                File.Copy(source, backupPath, true)
                logger.Info(sprintf "Backup erstellt: %s" backupName)
        
        timestamp
    
    member private this.CleanupOldBackups() =
        /// Löscht Backups älter als 3 Tage
        let cutoff = DateTime.Now.AddDays(-float retentionDays)
        let mutable deleted = 0
        
        for dbName in ["docs.db"; "tree.db"] do
            let backupPattern = sprintf "*_%s.bak" dbName
            let backups = Directory.GetFiles(BACKUP_DIR, backupPattern)
            
            for backup in backups do
                try
                    let fileName = Path.GetFileName(backup)
                    let parts = fileName.Split('_')
                    if parts.Length >= 2 then
                        let dateStr = parts.[0]
                        let timeStr = parts.[1].Split('.').[0] // Remove .bak extension
                        let backupTime = DateTime.ParseExact(sprintf "%s_%s" dateStr timeStr, "yyyy-MM-dd_HH-mm", null)
                        
                        if backupTime < cutoff then
                            File.Delete(backup)
                            deleted <- deleted + 1
                            logger.Info(sprintf "Altes Backup gelöscht: %s" fileName)
                with
                | _ ->
                    logger.Warn(sprintf "Konnte Backup-Datum nicht parsen: %s" (Path.GetFileName(backup)))
        
        if deleted = 0 then
            logger.Info("Keine alten Backups zum Löschen")
        else
            logger.Info(sprintf "%d alte Backups gelöscht (< 3 Tage)" deleted)
    
    member this.RunCycle() =
        /// Ein kompletter Wartungszyklus
        logger.Info("============================================================")
        logger.Info("DB MAINTAINER CYCLE START")
        logger.Info("============================================================")
        
        let mutable state = this.LoadState()
        
        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.Info("Führe tree -a -L 8 aus...")
        let treeOutput = this.RunTreeCommand()
        match treeOutput with
        | Some output ->
            if this.UpdateTreeFile(output) then
                state <- { state with last_tree_update = Some(DateTime.Now.ToString("o")) }
        | None -> ()
        
        // 2. tree.db aktualisieren (intern v2)
        logger.Info("Aktualisiere tree.db v2...")
        this.UpdateTreeDbV2() |> ignore
        
        // 3. Änderungen prüfen
        logger.Info("Prüfe auf Dokumentations-Änderungen...")
        let changes, currentHashes = this.CheckForChanges()
        
        if not changes.IsEmpty then
            logger.Info(sprintf "%d Änderungen gefunden:" changes.Length)
            let changesToShow = if changes.Length > 10 then changes |> List.take 10 else changes
            for change in changesToShow do
                logger.Info(sprintf "  - %s" change)
            if changes.Length > 10 then
                logger.Info(sprintf "  ... und %d weitere" (changes.Length - 10))
            
            // 4. docs.db aktualisieren
            logger.Info("Aktualisiere docs.db...")
            if this.UpdateDatabases() then
                state <- { state with 
                            last_check = Some(DateTime.Now.ToString("o"))
                            file_hashes = currentHashes }
        else
            logger.Info("Keine Dokumentations-Änderungen gefunden")
        
        // 5. Prüfe ob Backup fällig (stündlich)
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
            
            // 6. Alte Backups aufräumen (3 Tage Retention)
            logger.Info("Räume alte Backups auf (3 Tage Retention)...")
            this.CleanupOldBackups()
        else
            logger.Info("Backup nicht nötig (letztes < 1h)")
        
        this.SaveState(state)
        
        logger.Info("============================================================")
        logger.Info("DB MAINTAINER CYCLE END")
        logger.Info("============================================================")

let main() =
    /// Hauptfunktion
    let maintainer = DatabaseMaintainer()
    
    try
        maintainer.RunCycle()
        0
    with
    | ex ->
        maintainer.logger.Error(sprintf "CRITICAL ERROR: %s" ex.Message)
        1

[<EntryPoint>]
let entryPoint argv =
    main()
