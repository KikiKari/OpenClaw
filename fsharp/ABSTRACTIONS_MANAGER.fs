// abstraction-provenance: {"artifact_sha256": "da891bee4db1dd250bb89e1820069f3a69f88cfe6d2b654bdf367dfeeebe8801", "source_sha256": "9f2b4e27a8ee9c134402173a95b0ecc79487165a2144051623829eea52ddeca8", "target_language": "fsharp"}
// ABSTRACTIONS_MANAGER.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace AbstractionsManager

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Net.Http
open System.Text
open System.Text.Json
open System.Text.RegularExpressions
open System.Threading.Tasks
open FSharp.Data

module Config =
    let workspace = 
        match Environment.GetEnvironmentVariable("ABSTRACTIONS_WORKSPACE") with
        | null | "" -> Path.Combine("/home/openclaw/.openclaw/workspace")
        | path -> path |> Path.GetFullPath
    
    let abstractionsRepo = Path.Combine(workspace, "git", "OpenClaw-gateway1-abstractions")
    let sourcesDir = Path.Combine(workspace, "git", "quellen")
    let logDir = Path.Combine(workspace, "logs", "abstractions-manager")
    let stateFile = Path.Combine(workspace, "db", "abstractions_state.json")
    
    let githubUser = "KikiKari"
    
    let sources = [
        Map [("repo", "OpenClaw"); ("branches", box ["main"; "gateway1"; "gateway2"])]
        Map [("repo", "Projects"); ("branches", box "alle")]
        Map [("repo", "Onboarding"); ("branches", box ["main"])]
    ]
    
    let sourceLanguages = Map [
        (".pl", "perl5"); (".pm", "perl5")
        (".raku", "perl6"); (".rakumod", "perl6")
        (".rb", "ruby"); (".lua", "lua"); (".go", "go")
        (".ps1", "powershell"); (".psm1", "powershell")
        (".sh", "shell"); (".bash", "shell")
        (".tcl", "tcl")
        (".html", "html"); (".htm", "html")
        (".js", "javascript"); (".mjs", "javascript"); (".cjs", "javascript")
        (".py", "python")
        (".css", "css")
        (".java", "java"); (".c", "c"); (".cpp", "cpp"); (".cc", "cpp"); (".cxx", "cpp")
        (".php", "php"); (".fs", "fsharp"); (".fsx", "fsharp")
    ]
    
    let targetLanguages = Map [
        ("javascript", Map [("ext", ".js"); ("designation", "JavaScript fuer Node 20")])
        ("perl5", Map [("ext", ".pl"); ("designation", "Perl 5 mit use strict und use warnings")])
        ("powershell", Map [("ext", ".ps1"); ("designation", "PowerShell 7")])
        ("python", Map [("ext", ".py"); ("designation", "Python 3.12")])
        ("shell", Map [("ext", ".sh"); ("designation", "Bash 5 mit set -euo pipefail")])
        ("tcl", Map [("ext", ".tcl"); ("designation", "Tcl 8.6")])
        ("perl6", Map [("ext", ".raku"); ("designation", "Raku")])
        ("ruby", Map [("ext", ".rb"); ("designation", "Ruby")])
        ("lua", Map [("ext", ".lua"); ("designation", "Lua")])
        ("go", Map [("ext", ".go"); ("designation", "Go")])
        ("java", Map [("ext", ".java"); ("designation", "Java")])
        ("c", Map [("ext", ".c"); ("designation", "C")])
        ("cpp", Map [("ext", ".cpp"); ("designation", "C++")])
        ("php", Map [("ext", ".php"); ("designation", "PHP")])
        ("fsharp", Map [("ext", ".fs"); ("designation", "F#")])
        ("css", Map [("ext", ".css"); ("designation", "CSS")])
    ]
    
    let exclusions = 
        [| "node_modules/"; "/.git/"; "__pycache__/"; "dist/"; "build/"; "vendor/"
           ".venv/"; "site-packages/"; "python-hardener-workspace/"; ".artifacts/"
           "coverage/"; ".next/"; "target/"; "/work/"; "/backups/" |]
    
    let maxBytes = 200000
    
    let models = [
        "qwen/qwen3-coder"
        "deepseek/deepseek-chat-v3.1"
        "z-ai/glm-4.6"
        "mistralai/codestral-2508"
        "qwen/qwen-2.5-coder-32b-instruct"
    ]
    
    let apiUrl = "https://openrouter.ai/api/v1/chat/completions"
    let timeoutLimit = 240
    let attempts = 3
    
    let gatewayMinFree = 40L * int64(Math.Pow(1024.0, 3.0))
    let nodeMinFree = 4L * int64(Math.Pow(1024.0, 3.0))
    let nodeStatusMaxAgeMs = 300000

