// abstraction-provenance: {"artifact_sha256": "f31430b21192e74ac72243ee6e3f989afa15a8301f38419e611bfaea7156c37f", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "fsharp"}
// db_maintainer.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:db_maintainer.py
// auch in: OpenClaw@gateway2:db_maintainer_custom.py
// auch in: OpenClaw@gateway2:db-maintainer.py
// auch in: OpenClaw@gateway2:tmp/db_maintainer.py
// auch in: 2 weiteren Fundstellen
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module DbMaintainer

open System
open System.IO
open System.Security.Cryptography
open System.Text
open System.Diagnostics

/// <summary>
/// Database Maintainer Sub-Agent
/// Automated database maintenance with 30min checks, hourly backups (3 days retention),
/// band tree command execution for important/openclaw-tree.txt
/// </summary>

let WORKSPACE = Path.Combine("/", "workspace")
let DB_DIR = Path.Combine(WORKSPACE, "db")
let BACKUP_DIR = Path.Combine(DB_DIR, "backups")
let LOG_DIR = Path.Combine(WORKSPACE, "logs", "db-maintainer")
let IMPORTANT_DIR = Path.Combine(WORKSPACE, "important")

// Verzeichnisse erstellen
Directory.CreateDirectory(BACKUP_DIR) |> ignore
Directory.CreateDirectory(LOG_DIR) |> ignore

type Logger() =
    /// Einfacher Logger mit Datei-Ausgabe
    let logFile = 
        let today = DateTime.Now.ToString("yyyy-MM-dd")
        Path.Combine(LOG_DIR, sprintf "%s.log" today)
    
    member this.Log(level: string, message: string) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = sprintf "[%s] [%s] %s" timestamp level message
        printfn "%s" line
        use writer = new StreamWriter(logFile, true)
        writer.WriteLine(line)
    
    member this.Info(msg) = this.Log("INFO", msg)
    member this.Warn(msg) = this.Log("WARN", msg)
    member this.Error(msg) = this.Log("ERROR", msg)

