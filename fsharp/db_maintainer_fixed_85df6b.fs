// abstraction-provenance: {"artifact_sha256": "8f91438d575785b88f87b8015c9a6f32abb72351f52ac05ff5935b1f2824abb9", "source_sha256": "85df6bc74a52c2dd1977cbff1fc1709e56dd7f91c0d7a8ca8ab566fe4e2759ca", "target_language": "fsharp"}
// db_maintainer_fixed.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2: .openclaw/tmp/db_maintainer_fixed.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

namespace DbMaintainer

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

type Logger() =
    let logDir = Environment.GetEnvironmentVariable("OPENCLAW_WORKSPACE") 
                 |> Option.ofObj 
                 |> Option.defaultValue "/workspace" 
                 </> "logs" </> "db-maintainer"
    let today = DateTime.Now.ToString("yyyy-MM-dd")
    let logFile = logDir </> $"{today}.log"

    do
        Directory.CreateDirectory(logDir) |> ignore

    member _.Log(level, message) =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        let line = $"[{timestamp}] [{level}] {message}"
        printfn "%s" line
        File.AppendAllText(logFile, line + Environment.NewLine, System.Text.Encoding.UTF8)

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

type DocumentInfo = {
    [<JsonPropertyName("path")>]
    Path: string
    [<JsonPropertyName("hash")>]
    Hash: string
    [<JsonPropertyName("mtime")>]
    MTime: float
}

