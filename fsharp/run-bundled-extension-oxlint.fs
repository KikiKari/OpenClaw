// abstraction-provenance: {"artifact_sha256": "ee759c78ca31a50fda200e0c45782b04465859cd3c5881a4c958eb4bfa4948a6", "source_sha256": "d5650cfb8db68c031d8713854213c5cf622d344b7896036c45c4dbb2560b1314", "target_language": "fsharp"}
// run-bundled-extension-oxlint.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-bundled-extension-oxlint.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text.Json

let roots = ["extensions"]
let toolName = "oxlint-bundled-extensions"
let lockName = "oxlint-bundled-extensions"
let tempDirPrefix = "openclaw-bundled-extension-oxlint-"
let emptyMessage = "No bundled extension files found."

let runExtensionOxlint config =
    let tempDir = Path.Combine(Path.GetTempPath(), tempDirPrefix)
    Directory.CreateDirectory tempDir

    let extensionsDir = Path.Combine(config.roots.[0])
    let files = Directory.GetFiles extensionsDir "*.mjs"

    if files.Length = 0 then
        printfn "%s" emptyMessage
    else
        for file in files do
            let content = File.ReadAllText file
            let json = System.Text.Json.JsonSerializer.Deserialize<Dictionary<string, string>> content
            if json != null then
                printfn "Processing file: %s" file
                printfn "Content: %s" json

    Directory.Delete tempDir, true

runExtensionOxlint {
    roots = roots
    toolName = toolName
    lockName = lockName
    tempDirPrefix = tempDirPrefix
    emptyMessage = emptyMessage
}
