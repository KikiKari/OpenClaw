// abstraction-provenance: {"artifact_sha256": "82855ace2e1862ad57ff78e2362f6d7d8065b45c2ca8df615f16edbe3e0273f0", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "fsharp"}
// check-src-extension-import-boundary.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

module CheckSrcExtensionImportBoundary

open System
open System.IO
open System.Text.Json
open FSharp.Compiler.Syntax
open FSharp.Compiler.Text
open Lib.BundledPluginPaths
open Lib.GuardInventoryUtils
open Lib.TsGuardUtils

let private repoRoot = 
    Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))

let private scanRoots = 
    resolveSourceRoots repoRoot ["src"]

let mutable private cachedInventoryPromise: Async<obj> option = None

let private compareEntries (left: obj) (right: obj) =
    // This would need proper type definitions for the entry objects
    // Placeholder implementation as the exact types aren't specified
    0

let private classifyResolvedExtensionReason kind =
    let verb = 
        match kind with
        | "export" -> "re-exports"
        | "dynamic-import" -> "dynamically imports"
        | _ -> "imports"
    sprintf "%s bundled plugin file from src boundary" verb

let private shouldSkipFile filePath =
    let relativeFile = normalizeRepoPath repoRoot filePath
    relativeFile.EndsWith(".test.ts") ||
    relativeFile.EndsWith(".test.tsx") ||
    relativeFile.EndsWith(".e2e.test.ts") ||
    relativeFile.EndsWith(".e2e.test.tsx")

let private shouldParseSource source =
    source.Contains(BUNDLED_PLUGIN_PATH_PREFIX)

let private scanImportBoundaryViolations sourceFile filePath =
    let entries = ResizeArray()
    let relativeFile = normalizeRepoPath repoRoot filePath
    
    visitModuleSpecifiers sourceFile (fun kind specifier specifierNode ->
        let resolvedPath = resolveRepoSpecifier repoRoot specifier filePath
        if resolvedPath <> null && resolvedPath.StartsWith(BUNDLED_PLUGIN_PATH_PREFIX) then
            entries.Add({
                file = relativeFile
                line = toLine sourceFile specifierNode
                kind = kind
                specifier = specifier
                resolvedPath = resolvedPath
                reason = classifyResolvedExtensionReason kind
            })
    )
    
    entries |> Seq.toList

let collectSrcExtensionImportBoundaryInventory () =
    async {
        match cachedInventoryPromise with
        | Some promise -> return! promise
        | None ->
            let promise = async {
                let! files = collectTypeScriptFilesFromRoots scanRoots
                let filteredFiles = 
                    files 
                    |> List.filter (fun filePath -> not (shouldSkipFile filePath))
                    |> List.sortWith (fun left right -> 
                        let leftNorm = normalizeRepoPath repoRoot left
                        let rightNorm = normalizeRepoPath repoRoot right
                        compare leftNorm rightNorm)
                
                return! collectTypeScriptInventory {
                    ts = Unchecked.defaultof<obj> // TypeScript compiler placeholder
                    files = filteredFiles
                    compareEntries = compareEntries
                    collectEntries = fun sourceFile filePath -> 
                        scanImportBoundaryViolations sourceFile filePath |> Async.singleton
                    shouldParseSource = shouldParseSource
                }
            }
            
            cachedInventoryPromise <- Some promise
            
            try
                return! promise
            with
            | ex ->
                cachedInventoryPromise <- None
                return raise ex
    }

let private formatInventoryHuman inventory =
    if List.isEmpty inventory then
        "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found."
    else
        let lines = ResizeArray()
        lines.Add("Rule: production src/** must not import bundled plugin files")
        lines.Add("Src extension import boundary inventory:")
        
        let mutable activeFile = ""
        for entry in inventory do
            if entry.file <> activeFile then
                activeFile <- entry.file
                lines.Add(activeFile)
            lines.Add(sprintf "  - line %d [%s] %s" entry.line entry.kind entry.reason)
            lines.Add(sprintf "    specifier: %s" entry.specifier)
            lines.Add(sprintf "    resolved: %s" entry.resolvedPath)
        
        String.Join("\n", lines)

let main (argv: string[]) (io: Streams option) =
    async {
        let streams = 
            match io with
            | Some s -> s
            | None -> { stdout = Console.Out; stderr = Console.Error }
            
        let json = Array.contains "--json" argv
        let! inventory = collectSrcExtensionImportBoundaryInventory()
        
        if json then
            let jsonOptions = JsonSerializerOptions(WriteIndented = true)
            let json = JsonSerializer.Serialize(inventory, jsonOptions)
            writeLine streams.stdout json
        else
            writeLine streams.stdout (formatInventoryHuman inventory)
            let statusMessage = 
                if List.isEmpty inventory then 
                    "Boundary is clean." 
                else 
                    "Boundary has violations."
            writeLine streams.stdout statusMessage
        
        return if List.isEmpty inventory then 0 else 1
    }

// Execute if running as script
match System.Environment.GetCommandLineArgs() with
| args -> 
    let argv = args |> Array.skip 1
    main argv None |> Async.RunSynchronously |> ignore
