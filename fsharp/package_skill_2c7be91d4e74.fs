// abstraction-provenance: {"artifact_sha256": "91e5a9c9f4101e057bd6ef0b86e0703fbabe2d04212f202ec519bbc252517ce8", "source_sha256": "f290101073ee6a167f46edadda164d2c88affc03c554135fe101a4e422c44c22", "target_language": "fsharp"}
// package_skill.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/package_skill.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/package_skill.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module PackageSkill

open System
open System.IO
open System.IO.Compression
open QuickValidate

let private isWithin (path: string) (root: string) =
    try
        let relPath = Path.GetRelativePath(root, path)
        not (relPath.StartsWith "..")
    with
    | :? ArgumentException -> false

let packageSkill (skillPath: string) (outputDir: string option) =
    let skillPath = Path.GetFullPath(skillPath)

    // Validate skill folder exists
    if not (Directory.Exists(skillPath)) then
        printfn "[ERROR] Skill folder not found: %s" skillPath
        None
    elif not (Directory.Exists(skillPath)) then
        printfn "[ERROR] Path is not a directory: %s" skillPath
        None
    else
        // Validate SKILL.md exists
        let skillMd = Path.Combine(skillPath, "SKILL.md")
        if not (File.Exists(skillMd)) then
            printfn "[ERROR] SKILL.md not found in %s" skillPath
            None
        else
            // Run validation before packaging
            printfn "Validating skill..."
            match validateSkill skillPath with
            | (false, message) ->
                printfn "[ERROR] Validation failed: %s" message
                printfn "   Please fix the validation errors before packaging."
                None
            | (true, message) ->
                printfn "[OK] %s\n" message

                // Determine output location
                let skillName = Path.GetFileName(skillPath)
                let outputPath = 
                    match outputDir with
                    | Some dir -> 
                        Directory.CreateDirectory(dir) |> ignore
                        dir
                    | None -> Directory.GetCurrentDirectory()

                let skillFilename = Path.Combine(outputPath, sprintf "%s.skill" skillName)

                let excludedDirs = set [".git"; ".svn"; ".hg"; "__pycache__"; "node_modules"]

                try
                    use zip = ZipFile.Open(skillFilename, ZipArchiveMode.Create)
                    
                    // Walk through the skill directory
                    let files = Directory.GetFiles(skillPath, "*", SearchOption.AllDirectories)
                    for filePath in files do
                        // Security: never follow or package symlinks.
                        let fileInfo = FileInfo(filePath)
                        if fileInfo.Attributes &&& FileAttributes.ReparsePoint <> FileAttributes.ReparsePoint then
                            let relParts = filePath.Substring(skillPath.Length + 1).Split(Path.DirectorySeparatorChar)
                            if not (Array.exists (fun part -> Set.contains part excludedDirs) relParts) then
                                let resolvedFile = Path.GetFullPath(filePath)
                                if not (isWithin resolvedFile skillPath) then
                                    printfn "[ERROR] File escapes skill root: %s" filePath
                                    None
                                else
                                    // If output lives under skill_path, avoid writing archive into itself.
                                    if String.Equals(resolvedFile, Path.GetFullPath(skillFilename), StringComparison.OrdinalIgnoreCase) then
                                        printfn "[WARN] Skipping output archive: %s" filePath
                                    else
                                        // Calculate the relative path within the zip.
                                        let relPath = Path.GetRelativePath(skillPath, filePath)
                                        let arcname = Path.Combine(skillName, relPath)
                                        zip.CreateEntryFromFile(filePath, arcname) |> ignore
                                        printfn "  Added: %s" arcname
                    
                    printfn "\n[OK] Successfully packaged skill to: %s" skillFilename
                    Some skillFilename
                with
                | ex ->
                    printfn "[ERROR] Error creating .skill file: %s" ex.Message
                    None

let main argv =
    if Array.length argv < 1 then
        printfn "Usage: package_skill.exe <path/to/skill-folder> [output-directory]"
        printfn "\nExample:"
        printfn "  package_skill.exe skills/public/my-skill"
        printfn "  package_skill.exe skills/public/my-skill ./dist"
        exit 1

    let skillPath = argv.[0]
    let outputDir = if Array.length argv > 1 then Some argv.[1] else None

    printfn "Packaging skill: %s" skillPath
    match outputDir with
    | Some dir -> printfn "   Output directory: %s" dir
    | None -> ()
    printfn ""

    match packageSkill skillPath outputDir with
    | Some _ -> exit 0
    | None -> exit 1

[<EntryPoint>]
let entryPoint args =
    main args
    0
