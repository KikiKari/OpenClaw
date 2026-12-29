// abstraction-provenance: {"artifact_sha256": "03e2de82b39e6a2885ee5a9391b4be6080cf102db39799746be2eb3cb13046fe", "source_sha256": "779b7d985508a28f1c672dcadb10442a6e3617e0483211b2f1764c195887e483", "target_language": "fsharp"}
// ios-write-version-xcconfig.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-write-version-xcconfig.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text

let usage () =
    printfn "%s" """Usage:
  scripts/ios-write-version-xcconfig.sh [--build-number 7]

Writes apps/ios/build/Version.xcconfig from apps/ios/version.json:
- OPENCLAW_IOS_VERSION = exact canonical iOS version
- OPENCLAW_MARKETING_VERSION = short iOS/App Store version
- OPENCLAW_BUILD_VERSION = explicit build number or local numeric fallback"""

let runCaptured (workingDirectory: string) (fileName: string) (arguments: string list) (redirectError: bool) =
    try
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- fileName
        startInfo.WorkingDirectory <- workingDirectory
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- redirectError
        for argument in arguments do
            startInfo.ArgumentList.Add(argument)

        use process = new Process()
        process.StartInfo <- startInfo
        process.Start() |> ignore
        let stdoutTask = process.StandardOutput.ReadToEndAsync()
        let stderrTask =
            if redirectError then process.StandardError.ReadToEndAsync()
            else System.Threading.Tasks.Task.FromResult("")

        process.WaitForExit()
        let stdout = stdoutTask.Result
        let stderr = stderrTask.Result
        Some(stdout, stderr, process.ExitCode)
    with ex ->
        if redirectError then
            eprintfn "%s: %s" fileName ex.Message
        None

let isSymlink (path: string) =
    try
        if Directory.Exists(path) then
            not (isNull (DirectoryInfo(path).LinkTarget))
        else
            not (isNull (FileInfo(path).LinkTarget))
    with _ ->
        false

let createTemporaryFile (outputPath: string) =
    let random = Random()
    let mutable createdPath = ""
    let mutable created = false

    while not created do
        let suffix =
            Array.init 6 (fun _ -> "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".[random.Next(62)])
            |> String
        let candidate = outputPath + "." + suffix

        try
            use _stream = new FileStream(candidate, FileMode.CreateNew, FileAccess.Write, FileShare.None)
            createdPath <- candidate
            created <- true
        with :? IOException ->
            ()

    if not (OperatingSystem.IsWindows()) then
        File.SetUnixFileMode(
            createdPath,
            UnixFileMode.UserRead ||| UnixFileMode.UserWrite
        )

    createdPath

let parseMetadata (output: string) =
    let mutable iosVersion = ""
    let mutable marketingVersion = ""

    for line in output.Split('\n') do
        let separator = line.IndexOf('=')
        let key, value =
            if separator < 0 then line, ""
            else line.Substring(0, separator), line.Substring(separator + 1)

        match key with
        | "OPENCLAW_IOS_VERSION" -> iosVersion <- value
        | "OPENCLAW_MARKETING_VERSION" -> marketingVersion <- value
        | _ -> ()

    iosVersion, marketingVersion

