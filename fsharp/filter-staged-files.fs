// abstraction-provenance: {"artifact_sha256": "b829d9117d47b23e84a02ef2de0d953523446af99c613f70863d62c5bb871c6a", "source_sha256": "bf11781342e249f3bb5e5746f94668968b3fed5b83b099b77d5a9bb8ec38b713", "target_language": "fsharp"}
// filter-staged-files.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/pre-commit/filter-staged-files.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System.IO
open System.Text

[<EntryPoint>]
let main argv =
    let mode = argv.[1]
    let rawArgs = Array.skip 2 argv
    let files = 
        if rawArgs.[0] = "--" then
            Array.skip 1 rawArgs
        else
            rawArgs

    if mode <> "lint" && mode <> "format" then
        Console.Error.WriteLine $"usage: filter-staged-files.mjs <lint|format> -- <files...>"
        Environment.Exit 2

    let lintExts = HashSet([|".ts"; ".tsx"; ".js"; ".jsx"; ".mjs"; ".cjs"|])
    let formatExts = HashSet([|".ts"; ".tsx"; ".js"; ".jsx"; ".mjs"; ".cjs"; ".json"; ".md"; ".mdx"|])
    let formatIgnoredPaths = HashSet([|"src/canvas-host/a2ui/a2ui.bundle.js"|])

    let shouldSelect filePath =
        let ext = Path.GetExtension filePath |> System.String.ToLowerInvariant
        if mode = "lint" then
            lintExts.Contains ext
        elif formatIgnoredPaths.Contains filePath then
            false
        else
            formatExts.Contains ext

    for file in files do
        if shouldSelect file then
            Console.Out.Write file
            Console.Out.Write "\0"

    0
