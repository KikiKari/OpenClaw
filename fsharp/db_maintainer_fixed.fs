// abstraction-provenance: {"artifact_sha256": "fb9d9f7e224013a242b22c1ee828d16d28d9a9ef37353e19a7a4fa5381719bb4", "source_sha256": "099880ca3659e8eed309414d8fe92794760659c816c830a403caac4d126b7766", "target_language": "fsharp"}
// db_maintainer_fixed.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

namespace DatabaseMaintainer

open System
open System.IO
open System.Diagnostics
open System.Security.Cryptography
open System.Text.Json
open System.Text.Json.Serialization

module PathExtensions =
    let inline (</>) (path1: string) (path2: string) = Path.Combine(path1, path2)
    let inline (</>) (path1: DirectoryInfo) (path2: string) = path1.CreateSubdirectory(path2).FullName
    let inline (</>) (path1: FileInfo) (path2: string) = Path.Combine(path1.Directory.FullName, path2)

type MaintainerState = {
    [<JsonPropertyName("last_check")>]
    LastCheck: string option
    [<JsonPropertyName("last_backup")>]
    LastBackup: string option
    [<JsonPropertyName("last_tree_update")>]
    LastTreeUpdate: string option
    [<JsonPropertyName("file_hashes")>]
    FileHashes: Map<string, string>
}

type Logger() =
    let workspace = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile) </> "workspace"
    let logDir = workspace </> "logs" </> "db-maintainer"
    let mutable logFile = ""

    do
        Directory.CreateDirectory(logDir) |> ignore
        let today = DateTime.Now.ToString("yyyy-MM-dd")
        logFile <- logDir </> $"{today}.log"

    member _.Log(level, message) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = $"[{timestamp}] [{level}] {message}"
        Console.WriteLine(line)
        File.AppendAllText(logFile, line + Environment.NewLine)

    member _.Info(msg) = self.Log("INFO", msg)
    member _.Warn(msg) = self.Log("WARN", msg)
    member _.Error(msg) = self.Log("ERROR", msg)