let main (arguments: string array) =
    let mutable buildNumber = ""
    let mutable index = 0
    let mutable argumentError = false
    let mutable showHelp = false

    while index < arguments.Length && not argumentError && not showHelp do
        match arguments.[index] with
        | "--" ->
            index <- index + 1
        | "--build-number" ->
            if index + 1 >= arguments.Length then
                eprintfn "shift: shift count out of range"
                argumentError <- true
            else
                buildNumber <- arguments.[index + 1]
                index <- index + 2
        | "-h"
        | "--help" ->
            showHelp <- true
        | unknown ->
            eprintfn "Unknown argument: %s" unknown
            usage ()
            argumentError <- true

    if showHelp then
        usage ()
        0
    elif argumentError then
        1
    else
        let rootDirectory =
            Directory.GetParent(Path.GetFullPath(__SOURCE_DIRECTORY__)).FullName
        let iosDirectory = Path.Combine(rootDirectory, "apps", "ios")
        let buildDirectory = Path.Combine(iosDirectory, "build")
        let outputPath = Path.Combine(buildDirectory, "Version.xcconfig")
        let versionHelper = Path.Combine(rootDirectory, "scripts", "ios-version.ts")

        let helperResult =
            runCaptured rootDirectory "node" [ "--import"; "tsx"; versionHelper; "--shell" ] true

        let helperOutput =
            match helperResult with
            | Some(stdout, stderr, _) ->
                if stderr <> "" then eprintf "%s" stderr
                stdout
            | None -> ""

        let iosVersion, marketingVersion = parseMetadata helperOutput

        if String.IsNullOrEmpty(iosVersion) || String.IsNullOrEmpty(marketingVersion) then
            eprintfn
                "Unable to resolve iOS version metadata from %s."
                (Path.Combine(iosDirectory, "version.json"))
            1
        else
            if String.IsNullOrEmpty(buildNumber) then
                buildNumber <-
                    match runCaptured rootDirectory "git" [ "rev-list"; "--count"; "HEAD" ] false with
                    | Some(stdout, _, 0) -> stdout.TrimEnd([| '\n' |])
                    | _ -> "0"

            if not (System.Text.RegularExpressions.Regex.IsMatch(buildNumber, "^[0-9]+$")) then
                eprintfn "Invalid build number '%s'. Expected digits only." buildNumber
                1
            elif isSymlink buildDirectory then
                eprintfn "Refusing to use symlinked build directory: %s" buildDirectory
                1
            else
                try
                    Directory.CreateDirectory(buildDirectory) |> ignore

                    if File.Exists(outputPath) || isSymlink outputPath then
                        if isSymlink outputPath then
                            eprintfn "Refusing to overwrite symlinked file: %s" outputPath
                            1
                        else
                            let temporaryPath = createTemporaryFile outputPath
                            let content =
                                String.concat "\n" [
                                    "// Auto-generated by scripts/ios-write-version-xcconfig.sh."
                                    "// Local version override; do not commit."
                                    sprintf "OPENCLAW_IOS_VERSION = %s" iosVersion
                                    sprintf "OPENCLAW_MARKETING_VERSION = %s" marketingVersion
                                    sprintf "OPENCLAW_BUILD_VERSION = %s" buildNumber
                                    ""
                                ]

                            File.WriteAllText(temporaryPath, content, UTF8Encoding(false))
                            File.Move(temporaryPath, outputPath, true)
                            printfn
                                "Prepared iOS version settings: ios=%s marketing=%s build=%s"
                                iosVersion
                                marketingVersion
                                buildNumber
                            0
                    else
                        let temporaryPath = createTemporaryFile outputPath
                        let content =
                            String.concat "\n" [
                                "// Auto-generated by scripts/ios-write-version-xcconfig.sh."
                                "// Local version override; do not commit."
                                sprintf "OPENCLAW_IOS_VERSION = %s" iosVersion
                                sprintf "OPENCLAW_MARKETING_VERSION = %s" marketingVersion
                                sprintf "OPENCLAW_BUILD_VERSION = %s" buildNumber
                                ""
                            ]

                        File.WriteAllText(temporaryPath, content, UTF8Encoding(false))
                        File.Move(temporaryPath, outputPath, true)
                        printfn
                            "Prepared iOS version settings: ios=%s marketing=%s build=%s"
                            iosVersion
                            marketingVersion
                            buildNumber
                        0
                with ex ->
                    eprintfn "%s" ex.Message
                    1

let exitCode = main Environment.GetCommandLineArgs().[1..]
Environment.Exit(exitCode)