type DatabaseMaintainer() =
    let workspace = 
        Environment.GetEnvironmentVariable("OPENCLAW_WORKSPACE") 
        |> Option.ofObj 
        |> Option.defaultValue "/workspace"
    let dbDir = workspace </> "db"
    let backupDir = dbDir </> "backups"
    let logDir = workspace </> "logs" </> "db-maintainer"
    let importantDir = workspace </> "important"
    let stateFile = dbDir </> "maintainer_state.json"
    let retentionDays = 3
    let logger = Logger()

    do
        Directory.CreateDirectory(dbDir) |> ignore
        Directory.CreateDirectory(backupDir) |> ignore
        Directory.CreateDirectory(logDir) |> ignore
        Directory.CreateDirectory(importantDir) |> ignore

    member _.LoadState() =
        if File.Exists(stateFile) then
            let json = File.ReadAllText(stateFile, System.Text.Encoding.UTF8)
            try
                let options = JsonSerializerOptions()
                options.PropertyNameCaseInsensitive <- true
                JsonSerializer.Deserialize<MaintainerState>(json, options)
            with _ ->
                { LastCheck = None; LastBackup = None; LastTreeUpdate = None; FileHashes = Map.empty }
        else
            { LastCheck = None; LastBackup = None; LastTreeUpdate = None; FileHashes = Map.empty }

    member _.SaveState(state: MaintainerState) =
        let options = JsonSerializerOptions()
        options.WriteIndented <- true
        let json = JsonSerializer.Serialize(state, options)
        File.WriteAllText(stateFile, json, System.Text.Encoding.UTF8)

    member _.GetFileHash(filePath: string) =
        try
            use md5 = MD5.Create()
            use stream = File.OpenRead(filePath)
            let hashBytes = md5.ComputeHash(stream)
            BitConverter.ToString(hashBytes).Replace("-", "").ToLowerInvariant()
        with _ ->
            null

    member _.RunTreeCommand() =
        let workspaceStr = workspace.ToString()
        try
            let psi = ProcessStartInfo()
            psi.FileName <- "tree"
            psi.Arguments <- $"-a -L 6 \"{workspaceStr}\""
            psi.RedirectStandardOutput <- true
            psi.RedirectStandardError <- true
            psi.UseShellExecute <- false
            psi.CreateNoWindow <- true

            use proc = Process.Start(psi)
            let stdout = proc.StandardOutput.ReadToEnd()
            let stderr = proc.StandardError.ReadToEnd()
            proc.WaitForExit()

            if proc.ExitCode = 0 then
                logger.Info("tree command succeeded")
                stdout
            else
                logger.Warn($"tree command failed (code {proc.ExitCode}): {stderr.Trim()}")
                null
        with :? FileNotFoundException ->
            logger.Warn("tree binary not found, falling back to find")
            null
        with ex ->
            logger.Error($"tree command exception: {ex.Message}")
            null

        |> function
        | null ->
            try
                let psi = ProcessStartInfo()
                psi.FileName <- "find"
                psi.Arguments <- $"\"{workspaceStr}\" -maxdepth 6 -print"
                psi.RedirectStandardOutput <- true
                psi.RedirectStandardError <- true
                psi.UseShellExecute <- false
                psi.CreateNoWindow <- true

                use proc = Process.Start(psi)
                let stdout = proc.StandardOutput.ReadToEnd()
                let stderr = proc.StandardError.ReadToEnd()
                proc.WaitForExit()

                if proc.ExitCode = 0 then
                    logger.Info("fallback find command succeeded")
                    stdout
                else
                    logger.Error($"fallback find failed: {stderr.Trim()}")
                    null
            with ex ->
                logger.Error($"fallback find exception: {ex.Message}")
                null
        | output -> output

    member _.UpdateTreeFile(treeOutput) =
        if String.IsNullOrEmpty(treeOutput) then
            false
        else
            let treeFile = importantDir </> "openclaw-tree.txt"
            let header = $"# OpenClaw Workspace Tree\n# Generated: {DateTime.Now:O}\n# Command: tree -a -L 6 {workspace}\n# This file is auto‑generated by db‑maintainer\n\n"
            try
                File.WriteAllText(treeFile, header + treeOutput, System.Text.Encoding.UTF8)
                logger.Info($"openclaw-tree.txt updated: {treeFile}")
                true
            with ex ->
                logger.Error($"Failed to write openclaw-tree.txt: {ex.Message}")
                false

    member _.ScanDocumentations() =
        let mutable docs = []
        let patterns = [ "*.md"; "**/*.md" ]
        for pattern in patterns do
            for mdFile in Directory.GetFiles(workspace, pattern, SearchOption.AllDirectories) do
                let fi = FileInfo(mdFile)
                if fi.Exists && not fi.IsSymbolicLink() then
                    let relativePath = fi.FullName.Replace(workspace + Path.DirectorySeparatorChar.ToString(), "")
                    if not (relativePath.Contains("db/backups") || relativePath.Contains("node_modules")) then
                        let hash = this.GetFileHash(fi.FullName)
                        docs <- { Path = relativePath; Hash = hash; MTime = fi.LastWriteTimeUtc.ToFileTimeUtc() } :: docs
        docs

    member _.CheckForChanges() =
        let state = this.LoadState()
        let currentDocs = this.ScanDocumentations()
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
        let scripts = [
            workspace </> "scripts" </> "update_docs_db.py"
            workspace </> "scripts" </> "tree_indexer_v2.py"
        ]
        for script in scripts do
            try
                let psi = ProcessStartInfo()
                psi.FileName <- "python3"
                psi.Arguments <- $"\"{script}\""
                psi.RedirectStandardOutput <- true
                psi.RedirectStandardError <- true
                psi.UseShellExecute <- false
                psi.CreateNoWindow <- true

                use proc = Process.Start(psi)
                let stdout = proc.StandardOutput.ReadToEnd()
                let stderr = proc.StandardError.ReadToEnd()
                proc.WaitForExit()

                if proc.ExitCode = 0 then
                    logger.Info(Path.GetFileName(script) + " succeeded")
                else
                    logger.Error(Path.GetFileName(script) + $" failed: {stderr.Trim()}")
                    return false
            with ex ->
                logger.Error($"Exception running {Path.GetFileName(script)}: {ex.Message}")
                return false
        true

    member _.CreateBackup() =
        let timestamp = DateTime.Now.ToString("yyyy-MM-dd_HH-mm")
        for dbName in [ "docs.db"; "tree.db" ] do
            let source = dbDir </> dbName
            if File.Exists(source) then
                let backupName = $"{timestamp}_{dbName}.bak"
                let backupPath = backupDir </> backupName
                File.Copy(source, backupPath, true) |> ignore
                logger.Info($"Backup created: {backupName}")
        timestamp

    member _.CleanupOldBackups() =
        let cutoff = DateTime.Now.AddDays(-float retentionDays)
        let mutable deleted = 0
        for dbName in [ "docs.db"; "tree.db" ] do
            for backup in Directory.GetFiles(backupDir, $"*_{dbName}.bak") do
                try
                    let fileName = Path.GetFileName(backup)
                    let parts = fileName.Split('_')
                    if parts.Length >= 2 then
                        let datePart = parts.[0]
                        let timePart = parts.[1].Replace(".bak", "")
                        let backupTime = DateTime.ParseExact($"{datePart}_{timePart}", "yyyy-MM-dd_HH-mm", null)
                        if backupTime < cutoff then
                            File.Delete(backup)
                            deleted <- deleted + 1
                            logger.Info($"Deleted old backup: {fileName}")
                with _ ->
                    logger.Warn($"Could not parse backup date: {Path.GetFileName(backup)}")
        if deleted = 0 then
            logger.Info("No old backups to delete")
        else
            logger.Info($"Deleted {deleted} old backups (> {retentionDays} days)")

    member _.RunCycle() =
        logger.Info("=" * 60)
        logger.Info("DB Maintenance cycle start")
        logger.Info("=" * 60)
        let state = this.LoadState()

        // Tree command and update file
        logger.Info("Running tree command (depth 6)...")
        let treeOutput = this.RunTreeCommand()
        if not (String.IsNullOrEmpty(treeOutput)) then
            this.UpdateTreeFile(treeOutput) |> ignore
            state.LastTreeUpdate <- Some(DateTime.Now.ToString("o"))

        // DB updates
        logger.Info("Updating docs.db and tree.db...")
        if this.UpdateDatabases() then
            logger.Info("Databases updated")

        // Check for docs changes and maybe trigger DB update (already done above)
        let changes, currentHashes = this.CheckForChanges()
        if not (List.isEmpty changes) then
            logger.Info($"Found {List.length changes} docs changes")
            for c in changes |> List.take 10 do
                logger.Info(c)

        // Save state
        let newState = {
            LastCheck = Some(DateTime.Now.ToString("o"))
            LastBackup = state.LastBackup
            LastTreeUpdate = state.LastTreeUpdate
            FileHashes = currentHashes
        }
        this.SaveState(newState)

[<EntryPoint>]
let main _ =
    let maintainer = DatabaseMaintainer()
    maintainer.RunCycle()
    0
