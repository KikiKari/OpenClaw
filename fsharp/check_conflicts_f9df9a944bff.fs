// abstraction-provenance: {"artifact_sha256": "973cb41700b32238c2f09042fc03d7958a4290108ffd489cc21a9e801a667c52", "source_sha256": "5d90ebcd250a3cb80a0de664d94397af7ec03343d9d9fa64a28a9a11ad880754", "target_language": "fsharp"}
// check_conflicts.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/sync-utils/scripts/check_conflicts.py
// auch in: OpenClaw@gateway2:skills/sync-utils/scripts/check_conflicts.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Check Conflicts - Erkennt Sync-Konflikte

open System
open System.IO
open System.Security.Cryptography
open System.Text

let CLAWHUB_DIR = Path.Combine("/home/openclaw/.openclaw/workspace/skills")
let GIT_DIR = Path.Combine("/home/openclaw/.openclaw/workspace/git/skills")

// Helper function to compute file hash (SHA256)
let getFileHash (filePath: string) =
    use sha256 = SHA256.Create()
    use stream = File.OpenRead(filePath)
    let hashBytes = sha256.ComputeHash(stream)
    let sb = StringBuilder()
    for b in hashBytes do
        sb.Append(b.ToString("x2")) |> ignore
    sb.ToString()

// Helper function to get all files recursively excluding .git directories
let getAllFiles (rootDir: string) =
    let rec traverse dir =
        seq {
            let dirInfo = DirectoryInfo(dir)
            if dirInfo.Name <> ".git" then
                for file in dirInfo.GetFiles() do
                    yield file.FullName
                for subDir in dirInfo.GetDirectories() do
                    yield! traverse subDir.FullName
        }
    traverse rootDir |> Seq.toList

let checkConflicts () =
    let conflicts = ResizeArray()

    // Alle Skills die in beiden Orten existieren
    let commonSkills = 
        if Directory.Exists(CLAWHUB_DIR) && Directory.Exists(GIT_DIR) then
            let clawhubSkills = 
                Directory.GetDirectories(CLAWHUB_DIR)
                |> Array.map Path.GetFileName
                |> Set.ofArray
            
            let gitSkills = 
                Directory.GetDirectories(GIT_DIR)
                |> Array.map Path.GetFileName
                |> Set.ofArray
            
            Set.intersect clawhubSkills gitSkills
            |> Set.toArray
            |> Array.sort
        else
            [||]

    printfn $"Prüfe {commonSkills.Length} Skills auf Konflikte...\n"

    for skill in commonSkills do
        let clawhubPath = Path.Combine(CLAWHUB_DIR, skill)
        let gitPath = Path.Combine(GIT_DIR, skill)

        // Alle Dateien vergleichen
        let skillConflicts = ResizeArray()

        // ClawHub Dateien
        let clawhubFilesMap =
            getAllFiles clawhubPath
            |> List.map (fun f -> 
                let relPath = f.Substring(clawhubPath.Length + 1).Replace("\\", "/")
                relPath, f)
            |> Map.ofList

        // Git Dateien
        let gitFilesMap =
            getAllFiles gitPath
            |> List.map (fun f -> 
                let relPath = f.Substring(gitPath.Length + 1).Replace("\\", "/")
                relPath, f)
            |> Map.ofList

        // Vergleiche gemeinsame Dateien
        let commonFiles = 
            Set.intersect (Map.keys clawhubFilesMap |> Set.ofSeq) (Map.keys gitFilesMap |> Set.ofSeq)

        for relPath in commonFiles do
            let clawhubFile = clawhubFilesMap.[relPath]
            let gitFile = gitFilesMap.[relPath]

            if getFileHash clawhubFile <> getFileHash gitFile then
                let clawhubModified = File.GetLastWriteTime(clawhubFile)
                let gitModified = File.GetLastWriteTime(gitFile)
                let newer = if clawhubModified > gitModified then "clawhub" else "git"

                skillConflicts.Add({
                    File = relPath
                    ClawHubModified = clawhubModified.ToString("yyyy-MM-dd HH:mm:ss")
                    GitModified = gitModified.ToString("yyyy-MM-dd HH:mm:ss")
                    Newer = newer
                })

        if skillConflicts.Count > 0 then
            conflicts.Add({
                Skill = skill
                Conflicts = skillConflicts.ToArray()
            })

    // Ausgabe
    if conflicts.Count > 0 then
        printfn "⚠️  KONFLIKTE GEFUNDEN:"
        printfn "================================================================================"
        
        for conflict in conflicts do
            printfn $"\n📦 Skill: {conflict.Skill}"
            printfn "----------------------------------------"
            
            for fileConflict in conflict.Conflicts do
                printfn $"  📄 {fileConflict.File}"
                printfn $"     ClawHub: {fileConflict.ClawHubModified}"
                printfn $"     Git:     {fileConflict.GitModified}"
                printfn $"     Neuer:   {fileConflict.Newer.ToUpper()}"
                printfn ""
        
        printfn "================================================================================"
        printfn $"Gesamt: {conflicts.Count} Skills mit Konflikten"
        printfn "\nNutze 'sync_utils/scripts/resolve_conflict.py' zum Auflösen."
    else
        printfn "✅ Keine Konflikte gefunden!"
        printfn "Alle gemeinsamen Skills sind synchron."

type ConflictRecord = {
    File: string
    ClawHubModified: string
    GitModified: string
    Newer: string
}

type SkillConflict = {
    Skill: string
    Conflicts: ConflictRecord[]
}

[<EntryPoint>]
let main argv =
    checkConflicts()
    0
