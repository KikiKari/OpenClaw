// abstraction-provenance: {"artifact_sha256": "d62fac3f0e2e1fcfd736018fd90477ff7462c7d1aaed7033f8c3afaab5aecd08", "source_sha256": "1bde9ce66616d24f21a9092c84abb4b447779e6077ec9035f2df678b92bb76f4", "target_language": "fsharp"}
// sync_clawhub_git_local.py — portiert nach fsharp
// Quelle: python, workspace@local:scripts/sync_clawhub_git_local.py
// auch in: workspace@local:scripts/sync_clawhub_git.py
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module SyncClawhubGitLocal

/// Bidirektionale ClawHub ↔ Git Synchronisation

open System
open System.IO
open System.Security.Cryptography

// Konfiguration
let private scriptDir =
    let location = Reflection.Assembly.GetExecutingAssembly().Location
    if String.IsNullOrWhiteSpace location then AppContext.BaseDirectory
    else Path.GetDirectoryName location

let WORKSPACE_DIR = Path.GetFullPath(Path.Combine(scriptDir, ".."))
let CLAWHUB_DIR = Path.Combine(WORKSPACE_DIR, "skills")
let GIT_DIR = Path.Combine(WORKSPACE_DIR, "git", "skills")
let BACKUP_DIR = Path.Combine(WORKSPACE_DIR, "backups", "sync")
let LOG_FILE = Path.Combine(WORKSPACE_DIR, "logs", "sync-agent.log")

// Erstelle Verzeichnisse
do
    Directory.CreateDirectory(GIT_DIR) |> ignore
    Directory.CreateDirectory(BACKUP_DIR) |> ignore
    Directory.CreateDirectory(Path.GetDirectoryName LOG_FILE) |> ignore

// Logging
let log (message: string) (level: string) =
    let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
    let entry = sprintf "[%s] [%s] %s" timestamp level message
    printfn "%s" entry
    File.AppendAllText(LOG_FILE, entry + Environment.NewLine)

// Rekursives Kopieren (entspricht shutil.copytree mit ignore_patterns)
let private copyTree (source: string) (target: string) =
    let isIgnored name = name = ".git"
    let rec copyDir (src: string) (tgt: string) =
        Directory.CreateDirectory tgt |> ignore
        for file in Directory.GetFiles src do
            let name = Path.GetFileName file
            if not (isIgnored name) then
                File.Copy(file, Path.Combine(tgt, name), true)
        for dir in Directory.GetDirectories src do
            let name = Path.GetFileName dir
            if not (isIgnored name) then
                copyDir dir (Path.Combine(tgt, name))
    copyDir source target

// Validierung
let validateSkill (skillDir: string) : bool =
    /// Prüft Skill-Struktur - SKILL.md required, scripts/ optional
    if not (File.Exists(Path.Combine(skillDir, "SKILL.md"))) then
        log (sprintf "Validation failed: %s missing SKILL.md" (Path.GetFileName skillDir)) "ERROR"
        false
    else
        true

// Backup
let createBackup (source: string) (skillName: string) : bool =
    /// Erstellt Backup eines Skills
    let timestamp = DateTime.Now.ToString("yyyyMMdd_HHmmss")
    let backupPath = Path.Combine(BACKUP_DIR, sprintf "%s_%s" skillName timestamp)

    // Backup verzeichnis löschen falls es existiert
    let removed =
        if Directory.Exists backupPath then
            try
                Directory.Delete(backupPath, true)
                log (sprintf "Removed existing backup: %s" backupPath) "INFO"
                true
            with e ->
                log (sprintf "Failed to remove existing backup %s: %s" backupPath e.Message) "ERROR"
                false
        else
            true

    if not removed then false
    else
        try
            copyTree source backupPath
            log (sprintf "Backup created: %s" backupPath) "INFO"
            true
        with e ->
            log (sprintf "Backup failed: %s" e.Message) "ERROR"
            false

// Hash-Vergleich
let getFileHash (filePath: string) : string =
    /// SHA256-Hash einer Datei
    use hasher = SHA256.Create()
    use stream = File.OpenRead filePath
    hasher.ComputeHash stream
    |> Array.map (fun b -> b.ToString "x2")
    |> String.concat ""

