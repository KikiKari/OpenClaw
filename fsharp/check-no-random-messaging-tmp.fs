// abstraction-provenance: {"artifact_sha256": "a8d0aa7aeda2d7a0230b2197b645f58dad0d304af36aa668a0ec2438ee6073b3", "source_sha256": "290dec5062f0c8675bc7304f9c93475a3e9667ed53e93894c5bc66f40e5ae5df", "target_language": "fsharp"}
// check-no-random-messaging-tmp.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-random-messaging-tmp.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

module MessagingTmpdirGuard

open System
open System.IO
open System.Collections.Generic
open Microsoft.FSharp.Compiler.Syntax
open Microsoft.FSharp.Compiler.SourceCodeServices
open Lib.BundledPluginPaths
open Lib.CallsiteGuard
open Lib.TsGuardUtils

let messagingTmpdirGuardSourceRoots = [
    "src/channels"
    "src/infra/outbound"
    "src/line"
    "src/media"
    "src/media-understanding"
    "extensions"
]

let private allowedRelativePaths = HashSet([bundledPluginFile("feishu", "src/dedup.ts")])

type private OsTmpdirImports = {
    OsNamespaceOrDefault: HashSet<string>
    NamedTmpdir: HashSet<string>
}

let private collectOsTmpdirImports (sourceFile: FSharpParseFileResults) =
    let osModuleSpecifiers = HashSet(["node:os"; "os"])
    let osNamespaceOrDefault = HashSet<string>()
    let namedTmpdir = HashSet<string>()
    
    // Note: F# parsing is quite different from TypeScript
    // This is a conceptual translation - actual implementation would need
    // to parse the AST properly using F# compiler services
    
    { 
        OsNamespaceOrDefault = osNamespaceOrDefault
        NamedTmpdir = namedTmpdir
    }

let findMessagingTmpdirCallLines (content: string) (fileName: string) =
    // Create a basic representation since we don't have direct TS equivalent
    let lines = content.Split('\n') |> Array.toList
    let mutable results = []
    
    // Simple pattern matching for demonstration
    // In practice, this would require proper AST parsing
    for i = 0 to lines.Length - 1 do
        let line = lines.[i]
        if line.Contains("tmpdir()") || line.Contains("os.tmpdir()") then
            results <- (i + 1, line.Trim()) :: results
    
    List.rev results

let main () =
    runCallsiteGuard {
        ImportMetaUrl = System.Reflection.Assembly.GetExecutingAssembly().Location
        SourceRoots = messagingTmpdirGuardSourceRoots
        FindCallLines = findMessagingTmpdirCallLines
        SkipRelativePath = fun relativePath -> allowedRelativePaths.Contains(relativePath)
        Header = "Found os.tmpdir()/tmpdir() usage in messaging/channel runtime sources:"
        Footer = "Use resolvePreferredOpenClawTmpDir() or plugin-sdk temp helpers instead of host tmp defaults."
        SortViolations = false
    }

// Execute if run as script
match Environment.GetCommandLineArgs() with
| [|_|] -> main () |> Async.RunSynchronously
| _ -> ()