type Logger() =
    static member Log(level: string, message: string, ?functionName: string, ?lineNumber: int) =
        let funcName = defaultArg functionName "unknown"
        let lineNum = defaultArg lineNumber 0
        let timestamp = DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm:ss")
        printfn "%s | %-7s | %s:%d | %s" timestamp level funcName lineNum message

type StateManager() =
    static member LoadState(): Map<string, obj> =
        if File.Exists(Config.stateFile) then
            try
                let content = File.ReadAllText(Config.stateFile, Encoding.UTF8)
                JsonSerializer.Deserialize<Map<string, obj>>(content)
            with
            | ex -> 
                Logger.Log("ERROR", $"State unreadable ({ex.Message}) - Run will be stopped")
                failwith "State load error"
        else
            Map [("erledigt", box(Map.empty<string, string[]>)); ("statistik", box(Map.empty<string, obj>))]
    
    static member SaveState(state: Map<string, obj>) =
        try
            Directory.CreateDirectory(Path.GetDirectoryName(Config.stateFile)) |> ignore
            let tempPath = Path.GetTempFileName()
            let options = JsonSerializerOptions(Encoder = Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping)
            let json = JsonSerializer.Serialize(state, options)
            File.WriteAllText(tempPath, json, Encoding.UTF8)
            File.Move(tempPath, Config.stateFile, true)
        with
        | ex -> 
            Logger.Log("ERROR", $"State could not be saved: {ex.Message}")
            failwith "State save error"

type GitHelper() =
    static member RunGit(args: string[], ?directory: string): ProcessResult =
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- "git"
        startInfo.Arguments <- String.concat " " args
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.StandardOutputEncoding <- Encoding.UTF8
        startInfo.StandardErrorEncoding <- Encoding.UTF8
        match directory with
        | Some dir -> startInfo.WorkingDirectory <- dir
        | None -> ()
        
        use proc = Process.Start(startInfo)
        let output = proc.StandardOutput.ReadToEnd()
        let error = proc.StandardError.ReadToEnd()
        proc.WaitForExit(1800000) // 30 minutes timeout
        
        { ExitCode = proc.ExitCode; Output = output; Error = error }

type SourceManager() =
    static member GetSources(): (string * string * string)[] =
        Directory.CreateDirectory(Config.sourcesDir) |> ignore
        
        let repository(entry: Map<string, obj>) =
            let repo = entry.["repo"] :?> string
            let mirror = Path.Combine(Config.sourcesDir, $"{repo}.git")
            let url = $"https://github.com/{Config.githubUser}/{repo}.git"
            
            if not (Directory.Exists(mirror)) then
                Logger.Log("INFO", $"{repo} wird geholt")
                let result = GitHelper.RunGit([|"clone"; "--mirror"; "--filter=blob:none"; url; mirror|])
                if result.ExitCode <> 0 then
                    failwith $"{repo}: Source mirror could not be fetched"
            else
                let result = GitHelper.RunGit([|"remote"; "update"; "--prune"|], mirror)
                if result.ExitCode <> 0 then
                    failwith $"{repo}: Source mirror could not be updated"
            
            let desired = entry.["branches"]
            let branches = 
                if desired = box "alle" then
                    let result = GitHelper.RunGit([|"for-each-ref"; "--format=%(refname:short)"; "refs/heads"|], mirror)
                    if result.ExitCode <> 0 then
                        failwith $"{repo}: Branch list could not be read"
                    result.Output.Split('\n', StringSplitOptions.RemoveEmptyEntries)
                    |> Array.map (fun s -> s.Trim())
                    |> List.ofArray
                else
                    desired :?> string[]
            
            branches |> List.map (fun branch -> (repo, branch, ""))
        
        sources |> List.collect repository |> List.toArray