// Änderungen erkennen (wie os.walk über source)
let private collectChanges (source: string) (target: string) : string list =
    let sourceFull = Path.GetFullPath source
    [ for file in Directory.EnumerateFiles(source, "*", SearchOption.AllDirectories) do
        let fileName = Path.GetFileName file
        let relDir =
            let dir = Path.GetDirectoryName file
            if Path.GetFullPath dir = sourceFull then "."
            else Path.GetRelativePath(sourceFull, dir)
        let tgtFile = Path.Combine(target, relDir, fileName)
        // Vergleich
        if not (File.Exists tgtFile) then
            yield sprintf "ADD %s/%s" relDir fileName
        elif getFileHash file <> getFileHash tgtFile then
            yield sprintf "UPDATE %s/%s" relDir fileName ]

// Gemeinsame Sync-Logik beider Richtungen
let private syncSkill (skillName: string) (source: string) (target: string) (dryRun: bool) : bool =
    if not (validateSkill source) then
        false
    else
        // Backup vor Änderungen (nur wenn target existiert)
        if not dryRun && Directory.Exists target then
            createBackup target skillName |> ignore

        // Änderungen erkennen
        let changes = collectChanges source target

        // Dry-Run Report
        if dryRun then
            log (sprintf "DRY-RUN: %s - %d changes" skillName (List.length changes)) "INFO"
            for change in changes do
                log (sprintf "  %s" change) "INFO"
            true
        else
            // Echte Synchronisation
            log (sprintf "SYNC: %s - Applying %d changes" skillName (List.length changes)) "INFO"
            copyTree source target
            log (sprintf "SYNC: %s - Complete" skillName) "INFO"
            true

// Sync Richtung ClawHub → Git
let syncToGit (skillName: string) (dryRun: bool) : bool =
    /// Synchronisiert ClawHub Skill zu Git
    syncSkill skillName (Path.Combine(CLAWHUB_DIR, skillName)) (Path.Combine(GIT_DIR, skillName)) dryRun

// Sync Richtung Git → ClawHub
let syncToClawhub (skillName: string) (dryRun: bool) : bool =
    /// Synchronisiert Git Skill zu ClawHub
    syncSkill skillName (Path.Combine(GIT_DIR, skillName)) (Path.Combine(CLAWHUB_DIR, skillName)) dryRun

// Kommandozeilen-Argumente (entspricht argparse)
type private CliArgs =
    { Skill: string
      Direction: string
      DryRun: bool
      Force: bool }

let private usageAndExit () : CliArgs =
    let programName =
        let asm = Reflection.Assembly.GetExecutingAssembly()
        Path.GetFileName(asm.Location)
    eprintfn "usage: %s [-h] --skill SKILL --direction {to-git,to-clawhub} [--dry-run] [--force]" programName
    eprintfn "%s: error: --skill und --direction werden benoetigt" programName
    exit 2

let private parseArgs (argv: string[]) : CliArgs =
    let rec loop (rest: string list) skill direction dryRun force : CliArgs =
        match rest with
        | [] ->
            match skill, direction with
            | Some s, Some d -> { Skill = s; Direction = d; DryRun = dryRun; Force = force }
            | _ -> usageAndExit ()
        | "--dry-run" :: tail -> loop tail skill direction true force
        | "--force" :: tail -> loop tail skill direction dryRun true
        | "--skill" :: value :: tail -> loop tail (Some value) direction dryRun force
        | "--direction" :: value :: tail ->
            if value = "to-git" || value = "to-clawhub" then
                loop tail skill (Some value) dryRun force
            else
                eprintfn "argument --direction: invalid choice: '%s' (choose from 'to-git', 'to-clawhub')" value
                exit 2
        | arg :: tail ->
            let parts = arg.Split([| '=' |], 2)
            if parts.Length = 2 then
                loop (parts.[0] :: parts.[1] :: tail) skill direction dryRun force
            else
                eprintfn "unrecognized arguments: %s" arg
                exit 2
    loop (List.ofArray argv) None None false false

// Hauptfunktion
let main () =
    let args = parseArgs (Environment.GetCommandLineArgs()[1..])

    log (sprintf "Starting sync: %s (%s)" args.Skill args.Direction) "INFO"

    let success =
        if args.Direction = "to-git" then
            syncToGit args.Skill args.DryRun
        else
            syncToClawhub args.Skill args.DryRun

    if not success then
        log "Sync failed" "ERROR"
        exit 1

    log "Sync completed" "INFO"

main ()
