// abstraction-provenance: {"artifact_sha256": "295ad92457ae7f6f56d25781a48cd7a9d4d83b9326108956136a279cf6b7641e", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "fsharp"}
// check-web-fetch-provider-boundaries.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

module CheckWebFetchProviderBoundaries

open System
open System.IO
open System.Text.Json
open System.Text.RegularExpressions

let repoRoot = Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))
let scanExtensions = set [".ts"; ".js"; ".mjs"; ".cjs"]
let ignoredDirNames = set [".artifacts"; ".git"; ".turbo"; "build"; "coverage"; "dist"; "extensions"; "node_modules"]
let allowedFiles = set [
    "src/agents/tools/web-fetch.test-harness.ts"
    "src/config/legacy-web-fetch.ts"
    "src/config/zod-schema.agent-runtime.ts"
    "src/secrets/target-registry-data.ts"
]
let suspiciousPatterns = [
    Regex("fetchFirecrawlContent")
    Regex("firecrawl-fetch-provider\\.js")
    Regex("createFirecrawlWebFetchProvider")
    Regex("providerId:\\s*\"firecrawl\"")
    Regex("provider:\\s*\"firecrawl\"")
    Regex("id:\\s*\"firecrawl\"")
]

type Violation = {
    file: string
    line: int
    reason: string
}

let collectSourceFileContents (repoRoot: string) (scanRoots: string list) (scanExtensions: Set<string>) (ignoredDirNames: Set<string>) =
    let files = ResizeArray<string>()
    for root in scanRoots do
        let fullPath = Path.Combine(repoRoot, root)
        if Directory.Exists(fullPath) then
            let rec traverse dir =
                for subdir in Directory.GetDirectories(dir) do
                    let dirName = Path.GetFileName(subdir)
                    if not (ignoredDirNames.Contains(dirName)) then
                        traverse subdir
                for file in Directory.GetFiles(dir) do
                    let ext = Path.GetExtension(file)
                    if scanExtensions.Contains(ext) then
                        files.Add(file)
            traverse fullPath
    files.ToArray()
    |> Array.map (fun file ->
        let relativeFile = file.Substring(repoRoot.Length + 1).Replace("\\", "/")
        let content = File.ReadAllText(file)
        (relativeFile, content))

let collectWebFetchProviderBoundaryViolations () =
    async {
        let files = collectSourceFileContents repoRoot ["src"] scanExtensions ignoredDirNames
        let violations = ResizeArray<Violation>()
        for (relativeFile, content) in files do
            if not (allowedFiles.Contains(relativeFile) || relativeFile.Contains(".test.")) then
                let lines = content.Split([|"\r\n"; "\n"|], StringSplitOptions.None)
                for i = 0 to lines.Length - 1 do
                    let line = lines.[i]
                    if (line.Contains("firecrawl") || line.Contains("Firecrawl")) then
                        if suspiciousPatterns |> List.exists (fun pattern -> pattern.IsMatch(line)) then
                            violations.Add({
                                file = relativeFile
                                line = i + 1
                                reason = "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic"
                            })
        return 
            violations
            |> Seq.sortBy (fun v -> v.file, v.line)
            |> Seq.toArray
    }

let writeOutput (writer: TextWriter) (content: string) =
    writer.Write(content)

let main (argv: string array) (stdoutWriter: TextWriter option) (stderrWriter: TextWriter option) =
    async {
        let json = Array.contains "--json" argv
        let! violations = collectWebFetchProviderBoundaryViolations()
        
        if json then
            let options = JsonSerializerOptions(WriteIndented = true)
            let jsonContent = JsonSerializer.Serialize(violations, options) + "\n"
            match stdoutWriter with
            | Some writer -> writeOutput writer jsonContent
            | None -> Console.Write(jsonContent)
        elif violations.Length > 0 then
            for violation in violations do
                let errorLine = $"{violation.file}:{violation.line} {violation.reason}\n"
                match stderrWriter with
                | Some writer -> writeOutput writer errorLine
                | None -> Console.Error.Write(errorLine)
        
        return if violations.Length = 0 then 0 else 1
    }

// Entry point when running as script
[<EntryPoint>]
let entryPoint argv =
    let task = main argv None None
    let result = Async.RunSynchronously(task)
    if result <> 0 then Environment.Exit(result)
    0
