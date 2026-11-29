// abstraction-provenance: {"artifact_sha256": "8be40626b502dc5211f4edc03b21b9b440148b27fb7b619d6985a18b1354842f", "source_sha256": "b77d7ac77e305afea60b0aa9579426471649732bc9d7cb3bce3f14575d0d0bb6", "target_language": "fsharp"}
// check-no-raw-window-open.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-window-open.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

module CheckNoRawWindowOpen

open System
open System.IO
open System.Collections.Generic
open Microsoft.FSharp.Compiler.Ast
open Microsoft.FSharp.Compiler.SourceCodeServices

let repoRoot = 
    let exePath = System.Reflection.Assembly.GetExecutingAssembly().Location
    let dir = Path.GetDirectoryName(exePath)
    // Navigate up from bin/Debug or bin/Release to repo root
    Path.GetDirectoryName(Path.GetDirectoryName(Path.GetDirectoryName(dir)))

let uiSourceDir = Path.Combine(repoRoot, "ui", "src", "ui")
let allowedCallsites = HashSet([Path.Combine(uiSourceDir, "open-external-url.ts")])

// Note: F# doesn't have exact equivalent of TypeScript's AST traversal
// This is a simplified approximation using string-based checking
// since proper TypeScript AST parsing would require external libraries

let isRawWindowOpenCall (line: string) =
    let trimmed = line.Trim()
    (trimmed.Contains("window.open(") || trimmed.Contains("globalThis.open(")) &&
    not (trimmed.Contains("openExternalUrlSafe("))

let findRawWindowOpenLines (content: string) (fileName: string) =
    content.Split('\n')
    |> Array.mapi (fun i line -> (i + 1, line))
    |> Array.filter (fun (_, line) -> isRawWindowOpenCall line)
    |> Array.map fst
    |> List.ofArray

let collectTypeScriptFiles (dir: string) =
    let rec collect acc currentDir =
        let files = Directory.GetFiles(currentDir, "*.ts")
        let filteredFiles = files |> Array.filter (fun f -> not (f.EndsWith(".d.ts")))
        let acc' = Array.append acc filteredFiles
        let subdirs = Directory.GetDirectories(currentDir)
        Array.fold collect acc' subdirs
    collect [||] dir

async {
    let files = collectTypeScriptFiles uiSourceDir
    let violations = ResizeArray<string>()
    
    for filePath in files do
        if not (allowedCallsites.Contains(filePath)) then
            let content = File.ReadAllText(filePath)
            let lines = findRawWindowOpenLines content filePath
            for line in lines do
                let relPath = Path.GetRelativePath(repoRoot, filePath)
                violations.Add(sprintf "%s:%d" relPath line)
    
    if violations.Count > 0 then
        Console.Error.WriteLine("Found raw window.open usage outside safe helper:")
        for violation in violations do
            Console.Error.WriteLine("- " + violation)
        Console.Error.WriteLine("Use openExternalUrlSafe(...) from ui/src/ui/open-external-url.ts instead.")
        Environment.Exit(1)
}
|> Async.RunSynchronously