type DatabaseMaintainer() =
    let logger = Logger()
    let workspace = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile) </> "workspace"
    let dbDir = workspace </> "db"
    let backupDir = dbDir </> "backups"
    let logDir = workspace </> "logs" </> "db-maintainer"
    let importantDir = workspace </> "important"
    let mutable stateFile = dbDir </> "maintainer_state.json"
    let retentionDays = 3

    do
        Directory.CreateDirectory(backupDir) |> ignore
        Directory.CreateDirectory(logDir) |> ignore
        Directory.CreateDirectory(importantDir) |> ignore

    member _.LoadState() =
        if File.Exists(stateFile) then
            let json = File.ReadAllText(stateFile)
            try
                let options = JsonSerializerOptions(PropertyNamingPolicy = JsonNamingPolicy.CamelCase)
                JsonSerializer.Deserialize<MaintainerState>(json, options)
            with
            | _ -> {
                LastCheck = None
                LastBackup = None
                LastTreeUpdate = None
                FileHashes = Map.empty
            }
        else
            {
                LastCheck = None
                LastBackup = None
                LastTreeUpdate = None
                FileHashes = Map.empty
            }

    member _.SaveState(state) =
        let options = JsonSerializerOptions(PropertyNamingPolicy = JsonNamingPolicy.CamelCase)
        let json = JsonSerializer.Serialize(state, options)
        File.WriteAllText(stateFile, json)

    member _.GetFileHash(filePath) =
        try
            use md5 = MD5.Create()
            use stream = File.OpenRead(filePath)
            let hashBytes = md5.ComputeHash(stream)
            BitConverter.ToString(hashBytes).Replace("-", "").ToLowerInvariant()
        with
        | _ -> null

    member _.RunTreeCommand() =
        try
            let psi = ProcessStartInfo(
                FileName = "tree",
                Arguments = "-a -L 6 " + workspace,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true
            )
            use proc = Process.Start(psi)
            let stdout = proc.StandardOutput.ReadToEnd()
            let stderr = proc.StandardError.ReadToEnd()
            proc.WaitForExit()
            if proc.ExitCode = 0 then
                logger.Info("tree -a -L 6 erfolgreich ausgeführt")
                stdout
            else
                logger.Error($"tree command fehlgeschlagen: {stderr}")
                null
        with
        | ex ->
            logger.Error($"tree command Exception: {ex.Message}")
            null

    member _.UpdateTreeFile(treeOutput) =
        if String.IsNullOrEmpty(treeOutput) then false
        else
            let treeFile = importantDir </> "openclaw-tree.txt"
            let header = $"""# OpenClaw Workspace Tree
# Generiert: {DateTime.Now.ToString("o")}
# Befehl: tree -a -L 6 {workspace}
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

    member _.ScanDocumentations() =
        let mutable docs = []
        let patterns = ["*.md"; "**/*.md"]
        for pattern in patterns do
            for mdFile in Directory.GetFiles(workspace, pattern, SearchOption.AllDirectories) do
                let fi = FileInfo(mdFile)
                if fi.Exists && not fi.IsSymbolicLink() then
                    let path = fi.FullName.Replace(workspace + Path.DirectorySeparatorChar.ToString(), "")
                    if not (path.Contains("db/backups") || path.Contains("node_modules")) then
                        docs <- {
                            Path = path
                            Hash = self.GetFileHash(fi.FullName)
                            MTime = fi.LastWriteTimeUtc.ToFileTimeUtc()
                        } :: docs
        docs

    member _.CheckForChanges() =
        let state = self.LoadState()
        let currentDocs = self.ScanDocumentations()
        let mutable changes = []
        let mutable currentHashes = Map.empty

        for doc in currentDocs do
            let path = doc.Path
            currentHashes <- currentHashes.Add(path, doc.Hash)
            if not (Map.containsKey path state.FileHashes) then
                changes <- $"NEW: {path}" :: changes
            elif state.FileHashes.[path] <> doc.Hash then
                changes <- $"CHANGED: {path}" :: changes

        for oldPath in state.FileHashes.Keys do
            if not (Map.containsKey oldPath currentHashes) then
                changes <- $"DELETED: {oldPath}" :: changes

        changes, currentHashes

    member _.UpdateDatabases() =
        try
            let psi = ProcessStartInfo(
                FileName = "python3",
                Arguments = workspace </> "scripts" </> "update_docs_db.py",
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true
            )
            use proc = Process.Start(psi)
            let stdout = proc.StandardOutput.ReadToEnd()
            let stderr = proc.StandardError.ReadToEnd()
            proc.WaitForExit()
            if proc.ExitCode = 0 then
                logger.Info("docs.db aktualisiert")
                true
            else
                logger.Error($"DB-Update fehlgeschlagen: {stderr}")
                false
        with
        | ex ->
            logger.Error($"DB-Update Exception: {ex.Message}")
            false

    member _.UpdateTreeDbV2() =
        try
            let psi = ProcessStartInfo(
                FileName = "python3",
                Arguments = workspace </> "scripts" </> "tree_indexer_v2.py",
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                UseShellExecute = false,
                CreateNoWindow = true
            )
            use proc = Process.Start(psi)
            let stdout = proc.StandardOutput.ReadToEnd()
            let stderr = proc.StandardError.ReadToEnd()
            proc.WaitForExit()
            if proc.ExitCode = 0 then
                logger.Info("tree.db v2 aktualisiert")
                true
            else
                logger.Error($"Tree-DB v2 fehlgeschlagen: {stderr}")
                false
        with
        | ex ->
            logger.Error($"Tree-DB v2 Exception: {ex.Message}")
            false

    member _.CreateBackup() =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm")
        for dbName in ["docs.db"; "tree.db"] do
            let source = dbDir </> dbName
            if File.Exists(source) then
                let backupName = $"{timestamp}_{dbName}.bak"
                let backupPath = backupDir </> backupName
                File.Copy(source, backupPath, true) |> ignore
                logger.Info($"Backup erstellt: {backupName}")
        timestamp

    member _.CleanupOldBackups() =
        let cutoff = DateTime.Now.AddDays(-retentionDays)
        let mutable deleted = 0
        for dbName in ["docs.db"; "tree.db"] do
            let backups = Directory.GetFiles(backupDir, $"*_{dbName}.bak")
            for backup in backups do
                try
                    let parts = Path.GetFileName(backup).Split('_')
                    if parts.Length >= 2 then
                        let dateStr = parts.[0]
                        let timeStr = parts.[1].Replace(".bak", "")
                        let backupTime = DateTime.ParseExact($"{dateStr}_{timeStr}", "yyyy-MM-dd_HH-mm", null)
                        if backupTime < cutoff then
                            File.Delete(backup)
                            deleted <- deleted + 1
                            logger.Info($"Altes Backup gelöscht: {Path.GetFileName(backup)}")
                with
                | _ ->
                    logger.Warn($"Konnte Backup-Datum nicht parsen: {Path.GetFileName(backup)}")
        if deleted = 0 then
            logger.Info("Keine alten Backups zum Löschen")
        else
            logger.Info($"{deleted} alte Backups gelöscht (< 3 Tage)")

    member _.RunCycle() =
        logger.Info("=" * 60)
        logger.Info("DB MAINTAINER CYCLE START")
        logger.Info("=" * 60)

        let state = self.LoadState()

        // 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        logger.Info("Führe tree -a -L 8 aus...")
        let treeOutput = self.RunTreeCommand()
        if not (String.IsNullOrEmpty(treeOutput)) then
            self.UpdateTreeFile(treeOutput) |> ignore
            state.LastTreeUpdate <- Some(DateTime.Now.ToString("o"))

        // 2. tree.db aktualisieren (intern v2)
        logger.Info("Aktualisiere tree.db v2...")
        self.UpdateTreeDbV2() |> ignore

        // 3. Änderungen prüfen
        logger.Info("Prüfe auf Dokumentations-Änderungen...")
        let changes, currentHashes = self.CheckForChanges()

        if changes.Length > 0 then
            logger.Info($"{changes.Length} Änderungen gefunden:")
            for change in changes.[0..Math.Min(9, changes.Length - 1)] do
                logger.Info($"  - {change}")
            if changes.Length > 10 then
                logger.Info($"  ... und {changes.Length - 10} weitere")

            // 4. docs.db aktualisieren
            logger.Info("Aktualisiere docs.db...")
            if self.UpdateDatabases() then
                state.LastCheck <- Some(DateTime.Now.ToString("o"))
                state.FileHashes <- currentHashes
        else
            logger.Info("Keine Dokumentations-Änderungen gefunden")

        // 5. Prüfe ob Backup fällig (stündlich)
        let lastBackup = state.LastBackup
        let doBackup =
            match lastBackup with
            | Some dt ->
                let lastBackupTime = DateTime.Parse(dt)
                DateTime.Now - lastBackupTime >= TimeSpan.FromHours(1.)
            | None -> true

        if doBackup then
            logger.Info("Erstelle stündliches Backup...")
            let timestamp = self.CreateBackup()
            state.LastBackup <- Some(DateTime.Now.ToString("o"))

            // 6. Alte Backups aufräumen (3 Tage Retention)
            logger.Info("Räume alte Backups auf (3 Tage Retention)...")
            self.CleanupOldBackups()
        else
            logger.Info("Backup nicht nötig (letztes < 1h)")

        self.SaveState(state)

        logger.Info("=" * 60)
        logger.Info("DB MAINTAINER CYCLE END")
        logger.Info("=" * 60)

[<EntryPoint>]
let main _ =
    let maintainer = DatabaseMaintainer()
    try
        maintainer.RunCycle()
    with
    | ex ->
        Console.Error.WriteLine($"CRITICAL ERROR: {ex.Message}")
        1
    0
