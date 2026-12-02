// abstraction-provenance: {"artifact_sha256": "eecd0b365401facf44e359617b83c1e50a7470ce646cd53e8aee416b68c0af58", "source_sha256": "5b380d1a67da5f2652bc4d722b5a632cc7d287de264a2e8af36a525e00d5a9ec", "target_language": "fsharp"}
// db_maintainer_adapted.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:db_maintainer_adapted.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// Database Maintainer Sub-Agent - Adapted for container
// Automated database maintenance with 30min checks, hourly backups (3 days retention),
// band tree command execution for important/openclaw-tree.txt

open System
open System.IO
open System.Security.Cryptography
open System.Text
open System.Diagnostics
open Newtonsoft.Json

// Use the actual workspace path inside container
let WORKSPACE = Path.Combine("/", "workspace", ".openclaw", "workspace")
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
        Path.Combine(LOG_DIR, sprintf "%s.log" today)
    
    member this.Log(level: string, message: string) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = sprintf "[%s] [%s] %s" timestamp level message
        printfn "%s" line
        File.AppendAllLines(logFile, [line])
    
    member this.Info(msg: string) = this.Log("INFO", msg)
    member this.Warn(msg: string) = this.Log("WARN", msg)
    member this.Error(msg: string) = this.Log("ERROR", msg)

type State = {
    last_check: string option
    last_backup: string option
    last_tree_update: string option
    file_hashes: Map<string, string>
}

type Document = {
    path: string
    hash: string
    mtime: int64
}

