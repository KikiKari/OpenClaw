// abstraction-provenance: {"artifact_sha256": "3bdd64722313359a78ea834387e21410c2dd273b2d1b603e41a3f51b89658405", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "fsharp"}
// check-test-helper-extension-import-boundary.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

module CheckTestHelperExtensionImportBoundary

open System
open System.IO
open System.Text.Json
open FSharp.Compiler.Syntax
open FSharp.Compiler.Text
open Lib.BundledPluginPaths
open Lib.GuardInventoryUtils
open Lib.TypeScriptUtils

let private repoRoot = Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))
let private scanRoots = resolveSourceRoots repoRoot ["test/helpers"]
let mutable private cachedInventoryPromise: Async<GuardInventoryEntry[]> option = None

let private compareEntries (left: GuardInventoryEntry) (right: GuardInventoryEntry) =
    match String.compare left.File right.File with
    | 0 -> 
        match left.Line.CompareTo(right.Line) with
        | 0 -> 
            match String.compare left.Kind right.Kind with
            | 0 -> String.compare left.Specifier right.Specifier
            | kindCmp -> kindCmp
        | lineCmp -> lineCmp
    | fileCmp -> fileCmp

let private classifyResolvedExtensionReason (kind: string) =
    let verb = 
        match kind with
        | "export" -> "re-exports"
        | "dynamic-import" -> "dynamically imports"
        | _ -> "imports"
    sprintf "%s bundled plugin file from test helper boundary" verb

let private scanImportBoundaryViolations (sourceFile: ParsedInput) (filePath: string) =
    let entries = ResizeArray<GuardInventoryEntry>()
    let relativeFile = normalizeRepoPath repoRoot filePath
    
    visitModuleSpecifiers sourceFile (fun kind specifier specifierNode ->
        let resolvedPath = resolveRepoSpecifier repoRoot specifier filePath
        if resolvedPath <> null && resolvedPath.StartsWith(BUNDLED_PLUGIN_PATH_PREFIX) then
            entries.Add({
                File = relativeFile
                Line = toLine sourceFile specifierNode
                Kind = kind
                Specifier = specifier
                ResolvedPath = resolvedPath
                Reason = classifyResolvedExtensionReason kind
            })
    )
    
    entries.ToArray()

let collectTestHelperExtensionImportBoundaryInventory () =
    async {
        match cachedInventoryPromise with
        | Some promise -> return! promise
        | None ->
            let promise = async {
                let! files = collectTypeScriptFilesFromRoots scanRoots
                let sortedFiles = 
                    files 
                    |> Array.sortWith (fun left right -> 
                        let leftNorm = normalizeRepoPath repoRoot left
                        let rightNorm = normalizeRepoPath repoRoot right
                        String.compare leftNorm rightNorm)
                
                return! collectTypeScriptInventory {
                    Files = sortedFiles
                    CompareEntries = compareEntries
                    CollectEntries = fun sourceFile filePath ->
                        async { return scanImportBoundaryViolations sourceFile filePath }
                }
            }
            
            cachedInventoryPromise <- Some promise
            try
                return! promise
            with ex ->
                cachedInventoryPromise <- None
                return raise ex
    }

let private formatInventoryHuman (inventory: GuardInventoryEntry[]) =
    if inventory.Length = 0 then
        "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found."
    else
        let lines = ResizeArray<string>()
        lines.Add("Rule: test/helpers/** must not import bundled plugin files directly")
        lines.Add("Test-helper extension import boundary inventory:")
        
        let mutable activeFile = ""
        for entry in inventory do
            if entry.File <> activeFile then
                activeFile <- entry.File
                lines.Add(activeFile)
            lines.Add(sprintf "  - line %d [%s] %s" entry.Line entry.Kind entry.Reason)
            lines.Add(sprintf "    specifier: %s" entry.Specifier)
            lines.Add(sprintf "    resolved: %s" entry.ResolvedPath)
        
        String.Join("\n", lines)

type IOStreams = {
    stdout: TextWriter
    stderr: TextWriter
}

let main (argv: string[]) (io: IOStreams option) =
    async {
        let streams = defaultArg io { stdout = Console.Out; stderr = Console.Error }
        let json = Array.contains "--json" argv
        let! inventory = collectTestHelperExtensionImportBoundaryInventory()
        
        if json then
            let jsonStr = JsonSerializer.Serialize(inventory, JsonSerializerOptions(WriteIndented = true))
            do! streams.stdout.WriteLineAsync(jsonStr) |> Async.AwaitTask
        else
            do! streams.stdout.WriteLineAsync(formatInventoryHuman inventory) |> Async.AwaitTask
            let statusMsg = if inventory.Length = 0 then "Boundary is clean." else "Boundary has violations."
            do! streams.stdout.WriteLineAsync(statusMsg) |> Async.AwaitTask
        
        return if inventory.Length = 0 then 0 else 1
    }

// Entry point would be handled by build system or separate script execution wrapper
// Similar to how runAsScript works in the JS version