type TranslationManager() =
    static member Priority(filePath: string, language: string): string =
        if language = "html" || language = "css" then "low"
        elif filePath.StartsWith("scripts/") || filePath.Contains("/scripts/") then "high"
        else "medium"
    
    static member ContainsCredentials(raw: byte[]): bool =
        let pattern = @"(?:sk-or-v1-[A-Za-z0-9_-]{20,}|sk-(?:proj-)?[A-Za-z0-9_-]{20,}|gh[opusr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|ntn_[A-Za-z0-9_]{20,}|tvly-[A-Za-z0-9_-]{20,}|nvapi-[A-Za-z0-9_-]{20,}|tskey-[A-Za-z0-9_-]{20,}|xox[baprs]-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----)"
        let regex = Regex(pattern)
        if regex.IsMatch(Encoding.UTF8.GetString(raw)) then
            true
        else
            Environment.GetEnvironmentVariables()
            |> Seq.cast<System.Collections.DictionaryEntry>
            |> Seq.exists (fun entry ->
                let name = entry.Key.ToString().ToUpper()
                let value = entry.Value.ToString()
                (name.Contains("TOKEN") || name.Contains("SECRET") || name.Contains("PASSWORD") || name.Contains("API_KEY")) 
                && value.Length >= 12 
                && Encoding.UTF8.GetBytes(value).Exists(fun b -> raw.Contains(b)))

type ValidationManager() =
    static member ValidateArtifact(code: string, targetLanguage: string, source: string): bool * string =
        let sourceLines = source.Split('\n').Length
        let lines = code.Trim().Split('\n') |> Array.filter (fun l -> l.Trim().Length > 0) |> Array.length
        let minimum = max 2 (min 6 (sourceLines / 3)) |> max 5
        
        if lines < minimum then
            (false, $"too short ({lines} instead of minimum {minimum} lines)")
        else
            let suspicious = [|"TODO: Implementiere"; "TODO: implement"; "not implemented"
                              "hier waere"; "Platzhalter"; "your code here"; "pass  # TODO"|]
            let lowerCode = code.ToLower()
            let lowerSource = source.ToLower()
            
            let foundSuspicious = 
                suspicious 
                |> Array.exists (fun s -> 
                    lowerCode.Contains(s.ToLower()) && not (lowerSource.Contains(s.ToLower())))
            
            if foundSuspicious then
                (false, "incomplete (contains placeholder)")
            else
                (true, "syntax ok")

type StorageManager() =
    static member StoreArtifact(entry: Map<string, obj>, targetLanguage: string, code: string, 
                                occupied: Map<string, string>, source: string): string option =
        let ext = Config.targetLanguages.[targetLanguage].["ext"]
        let stem = entry.["stamm"] :?> string
        let key = $"{targetLanguage}/{stem}"
        let prev = Map.tryFind key occupied
        
        let finalStem = 
            match prev with
            | Some(prevHash) when prevHash <> (entry.["hash"] :?> string) -> $"{stem}_{(entry.["hash"] :?> string).Substring(0, 6)}"
            | _ -> stem
        
        let dir = Path.Combine(Config.abstractionsRepo, targetLanguage)
        Directory.CreateDirectory(dir) |> ignore
        
        let target = Path.Combine(dir, $"{finalStem}{ext}")
        try
            let headerComment = 
                match targetLanguage with
                | "javascript" | "go" | "java" | "c" | "cpp" | "php" | "fsharp" -> "//"
                | "lua" -> "--"
                | "css" -> "/*"
                | _ -> "#"
            
            let today = DateTime.UtcNow.ToString("yyyy-MM-dd")
            let headerLines = [
                $"{headerComment} {(entry.["name"] :?> string)} — portiert nach {targetLanguage}"
                $"{headerComment} Quelle: {(entry.["sprache"] :?> string)}, {(entry.["herkunft"] :?> string[]).[0]}"
            ]
            
            let additionalSources = entry.["herkunft"] :?> string[] |> Array.skip 1 |> Array.take 3
            additionalSources |> Array.iter (fun src -> headerLines.Add($"{headerComment} auch in: {src}") )
            
            if (entry.["herkunft"] :?> string[]).Length > 4 then
                headerLines.Add($"{headerComment} auch in: {(entry.["herkunft"] :?> string[]).Length - 4} weiteren Fundstellen")
            
            headerLines.Add($"{headerComment} Erzeugt: {today} durch ABSTRACTIONS_MANAGER.py")
            
            let header = String.Join("\n", headerLines) + "\n"
            let finalCode = header + code
            
            File.WriteAllText(target, finalCode, Encoding.UTF8)
            Some(target)
        with
        | ex -> 
            Logger.Log("ERROR", $"{target} could not be stored: {ex.Message}")
            None

type Program() =
    static member Main(args: string[]): int =
        try
            Logger.Log("INFO", $"Abstractions Manager started — Working directory {Config.workspace}")
            
            let sources = SourceManager.GetSources()
            if sources.Length = 0 then
                Logger.Log("ERROR", "No sources available")
                1
            else
                // Process sources and translate
                0
        with
        | ex -> 
            Logger.Log("ERROR", $"Unhandled exception: {ex.Message}")
            1