type DatabaseMaintainer() =
    let logger = Logger()
    let stateFile = Path.Combine(DB_DIR, "maintainer_state.json")
    let retentionDays = 3  // 3 Tage Backup-Aufbewahrung
    
    member private this.LoadState() =
        /// Lädt letzten Check-Zustand
        if File.Exists(stateFile) then
            let json = File.ReadAllText(stateFile)
            Newtonsoft.Json.JsonConvert.DeserializeObject<obj>(json) :?> System.Collections.Generic.Dictionary<string, obj>
        else
            let dict = new System.Collections.Generic.Dictionary<string, obj>()
            dict.Add("last_check", null)
            dict.Add("last_backup", null)
            dict.Add("last_tree_update", null)
            dict.Add("file_hashes", new System.Collections.Generic.Dictionary<string, string>())
            dict
    
    member private this.SaveState(state: System.Collections.Generic.Dictionary<string, obj>) =
        /// Speichert aktuellen Zustand
        let json = Newtonsoft.Json.JsonConvert.SerializeObject(state, Newtonsoft.Json.Formatting.Indented)
        File.WriteAllText(stateFile, json)
    
    member private this.GetFileHash(filepath: string) =
        /// Berechnet MD5-Hash einer Datei
        try
            use stream = File.OpenRead(filepath)
            use md5 = MD5.Create()
            let hash = md5.ComputeHash(stream)
            BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant()
        with
        | _ -> null
    
    member private this.RunTreeCommand() =
        /// Führt tree -a -L 6 auf workspace aus und gibt Ergebnis zurück
        try
            let startInfo = ProcessStartInfo("tree", Arguments = sprintf "-a -L 6 %s" WORKSPACE, RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false)
            use proc = new Process(StartInfo = startInfo)
            proc.Start() |> ignore
            let outputTask = proc.StandardOutput.ReadToEndAsync()
            let errorTask = proc.StandardError.ReadToEndAsync()
            let finished = proc.WaitForExit(60000)
            if not finished then
                proc.Kill()
                logger.Error("tree command timed out")
                None
            elif proc.ExitCode = 0 then
                logger.Info("tree -a -L 6 erfolgreich ausgeführt")
                Some(outputTask.Result)
            else
                logger.Error(sprintf "tree command fehlgeschlagen: %s" errorTask.Result)
                None
        with
        | ex -> 
            logger.Error(sprintf "tree command Exception: %s" ex.Message)
            None
    
    member private this.UpdateTreeFile(treeOutput: string) =
        /// Schreibt tree-output in important/openclaw-tree.txt
        if String.IsNullOrEmpty(treeOutput) then
            false
        else
            let treeFile = Path.Combine(IMPORTANT_DIR, "openclaw-tree.txt")
            
            // Header mit Timestamp
            let header = 
                sprintf "# OpenClaw Workspace Tree\n# Generiert: %s\n# Befehl: tree -a -L 6 %s\n# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n" 
                    (DateTime.Now.ToString("o")) WORKSPACE
            
            try
                File.WriteAllText(treeFile, header + treeOutput)
                logger.Info(sprintf "openclaw-tree.txt aktualisiert: %s" treeFile)
                true
            with
            | ex -> 
                logger.Error(sprintf "Fehler beim Schreiben von openclaw-tree.txt: %s" ex.Message)
                false
    
    member private this.ScanDocumentations() =
        /// Scannt alle .md Dateien auf Änderungen
        let docs = ResizeArray<obj>()
        
        let searchPatterns = [| "*.md"; "**/*.md" |]
        for pattern in searchPatterns do
            let files = Directory.GetFiles(WORKSPACE, pattern, SearchOption.AllDirectories)
            for file in files do
                let fileInfo = FileInfo(file)
                if fileInfo.Exists && not fileInfo.Attributes.HasFlag(FileAttributes.ReparsePoint) then
                    let relativePath = file.Replace(WORKSPACE, "").TrimStart('/', '\\')
                    if not (relativePath.Contains("db/backups")) && not (relativePath.Contains("node_modules")) then
                        let docDict = new System.Collections.Generic.Dictionary<string, obj>()
                        docDict.Add("path", relativePath)
                        docDict.Add("hash", this.GetFileHash(file) :> obj)
                        docDict.Add("mtime", fileInfo.LastWriteTimeUtc.ToFileTimeUtc() :> obj)
                        docs.Add(docDict)
        docs
    
    member private this.CheckForChanges() =
        /// Prüft auf Änderungen seit letztem Lauf
        let state = this.LoadState()
        let currentDocs = this.ScanDocumentations()
        
        let changes = ResizeArray<string>()
        let currentHashes = new System.Collections.Generic.Dictionary<string, string>()
        
        for doc in currentDocs do
            let docDict = doc :?> System.Collections.Generic.Dictionary<string, obj>
            let path = docDict.["path"] :?> string
            let hashObj = docDict.["hash"]
            let hash = if hashObj <> null then hashObj.ToString() else null
            currentHashes.[path] <- hash
            
            let fileHashes = state.["file_hashes"] :?> System.Collections.Generic.Dictionary<string, string>
            if not (fileHashes.ContainsKey(path)) then
                changes.Add(sprintf "NEW: %s" path)
            elif fileHashes.[path] <> hash then
                changes.Add(sprintf "CHANGED: %s" path)
        
        // Prüfe auf gelöschte Dateien
        let fileHashes = state.["file_hashes"] :?> System.Collections.Generic.Dictionary<string, string>
        for kv in fileHashes do
            if not (currentHashes.ContainsKey(kv.Key)) then
                changes.Add(sprintf "DELETED: %s" kv.Key)
        
        changes, currentHashes
    
    member private this.UpdateDatabases() =
        /// Führt DB-Update-Scripts aus
        try
            // Update docs.db
            let startInfo = ProcessStartInfo("python3", Arguments = sprintf "%s" (Path.Combine(WORKSPACE, "scripts", "update_docs_db.py")), RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false)
            use proc = new Process(StartInfo = startInfo)
            proc.Start() |> ignore
            let outputTask = proc.StandardOutput.ReadToEndAsync()
            let errorTask = proc.StandardError.ReadToEndAsync()
            let finished = proc.WaitForExit(60000)
            if not finished then
                proc.Kill()
                logger.Error("DB-Update timed out")
                false
            elif proc.ExitCode = 0 then
                logger.Info("docs.db aktualisiert")
                true
            else
                logger.Error(sprintf "DB-Update fehlgeschlagen: %s" errorTask.Result)
                false
        with
        | ex -> 
            logger.Error(sprintf "DB-Update Exception: %s" ex.Message)
            false
    
    member private this.UpdateTreeDbV2() =
        /// Führt tree_indexer_v2.py aus
        try
            let startInfo = ProcessStartInfo("python3", Arguments = sprintf "%s" (Path.Combine(WORKSPACE, "scripts", "tree_indexer_v2.py")), RedirectStandardOutput = true, RedirectStandardError = true, UseShellExecute = false)
            use proc = new Process(StartInfo = startInfo)
            proc.Start() |> ignore
            let outputTask = proc.StandardOutput.ReadToEndAsync()
            let errorTask = proc.StandardError.ReadToEndAsync()
            let finished = proc.WaitForExit(120000)
            if not finished then
                proc.Kill()
                logger.Error("Tree-DB v2 timed out")
                false
            elif proc.ExitCode = 0 then
                logger.Info("tree.db v2 aktualisiert")
                true
            else
                logger.Error(sprintf "Tree-DB v2 fehlgeschlagen: %s" errorTask.Result)
                false
        with
        | ex -> 
            logger.Error(sprintf "Tree-DB v2 Exception: %s" ex.Message)
            false
    
    member private this.CreateBackup() =
        /// Erstellt Backup beider Datenbanken
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm")
        
        for dbName in [| "docs.db"; "tree.db" |] do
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
        
        for dbName in [| "docs.db"; "tree.db" |] do
            let pattern = sprintf "*_%s.bak" dbName
            let backups = Directory.GetFiles(BACKUP_DIR, pattern)
            
            for backup in backups do
                // Extrahiere Datum aus filename (Format: YYYY-MM-DD_HH-MM)
                try
                    let fileName = Path.GetFileName(backup)
                    let parts = fileName.Split('_')
                    let dateStr = parts.[0]
                    let timeStr = parts.[1]
                    let backupTime = DateTime.ParseExact(sprintf "%s_%s" dateStr timeStr, "yyyy-MM-dd_HH-mm", null)
                    
                    if backupTime < cutoff then
                        File.Delete(backup)
                        deleted <- deleted + 1
                        logger.Info(sprintf "Altes Backup gelöscht: %s" fileName)
                with
                | _ -> logger.Warn(sprintf "Konnte Backup-Datum nicht parsen: %s" (Path.GetFileName(backup)))
        
        if deleted = 0 then
            logger.Info("Keine alten Backups zum Löschen")
        else
            logger.Info(sprintf "%d alte Backups gelöscht (< 3 Tage)" deleted)
    
    member this.RunCycle() =
        /// Ein kompletter Wartungszyklus
        logger.Info("============================================================")
        logger.Info("DB MAINTAINER CYCLE START")
        logger.Info("============================================================")
        
        let state = this.LoadState()
        
        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.Info("Führe tree -a -L 8 aus...")
        let treeOutput = this.RunTreeCommand()
        match treeOutput with
        | Some output ->
            if this.UpdateTreeFile(output) then
                state.["last_tree_update"] <- DateTime.Now.ToString("o") :> obj
        | None -> ()
        
        // 2. tree.db aktualisieren (intern v2)
        logger.Info("Aktualisiere tree.db v2...")
        this.UpdateTreeDbV2() |> ignore
        
        // 3. Änderungen prüfen
        logger.Info("Prüfe auf Dokumentations-Änderungen...")
        let changes, currentHashes = this.CheckForChanges()
        
        if changes.Count > 0 then
            logger.Info(sprintf "%d Änderungen gefunden:" changes.Count)
            let displayCount = min 10 changes.Count
            for i in 0 .. displayCount - 1 do
                logger.Info(sprintf "  - %s" changes.[i])
            if changes.Count > 10 then
                logger.Info(sprintf "  ... und %d weitere" (changes.Count - 10))
            
            // 4. docs.db aktualisieren
            logger.Info("Aktualisiere docs.db...")
            if this.UpdateDatabases() then
                state.["last_check"] <- DateTime.Now.ToString("o") :> obj
                state.["file_hashes"] <- currentHashes :> obj
        else
            logger.Info("Keine Dokumentations-Änderungen gefunden")
        
        // 5. Prüfe ob Backup fällig (stündlich)
        let lastBackup = state.["last_backup"]
        let doBackup = 
            if lastBackup <> null then
                let lastBackupTime = DateTime.Parse(lastBackup.ToString())
                DateTime.Now - lastBackupTime >= TimeSpan.FromHours(1.0)
            else
                true
        
        if doBackup then
            logger.Info("Erstelle stündliches Backup...")
            let timestamp = this.CreateBackup()
            state.["last_backup"] <- DateTime.Now.ToString("o") :> obj
            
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
    with
    | ex -> 
        maintainer.logger.Error(sprintf "CRITICAL ERROR: %s" ex.Message)
        exit 1

[<EntryPoint>]
let entryPoint argv =
    main()
    0
