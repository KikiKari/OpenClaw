// abstraction-provenance: {"artifact_sha256": "3062ad604cea56c1ef977334dab150d9625eb27fe2d069b65c0a7e5fab121c62", "source_sha256": "eb21431dabeaafc82a1e3ccf24278616e46ed082eca1de4d328c758ee82ee2c7", "target_language": "fsharp"}
// language_validator.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/scripting-utils/scripts/language_validator.py
// auch in: OpenClaw@gateway2:skills/scripting-utils/scripts/language_validator.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module LanguageValidator

open System
open System.Diagnostics
open System.IO
open System.Collections.Generic

type ValidationResult = {
    Language: string
    Valid: bool
    Errors: string list
    Warnings: string list
    DocUrl: string option
}

type LanguageConfig = {
    Cmd: string
    Args: string list
    Linter: string option
}

type LanguageValidator(language: string, useWebSearch: bool) =
    let languages = dict [
        "bash", { Cmd = "bash"; Args = ["-n"]; Linter = Some "shellcheck" }
        "sh", { Cmd = "sh"; Args = ["-n"]; Linter = Some "shellcheck" }
        "python", { Cmd = "python3"; Args = ["-m"; "py_compile"]; Linter = Some "pylint" }
        "perl", { Cmd = "perl"; Args = ["-c"]; Linter = Some "perlcritic" }
        "raku", { Cmd = "raku"; Args = ["-c"]; Linter = None }
        "powershell", { Cmd = "pwsh"; Args = ["-Command"; "Get-Command"]; Linter = None }
        "javascript", { Cmd = "node"; Args = ["--check"]; Linter = Some "eslint" }
        "tcl", { Cmd = "tclsh"; Args = []; Linter = None }
    ]

    let config = 
        match languages.TryGetValue(language.ToLower()) with
        | (true, cfg) -> cfg
        | (false, _) -> failwith $"Unsupported language: {language}"

    let runProcess cmd args timeout =
        async {
            try
                use proc = new Process()
                proc.StartInfo <- ProcessStartInfo(
                    FileName = cmd,
                    Arguments = String.concat " " args,
                    UseShellExecute = false,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true
                )
                proc.Start() |> ignore
                let! completed = Async.AwaitTask(proc.WaitForExitAsync())
                if proc.ExitCode = 0 then
                    return Ok ""
                else
                    return Error (proc.StandardError.ReadToEnd())
            with
            | :? TimeoutException -> return Error "Validation timeout"
            | :? FileNotFoundException -> return Error $"Command not found: {cmd}"
        }

    member this.Validate(scriptPath: string) =
        async {
            let errors = ResizeArray<string>()
            let warnings = ResizeArray<string>()

            // Syntax check
            let syntaxArgs = config.Args @ [scriptPath]
            let! syntaxResult = runProcess config.Cmd syntaxArgs 30000
            
            match syntaxResult with
            | Error err -> 
                errors.Add(err)
                if useWebSearch && (err.Contains("Command not found") || err.Contains("not found")) then
                    let docUrl = this.FetchDocs()
                    return { 
                        Language = language
                        Valid = false
                        Errors = List.ofSeq errors
                        Warnings = List.ofSeq warnings
                        DocUrl = docUrl
                    }
            | Ok _ -> ()

            // Linter check if available
            match config.Linter with
            | Some linter ->
                let! linterWarnings = this.RunLinter(scriptPath, linter)
                warnings.AddRange(linterWarnings)
            | None -> ()

            return {
                Language = language
                Valid = errors.Count = 0
                Errors = List.ofSeq errors
                Warnings = List.ofSeq warnings
                DocUrl = None
            }
        }

    member private this.RunLinter(scriptPath: string, linter: string) =
        async {
            let warnings = ResizeArray<string>()
            try
                match linter with
                | "shellcheck" ->
                    use proc = new Process()
                    proc.StartInfo <- ProcessStartInfo(
                        FileName = "shellcheck",
                        Arguments = $"-f gcc {scriptPath}",
                        UseShellExecute = false,
                        RedirectStandardOutput = true
                    )
                    proc.Start() |> ignore
                    proc.WaitForExit() |> ignore
                    if proc.ExitCode <> 0 then
                        let output = proc.StandardOutput.ReadToEnd()
                        if not(String.IsNullOrEmpty(output)) then
                            output.Split('\n') |> Array.iter warnings.Add
                | "pylint" ->
                    use proc = new Process()
                    proc.StartInfo <- ProcessStartInfo(
                        FileName = "pylint",
                        Arguments = $"--output-format=parseable {scriptPath}",
                        UseShellExecute = false,
                        RedirectStandardOutput = true
                    )
                    proc.Start() |> ignore
                    proc.WaitForExit() |> ignore
                    let output = proc.StandardOutput.ReadToEnd()
                    if not(String.IsNullOrEmpty(output)) then
                        output.Split('\n') |> Array.iter warnings.Add
                | _ -> ()
            with
            | :? FileNotFoundException -> warnings.Add($"Linter not installed: {linter}")
            
            return List.ofSeq warnings
        }

    member private this.FetchDocs() =
        if not useWebSearch then
            None
        else
            let docs = dict [
                "powershell", "https://docs.microsoft.com/powershell/"
                "raku", "https://docs.raku.org/"
                "tcl", "https://www.tcl.tk/"
            ]
            match docs.TryGetValue(language.ToLower()) with
            | (true, url) -> Some url
            | (false, _) -> None

let printResults (result: ValidationResult) =
    printfn $"Language: {result.Language}"
    printfn $"Valid: {result.Valid}"
    if not result.Errors.IsEmpty then
        printfn $"Errors: {result.Errors.Length}"
        result.Errors |> List.take (min 5 result.Errors.Length) |> List.iter (fun err -> printfn $"  - {err}")
    if not result.Warnings.IsEmpty then
        printfn $"Warnings: {result.Warnings.Length}"
        result.Warnings |> List.take (min 5 result.Warnings.Length) |> List.iter (fun warn -> printfn $"  - {warn}")
    match result.DocUrl with
    | Some url -> printfn $"Docs: {url}"
    | None -> ()

[<EntryPoint>]
let main argv =
    let usage = "Usage: LanguageValidator <script> --lang <language> [--no-websearch]"
    
    if argv.Length < 3 then
        eprintfn $"{usage}\nMissing arguments"
        exit 1
    
    let mutable scriptPath = ""
    let mutable language = ""
    let mutable useWebSearch = true
    
    let rec parseArgs idx =
        if idx < argv.Length then
            match argv.[idx] with
            | "--lang" when idx + 1 < argv.Length -> 
                language <- argv.[idx + 1]
                parseArgs (idx + 2)
            | "--no-websearch" -> 
                useWebSearch <- false
                parseArgs (idx + 1)
            | arg when not arg.StartsWith("--") && scriptPath = "" -> 
                scriptPath <- arg
                parseArgs (idx + 1)
            | _ -> parseArgs (idx + 1)
    
    parseArgs 0
    
    if scriptPath = "" || language = "" then
        eprintfn $"{usage}\nScript path and language are required"
        exit 1
    
    if not (File.Exists(scriptPath)) then
        eprintfn $"Script file not found: {scriptPath}"
        exit 1
    
    try
        let validator = LanguageValidator(language, useWebSearch)
        let result = validator.Validate(scriptPath) |> Async.RunSynchronously
        printResults result
        if result.Valid then 0 else 1
    with
    | ex ->
        eprintfn $"Error: {ex.Message}"
        exit 1
