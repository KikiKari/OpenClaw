// abstraction-provenance: {"artifact_sha256": "11cca5f4ba1834f5e63f582b86dd15aafc50d14d18938d935f737fce9a09510e", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "fsharp"}
// db_maintainer_runner.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
// Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

namespace DbMaintainer

open System
open System.IO
open System.Security.Cryptography
open System.Text
open System.Diagnostics
open System.Text.Json
open System.Text.Json.Serialization

module DbMaintainer =
    let workspace = Path("/workspace")
    let dbDir = Path.Combine(workspace, "db")
    let backupDir = Path.Combine(dbDir, "backups")
    let logDir = Path.Combine(workspace, "logs", "db-maintainer")
    let importantDir = Path.Combine(workspace, "important")

    // Verzeichnisse erstellen
    do
        Directory.CreateDirectory(backupDir) |> ignore
        Directory.CreateDirectory(logDir) |> ignore

    type Logger() =
        let today = DateTime.Now.ToString("yyyy-MM-dd")
        let logFile = Path.Combine(logDir, $"{today}.log")

        member _.Log(level, message) =
            let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
            let line = $"[{timestamp}] [{level}] {message}"
            printfn "%s" line
            File.AppendAllText(logFile, line + Environment.NewLine)

        member _.Info(msg) = self.Log("INFO", msg)
        member _.Warn(msg) = self.Log("WARN", msg)
        member _.Error(msg) = self.Log("ERROR", msg)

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

    type DatabaseMaintainer() =
        let logger = Logger()
        let stateFile = Path.Combine(dbDir, "maintainer_state.json")
        let retentionDays = 3

        let loadState() =
            if File.Exists(stateFile) then
                try
                    let json = File.ReadAllText(stateFile)
                    let options = JsonSerializerOptions(PropertyNamingPolicy = JsonNamingPolicy.CamelCase)
                    let state = JsonSerializer.Deserialize<MaintainerState>(json, options)
                    { state with FileHashes = state.FileHashes |> Map.ofSeq }
                with ex ->
                    logger.Error($"Fehler beim Laden des Status: {ex.Message}")
                    { LastCheck = None; LastBackup = None; LastTreeUpdate = None; FileHashes = Map.empty }
            else
                { LastCheck = None; LastBackup = None; LastTreeUpdate = None; FileHashes = Map.empty }

        let saveState state =
            let stateWithDict = { state with FileHashes = state.FileHashes |> Map.toSeq |> dict }
            let options = JsonSerializerOptions(PropertyNamingPolicy = JsonNamingPolicy.CamelCase, WriteIndented = true)
            let json = JsonSerializer.Serialize(stateWithDict, options)
            File.WriteAllText(stateFile, json)

        let getFileHash (filePath: string) =
            try
                use md5 = MD5.Create()
                use stream = File.OpenRead(filePath)
                let hashBytes = md5.ComputeHash(stream)
                BitConverter.ToString(hashBytes).Replace("-", "").ToLowerInvariant()
            with ex ->
                logger.Error($"Fehler beim Berechnen des Hash für {filePath}: {ex.Message}")
                null

        let runTreeCommand() =
            try
                // Versuche zuerst tree
                let psi = ProcessStartInfo("tree", "-a -L 6 " + workspace)
                            .WithRedirectStandardOutput(true)
                            .WithRedirectStandardError(true)
                            .WithUseShellExecute(false)
                            .WithCreateNoWindow(true)
                use proc = Process.Start(psi)
                proc.WaitForExit(60000) |> ignore
                if proc.ExitCode = 0 then
                    let output = proc.StandardOutput.ReadToEnd()
                    logger.Info("tree -a -L 6 erfolgreich")
                    return output
            with :? FileNotFoundException ->
                ()
            with ex ->
                logger.Error($"tree-Ausführung fehlgeschlagen: {ex.Message}")

            // Fallback: find
            logger.Info("tree nicht verfügbar, verwende find-fallback")
            try
                let excludePatterns = 
                    [ "*/node_modules/*"
                      "*/.git/*"
                      "*/db/backups/*" ]
                    |> String.concat " -not -path "

                let psi = ProcessStartInfo("find", $"""{workspace} -maxdepth 6 -not -path {excludePatterns}""")
                            .WithRedirectStandardOutput(true)
                            .WithRedirectStandardError(true)
                            .WithUseShellExecute(false)
                            .WithCreateNoWindow(true)
                use proc = Process.Start(psi)
                proc.WaitForExit(60000) |> ignore
                if proc.ExitCode = 0 then
                    let output = proc.StandardOutput.ReadToEnd()
                    let lines = output.Trim().Split([| Environment.NewLine |], StringSplitOptions.RemoveEmptyEntries)
                    let sortedLines = lines |> Array.sort
                    let formattedLines = 
                        sortedLines 
                        |> Array.choose (fun line ->
                            let rel = line.Replace(workspace + "/", "")
                            if String.IsNullOrEmpty(rel) then None
                            else
                                let depth = rel.Split([| '/' |], StringSplitOptions.RemoveEmptyEntries).Length
                                let indent = String.Concat(Array.replicate depth "    ")
                                let name = Path.GetFileName(line)
                                let prefix = if depth > 0 then "├── " else ""
                                Some($"{indent}{prefix}{name}")
                        )
                    return String.Join(Environment.NewLine, formattedLines)
                else
                    logger.Error($"find-fallback fehlgeschlagen: {proc.StandardError.ReadToEnd()}")
                    null
            with ex ->
                logger.Error($"find-fallback Exception: {ex.Message}")
                null

        let updateTreeFile treeOutput =
            if String.IsNullOrEmpty(treeOutput) then false
            else
                let treeFile = Path.Combine(importantDir, "openclaw-tree.txt")
                let header = $"""# OpenClaw Workspace Tree
# Generiert: {DateTime.Now:O}
# Befehl: tree -a -L 6 {workspace} (find-fallback)
# Diese Datei wird automatisch von db-maintainer aktualisiert

"""
                try
                    File.WriteAllText(treeFile, header + treeOutput)
                    logger.Info($"openclaw-tree.txt aktualisiert: {treeFile}")
                    true
                with ex ->
                    logger.Error($"Fehler beim Schreiben von openclaw-tree.txt: {ex.Message}")
                    false

        let scanDocumentations() =
            let docs = ref []
            let patterns = [ "*.md"; "**/*.md" ]
            for pattern in patterns do
                for mdFile in Directory.GetFiles(workspace, pattern, SearchOption.AllDirectories) do
                    let mdPath = Path.Combine(workspace, mdFile)
                    if File.Exists(mdPath) && not (File.GetAttributes(mdPath).HasFlag(FileAttributes.ReparsePoint)) then
                        let s = mdPath.ToLower()
                        if not (s.Contains("db/backups") || s.Contains("node_modules") || s.Contains(".openclaw/sandbox-skills")) then
                            let relativePath = Path.GetRelativePath(workspace, mdPath)
                            let hash = getFileHash mdPath
                            let mtime = File.GetLastWriteTimeUtc(mdPath).ToUnixTimeSeconds()
                            docs := { path = relativePath; hash = hash; mtime = mtime } :: !docs
            !docs

        let checkForChanges state =
            let currentDocs = scanDocumentations()
            let mutable changes = []
            let mutable currentHashes = Map.empty

            for doc in currentDocs do
                let path = doc.path
                currentHashes <- Map.add path doc.hash currentHashes
                if not (Map.containsKey path state.FileHashes) then
                    changes <- $"NEW: {path}" :: changes
                elif state.FileHashes.[path] <> doc.hash then
                    changes <- $"CHANGED: {path}" :: changes

            for oldPath in state.FileHashes.Keys do
                if not (Map.containsKey oldPath currentHashes) then
                    changes <- $"DELETED: {oldPath}" :: changes

            changes, currentHashes

        let updateDatabases() =
            let updateScript = Path.Combine(workspace, "scripts", "update_docs_db.py")
            if not (File.Exists(updateScript)) then
                logger.Warn($"update_docs_db.py nicht gefunden: {updateScript}")
                false
            else
                try
                    let psi = ProcessStartInfo("python3", updateScript)
                                .WithRedirectStandardOutput(true)
                                .WithRedirectStandardError(true)
                                .WithUseShellExecute(false)
                                .WithCreateNoWindow(true)
                    use proc = Process.Start(psi)
                    proc.WaitForExit(60000) |> ignore
                    if proc.ExitCode = 0 then
                        logger.Info("docs.db aktualisiert")
                        true
                    else
                        logger.Error($"DB-Update fehlgeschlagen: {proc.StandardError.ReadToEnd()}")
                        false
                with ex ->
                    logger.Error($"DB-Update Exception: {ex.Message}")
                    false

        let updateTreeDbV2() =
            let treeScript = Path.Combine(workspace, "scripts", "tree_indexer_v2.py")
            if not (File.Exists(treeScript)) then
                logger.Warn($"tree_indexer_v2.py nicht gefunden: {treeScript}")
                false
            else
                try
                    let psi = ProcessStartInfo("python3", treeScript)
                                .WithRedirectStandardOutput(true)
                                .WithRedirectStandardError(true)
                                .WithUseShellExecute(false)
                                .WithCreateNoWindow(true)
                    use proc = Process.Start(psi)
                    proc.WaitForExit(120000) |> ignore
                    if proc.ExitCode = 0 then
                        logger.Info("tree.db v2 aktualisiert")
                        true
                    else
                        logger.Error($"Tree-DB v2 fehlgeschlagen: {proc.StandardError.ReadToEnd()}")
                        false
                with ex ->
                    logger.Error($"Tree-DB v2 Exception: {ex.Message}")
                    false

        let createBackup() =
            let timestamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm")
            for dbName in [ "docs.db"; "tree.db" ] do
                let source = Path.Combine(dbDir, dbName)
                if File.Exists(source) then
                    let backupName = $"{timestamp}_{dbName}.bak"
                    let backupPath = Path.Combine(backupDir, backupName)
                    File.Copy(source, backupPath, true) |> ignore
                    logger.Info($"Backup erstellt: {backupName}")
            timestamp

        let cleanupOldBackups() =
            let cutoff = DateTime.Now.AddDays(-retentionDays)
            let mutable deleted = 0
            for dbName in [ "docs.db"; "tree.db" ] do
                let backups = 
                    Directory.GetFiles(backupDir, $"*_{dbName}.bak", SearchOption.TopDirectoryOnly)
                    |> Array.sort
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
                    with ex ->
                        logger.Warn($"Konnte Backup-Datum nicht parsen: {Path.GetFileName(backup)}")
            if deleted = 0 then
                logger.Info("Keine alten Backups zum Löschen")
            else
                logger.Info($"{deleted} alte Backups gelöscht (< 3 Tage)")

        member _.RunCycle() =
            logger.Info("=" * 60)
            logger.Info("DB MAINTAINER CYCLE START")
            logger.Info("=" * 60)

            let state = loadState()

            // 1. Tree
            logger.Info("Führe tree/find aus...")
            let treeOutput = runTreeCommand()
            if not (String.IsNullOrEmpty(treeOutput)) then
                updateTreeFile treeOutput |> ignore
                state.LastTreeUpdate <- Some(DateTime.Now.ToString("o"))

            // 2. tree.db
            logger.Info("Aktualisiere tree.db v2...")
            updateTreeDbV2() |> ignore

            // 3. Changes
            logger.Info("Prüfe auf Dokumentations-Änderungen...")
            let changes, currentHashes = checkForChanges state
            if not (List.isEmpty changes) then
                logger.Info($"{changes.Length} Änderungen gefunden:")
                changes |> List.take 10 |> List.iter (fun change -> logger.Info($"  - {change}"))
                if changes.Length > 10 then
                    logger.Info($"  ... und {changes.Length - 10} weitere")
                logger.Info("Aktualisiere docs.db...")
                if updateDatabases() then
                    state.LastCheck <- Some(DateTime.Now.ToString("o"))
                    state.FileHashes <- currentHashes
            else
                logger.Info("Keine Dokumentations-Änderungen gefunden")

            // 4. Backup
            let doBackup =
                match state.LastBackup with
                | Some lastBackupStr ->
                    let lastBackupTime = DateTime.Parse(lastBackupStr)
                    DateTime.Now - lastBackupTime >= TimeSpan.FromHours(1.0)
                | None -> true

            if doBackup then
                logger.Info("Erstelle stündliches Backup...")
                createBackup() |> ignore
                state.LastBackup <- Some(DateTime.Now.ToString("o"))
                logger.Info("Räume alte Backups auf (3 Tage Retention)...")
                cleanupOldBackups()
            else
                logger.Info("Backup nicht nötig (letztes < 1h)")

            saveState state

            logger.Info("=" * 60)
            logger.Info("DB MAINTAINER CYCLE END")
            logger.Info("=" * 60)

[<EntryPoint>]
let main _ =
    let maintainer = new DatabaseMaintainer.DatabaseMaintainer()
    try
        maintainer.RunCycle()
        0
    with ex ->
        maintainer.Logger.Error($"CRITICAL ERROR: {ex.Message}")
        1
