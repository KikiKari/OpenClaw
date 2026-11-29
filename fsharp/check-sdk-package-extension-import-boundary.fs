// abstraction-provenance: {"artifact_sha256": "788f824ccd224613c888f642b07c351249757845d40ee4984bc518a088d3bb04", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "fsharp"}
// check-sdk-package-extension-import-boundary.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

module CheckSdkPackageExtensionImportBoundary

open System
open System.IO
open System.Text.Json
open FSharp.Compiler.Syntax
open FSharp.Compiler.Text
open Lib.BundledPluginPaths
open Lib.GuardInventoryUtils
open Lib.TsGuardUtils

let repoRoot = Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))
let scanRoots = resolveSourceRoots repoRoot ["src/plugin-sdk"; "packages"]
let mutable cachedInventoryPromise: Async<GuardInventoryEntry list> option = None

let compareEntries (left: GuardInventoryEntry) (right: GuardInventoryEntry) =
    let fileComparison = String.compare left.file right.file
    if fileComparison <> 0 then fileComparison
    else
        let lineComparison = left.line - right.line
        if lineComparison <> 0 then lineComparison
        else
            let kindComparison = String.compare left.kind right.kind
            if kindComparison <> 0 then kindComparison
            else String.compare left.specifier right.specifier

let classifyResolvedExtensionReason (kind: string) =
    let verb =
        match kind with
        | "export" -> "re-exports"
        | "dynamic-import" -> "dynamically imports"
        | _ -> "imports"
    sprintf "%s bundled plugin file from sdk/package boundary" verb

let shouldSkipFile (filePath: string) =
    let relativeFile = normalizeRepoPath repoRoot filePath
    relativeFile.StartsWith("packages/plugin-sdk/dist/")

let shouldParseSource (source: string) =
    source.Contains(BUNDLED_PLUGIN_PATH_PREFIX)

let scanImportBoundaryViolations (sourceFile: ParsedInput) (filePath: string) =
    let entries = ResizeArray<GuardInventoryEntry>()
    let relativeFile = normalizeRepoPath repoRoot filePath
    
    visitModuleSpecifiers sourceFile (fun kind specifier specifierNode ->
        let resolvedPath = resolveRepoSpecifier repoRoot specifier filePath
        if resolvedPath.IsSome && resolvedPath.Value.StartsWith(BUNDLED_PLUGIN_PATH_PREFIX) then
            entries.Add({
                file = relativeFile
                line = toLine sourceFile specifierNode
                kind = kind
                specifier = specifier
                resolvedPath = resolvedPath.Value
                reason = classifyResolvedExtensionReason kind
            })
    )
    
    entries |> Seq.toList

let collectSdkPackageExtensionImportBoundaryInventory () =
    match cachedInventoryPromise with
    | Some promise -> promise
    | None ->
        let promise = async {
            let! files = collectTypeScriptFilesFromRoots scanRoots
            let filteredFiles = 
                files
                |> List.filter (fun filePath -> not (shouldSkipFile filePath))
                |> List.sortBy (fun filePath -> normalizeRepoPath repoRoot filePath)
            
            return! collectTypeScriptInventory {
                files = filteredFiles
                compareEntries = compareEntries
                collectEntries = scanImportBoundaryViolations
                shouldParseSource = shouldParseSource
            }
        }
        cachedInventoryPromise <- Some promise
        promise

let formatInventoryHuman (inventory: GuardInventoryEntry list) =
    if List.isEmpty inventory then
        "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found."
    else
        let lines = ResizeArray<string>()
        lines.Add("Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files")
        lines.Add("SDK/package extension import boundary inventory:")
        
        let mutable activeFile = ""
        for entry in inventory do
            if entry.file <> activeFile then
                activeFile <- entry.file
                lines.Add(activeFile)
            lines.Add(sprintf "  - line %d [%s] %s" entry.line entry.kind entry.reason)
            lines.Add(sprintf "    specifier: %s" entry.specifier)
            lines.Add(sprintf "    resolved: %s" entry.resolvedPath)
        
        String.Join("\n", lines)

let main (argv: string array) (io: IOStreams option) =
    async {
        let streams = defaultArg io { stdout = Console.Out; stderr = Console.Error }
        let json = Array.contains "--json" argv
        let! inventory = collectSdkPackageExtensionImportBoundaryInventory ()
        
        if json then
            let jsonContent = JsonSerializer.Serialize(inventory, JsonSerializerOptions(WriteIndented = true))
            writeLine streams.stdout jsonContent
        else
            writeLine streams.stdout (formatInventoryHuman inventory)
            let statusMessage = 
                if List.isEmpty inventory then "Boundary is clean." 
                else "Boundary has violations."
            writeLine streams.stdout statusMessage
        
        return if List.isEmpty inventory then 0 else 1
    }

// Run as script entry point would be handled by the build system or CLI runner
// runAsScript(import.meta.url, main);