type DatabaseMaintainer() =
    let logger = Logger()
    let stateFile = Path.Combine(DB_DIR, "maintainer_state.json")
    let retentionDays = 3 // 3 Tage Backup-Aufbewahrung
    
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
    
    member private this.RunTreeCommand(): string =
        try
            // First try to use system tree command
            let startInfo = ProcessStartInfo(
                FileName = "tree",
                Arguments = sprintf "-a -L 6 %s" WORKSPACE,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false
            )
            use process = new Process(StartInfo = startInfo)
            process.Start() |> ignore
            let outputTask = process.StandardOutput.ReadToEndAsync()
            let errorTask = process.StandardError.ReadToEndAsync()
            let finished = process.WaitForExit(60000)
            
            if finished && process.ExitCode = 0 then
                logger.Info("tree -a -L 6 erfolgreich ausgeführt")
                outputTask.Result
            else
                let errorMsg = if not finished then "timeout" else errorTask.Result
                logger.Warn(sprintf "tree command fehlgeschlagen: %s, fallback to Python implementation" errorMsg)
                this.PythonTree()
        with
        | :? FileNotFoundException ->
            logger.Warn("tree command nicht gefunden, verwende Python Implementation")
            this.PythonTree()
        | ex ->
            logger.Error(sprintf "tree command Exception: %s" ex.Message)
            this.PythonTree()
    
    member private this.PythonTree(): string =
        try
            let lines = ResizeArray<string>()
            let maxDepth = 6
            
            let rec walk (dirPath: string) (prefix: string) (depth: int) =
                if depth > maxDepth then ()
                else
                    try
                        let entries = Directory.GetFileSystemEntries(dirPath) |> Array.sort
                        for i = 0 to entries.Length - 1 do
                            let entry = entries.[i]
                            let isLast = i = entries.Length - 1
                            let connector = if isLast then "└── " else "├── "
                            lines.Add(prefix + connector + Path.GetFileName(entry))
                            if Directory.Exists(entry) && depth < maxDepth then
                                let extension = if isLast then "    " else "│   "
                                walk entry (prefix + extension) (depth + 1)
                    with
                    | :? UnauthorizedAccessException ->
                        lines.Add(prefix + "└── [Permission Denied]")
            
            lines.Add(Path.GetFileName(WORKSPACE))
            walk WORKSPACE "" 0
            String.Join("\n", lines)
        with
        | ex ->
            logger.Error(sprintf "Python tree implementation failed: %s" ex.Message)
            sprintf "Error generating tree: %s" ex.Message
    
    member private this.UpdateTreeFile(treeOutput: string): bool =
        if String.IsNullOrEmpty(treeOutput) then
            false
        else
            let treeFile = Path.Combine(IMPORTANT_DIR, "openclaw-tree.txt")
            
            // Header mit Timestamp
            let header = sprintf "# OpenClaw Workspace Tree\n# Generiert: %s\n# Befehl: tree -a -L 6 %s\n# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n" (DateTime.Now.ToString("o")) WORKSPACE
            
            try
                File.WriteAllText(treeFile, header + treeOutput)
                logger.Info(sprintf "openclaw-tree.txt aktualisiert: %s" treeFile)
                true
            with
            | ex ->
                logger.Error(sprintf "Fehler beim Schreiben von openclaw-tree.txt: %s" ex.Message)
                false
    
    member private this.ScanDocumentations(): Document list =
        let docs = ResizeArray<Document>()
        
        let patterns = ["*.md"; "**/*.md"]
        for pattern in patterns do
            let searchOption = if pattern.Contains("**") then SearchOption.AllDirectories else SearchOption.TopDirectoryOnly
            try
                for file in Directory.GetFiles(WORKSPACE, "*.md", searchOption) do
                    if not(File.GetAttributes(file).HasFlag(FileAttributes.ReparsePoint)) then
                        let relativePath = file.Replace(WORKSPACE, "").TrimStart('/', '\\')
                        if not(relativePath.Contains("db/backups")) && not(relativePath.Contains("node_modules")) then
                            let fileInfo = FileInfo(file)
                            match this.GetFileHash(file) with
                            | Some hash -> docs.Add({ path = relativePath; hash = hash; mtime = fileInfo.LastWriteTime.Ticks })
                            | None -> ()
            with
            | _ -> ()
        
        List.ofSeq docs
    
    member private this.CheckForChanges(): string list * Map<string, string> =
        let state = this.LoadState()
        let currentDocs = this.ScanDocumentations()
        
        let changes = ResizeArray<string>()
        let currentHashes = 
            currentDocs
            |> List.map (fun doc -> doc.path, doc.hash)
            |> Map.ofList
        
        for doc in currentDocs do
            let path = doc.path
            if not(Map.containsKey path state.file_hashes) then
                changes.Add(sprintf "NEW: %s" path)
            elif Map.find path state.file_hashes <> doc.hash then
                changes.Add(sprintf "CHANGED: %s" path)
        
        // Prüfe auf gelöschte Dateien
        for KeyValue(oldPath, _) in state.file_hashes do
            if not(Map.containsKey oldPath currentHashes) then
                changes.Add(sprintf "DELETED: %s" oldPath)
        
        List.ofSeq changes, currentHashes
    
    member private this.UpdateDatabases(): bool =
        try
            // Update docs.db
            let startInfo = ProcessStartInfo(
                FileName = "python3",
                Arguments = sprintf "%s" (Path.Combine(WORKSPACE, "scripts", "update_docs_db.py")),
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false
            )
            use process = new Process(StartInfo = startInfo)
            process.Start() |> ignore
            let outputTask = process.StandardOutput.ReadToEndAsync()
            let errorTask = process.StandardError.ReadToEndAsync()
            let finished = process.WaitForExit(60000)
            
            if finished && process.ExitCode = 0 then
                logger.Info("docs.db aktualisiert")
                true
            else
                let errorMsg = if not finished then "timeout" else errorTask.Result
                logger.Error(sprintf "DB-Update fehlgeschlagen: %s" errorMsg)
                false
        with
        | ex ->
            logger.Error(sprintf "DB-Update Exception: %s" ex.Message)
            false
    
    member private this.UpdateTreeDbV2(): bool =
        try
            let startInfo = ProcessStartInfo(
                FileName = "python3",
                Arguments = sprintf "%s" (Path.Combine(WORKSPACE, "scripts", "tree_indexer_v2.py")),
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false
            )
            use process = new Process(StartInfo = startInfo)
            process.Start() |> ignore
            let outputTask = process.StandardOutput.ReadToEndAsync()
            let errorTask = process.StandardError.ReadToEndAsync()
            let finished = process.WaitForExit(120000)
            
            if finished && process.ExitCode = 0 then
                logger.Info("tree.db v2 aktualisiert")
                true
            else
                let errorMsg = if not finished then "timeout" else errorTask.Result
                logger.Error(sprintf "Tree-DB v2 fehlgeschlagen: %s" errorMsg)
                false
        with
        | ex ->
            logger.Error(sprintf "Tree-DB v2 Exception: %s" ex.Message)
            false
    
    member private this.CreateBackup(): string =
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
        let cutoff = DateTime.Now.AddDays(-float retentionDays)
        let mutable deleted = 0
        
        for dbName in ["docs.db"; "tree.db"] do
            let backups = Directory.GetFiles(BACKUP_DIR, sprintf "*_%s.bak" dbName)
            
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
                | _ ->
                    logger.Warn(sprintf "Konnte Backup-Datum nicht parsen: %s" (Path.GetFileName(backup)))
        
        if deleted = 0 then
            logger.Info("Keine alten Backups zum Löschen")
        else
            logger.Info(sprintf "%d alte Backups gelöscht (< 3 Tage)" deleted)
    
    member this.RunCycle() =
        logger.Info(String.replicate 60 "=")
        logger.Info("DB MAINTAINER CYCLE START")
        logger.Info(String.replicate 60 "=")
        
        let mutable state = this.LoadState()
        
        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.Info("Führe tree -a -L 8 aus...")
        let treeOutput = this.RunTreeCommand()
        if not(String.IsNullOrEmpty(treeOutput)) then
            this.UpdateTreeFile(treeOutput) |> ignore
            state <- { state with last_tree_update = Some(DateTime.Now.ToString("o")) }
        
        // 2. tree.db aktualisieren (intern v2)
        logger.Info("Aktualisiere tree.db v2...")
        this.UpdateTreeDbV2() |> ignore
        
        // 3. Änderungen prüfen
        logger.Info("Prüfe auf Dokumentations-Änderungen...")
        let changes, currentHashes = this.CheckForChanges()
        
        if changes.Length > 0 then
            logger.Info(sprintf "%d Änderungen gefunden:" changes.Length)
            changes |> Seq.take (min 10 changes.Length) |> Seq.iter (fun change -> logger.Info(sprintf "  - %s" change))
            if changes.Length > 10 then
                logger.Info(sprintf "  ... und %d weitere" (changes.Length - 10))
            
            // 4. docs.db aktualisieren
            logger.Info("Aktualisiere docs.db...")
            if this.UpdateDatabases() then
                state <- { state with last_check = Some(DateTime.Now.ToString("o")); file_hashes = currentHashes }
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
        
        logger.Info(String.replicate 60 "=")
        logger.Info("DB MAINTAINER CYCLE END")
        logger.Info(String.replicate 60 "=")

let main() =
    let maintainer = DatabaseMaintainer()
    
    try
        maintainer.RunCycle()
        0
    with
    | ex ->
        maintainer.logger.Error(sprintf "CRITICAL ERROR: %s" ex.Message)
        1

[<EntryPoint>]
let entryPoint args =
    main()
