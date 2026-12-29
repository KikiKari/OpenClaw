// abstraction-provenance: {"artifact_sha256": "bbb203c55de99aae7f570432f87b6e3d5d9fd18de28eda7deeff8431aae13960", "source_sha256": "63c67fe67e3a8a388e8b1605188c46f1f4fb3e8a1bde117bf6482c31e7ab2200", "target_language": "fsharp"}
// plugin-clawhub-publish.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/plugin-clawhub-publish.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

// plugin-clawhub-publish.sh
// Publishes a plugin package to ClawHub.
// Usage: plugin-clawhub-publish [--dry-run|--publish] <package-dir>

module ClawhubPublish

open System
open System.Diagnostics
open System.IO
open System.Text.RegularExpressions

let private usageText =
    "usage: bash scripts/plugin-clawhub-publish.sh [--dry-run|--publish] <package-dir>"

let private gitExecutable = "git"
let private clawhubExecutable = "clawhub"

// Runs a command and captures its stdout (trimmed like $(...) does).
// Returns None when the command cannot be started or exits non-zero.
let private tryCaptureStdout (executable: string) (arguments: string list) : string option =
    try
        let startInfo =
            ProcessStartInfo(
                executable,
                arguments,
                RedirectStandardOutput = true,
                RedirectStandardError = false,
                UseShellExecute = false
            )

        use proc = Process.Start(startInfo)
        let stdout = proc.StandardOutput.ReadToEnd().Trim()
        proc.WaitForExit()
        if proc.ExitCode = 0 then Some stdout else None
    with _ ->
        None

// Runs a command, letting stderr flow through, and returns its exit code.
// Returns 127 when the command cannot be started (matching shell behaviour).
let private runCommand (executable: string) (arguments: string list) (extraEnvironment: (string * string) list) : int =
    try
        let startInfo =
            ProcessStartInfo(
                executable,
                arguments,
                RedirectStandardOutput = false,
                RedirectStandardError = false,
                UseShellExecute = false
            )

        for (name, value) in extraEnvironment do
            startInfo.EnvironmentVariables.[name] <- value

        use proc = Process.Start(startInfo)
        proc.WaitForExit()
        proc.ExitCode
    with _ ->
        127

// Mimics `command -v`: checks whether an executable is reachable on PATH.
let private isOnPath (executable: string) : bool =
    let isExecutableFile (path: string) =
        if not (File.Exists(path)) then
            false
        else
            match Environment.OSVersion.Platform with
            | PlatformID.Unix
            | PlatformID.MacOSX ->
                try
                    let mode = File.GetUnixFileMode(path)
                    mode.HasFlag(UnixFileMode.UserExecute)
                    || mode.HasFlag(UnixFileMode.GroupExecute)
                    || mode.HasFlag(UnixFileMode.OtherExecute)
                with _ ->
                    false
            | _ -> true

    let pathVariable = Environment.GetEnvironmentVariable("PATH")

    if String.IsNullOrEmpty(pathVariable) then
        false
    else
        pathVariable.Split(Path.PathSeparator)
        |> Array.exists (fun directory ->
            if String.IsNullOrEmpty(directory) then
                false
            else
                isExecutableFile (Path.Combine(directory, executable)))

// Reads a top-level string field from a package.json file.
// Missing fields yield "undefined", matching `console.log(pkg.<field>)`.
let private readPackageJsonField (packageJsonPath: string) (field: string) : string =
    try
        use stream = File.OpenRead(packageJsonPath)
        use document = System.Text.Json.JsonDocument.Parse(stream)
        match document.RootElement.TryGetProperty(field) with
        | true, element when element.ValueKind = System.Text.Json.JsonValueKind.String ->
            element.GetString()
        | _ -> "undefined"
    with _ ->
        "undefined"

// Quotes a string the way bash's `printf %q` does.
let private shellQuote (value: string) : string =
    let isSafe (c: char) =
        Char.IsAsciiLetter(c)
        || (c >= '0' && c <= '9')
        || "@%+=:,./-_".IndexOf(c) >= 0

    if not (String.IsNullOrEmpty(value)) && String.forall isSafe value then
        value
    else
        "'" + value.Replace("'", "'\\''") + "'"

let private failWith (exitCode: int) (message: string) : 'a =
    eprintfn "%s" message
    exit exitCode
    Unchecked.defaultof<'a>

[<EntryPoint>]
let main (argv: string array) : int =
    let mode = if argv.Length > 0 then argv.[0] else ""
    let packageDir = if argv.Length > 1 then argv.[1] else ""

    if mode <> "--dry-run" && mode <> "--publish" then
        failWith 2 usageText

    if String.IsNullOrEmpty(packageDir) then
        failWith 2 "missing package dir"

    let packageDirPattern = Regex(@"^extensions/[a-z0-9][a-z0-9._-]*$")

    if not (packageDirPattern.IsMatch(packageDir)) then
        failWith 2 (sprintf "invalid package dir: %s" packageDir)

    let packageJsonPath = Path.Combine(packageDir, "package.json")

    if not (File.Exists(packageJsonPath)) then
        failWith 2 (sprintf "package.json not found under %s" packageDir)

    if not (isOnPath clawhubExecutable) then
        failWith 1 "clawhub CLI is required on PATH"

    let packageName = readPackageJsonField packageJsonPath "name"
    let packageVersion = readPackageJsonField packageJsonPath "version"

    let environmentVariable name = Environment.GetEnvironmentVariable(name)

    let publishTag =
        match environmentVariable "PACKAGE_TAG" with
        | null
        | "" -> "latest"
        | value -> value

    let sourceRepo =
        match environmentVariable "SOURCE_REPO" with
        | null
        | "" ->
            match environmentVariable "GITHUB_REPOSITORY" with
            | null
            | "" -> "openclaw/openclaw"
            | value -> value
        | value -> value

    let sourceCommit =
        match environmentVariable "SOURCE_COMMIT" with
        | null
        | "" ->
            match tryCaptureStdOut gitExecutable [ "rev-parse"; "HEAD" ] with
            | Some commit -> commit
            | None -> failWith 1 "unable to resolve source commit"
        | value -> value

    let sourceRef =
        match environmentVariable "SOURCE_REF" with
        | null
        | "" ->
            match tryCaptureStdOut gitExecutable [ "symbolic-ref"; "-q"; "HEAD" ] with
            | Some refName -> refName
            | None -> ""
        | value -> value

    let clawhubWorkdir =
        let pick name =
            match environmentVariable name with
            | null
            | "" -> None
            | value -> Some value

        match pick "CLAWDHUB_WORKDIR" |> Option.orElse (pick "CLAWHUB_WORKDIR") with
        | Some workdir -> workdir
        | None -> Directory.GetCurrentDirectory()

    let publishSource =
        if not (publishSource.StartsWith("/")) && not (publishSource.StartsWith("./")) then
            "./" + publishSource
        else
            publishSource

    let mutable publishCommand =
        [ clawhubExecutable
          "package"
          "publish"
          publishSource
          "--tags"
          publishTag
          "--source-repo"
          sourceRepo
          "--source-commit"
          sourceCommit
          "--source-path"
          packageDir ]

    if not (String.IsNullOrEmpty(sourceRef)) then
        publishCommand <- publishCommand @ [ "--source-ref"; sourceRef ]

    printfn "Resolved package dir: %s" packageDir
    printfn "Resolved publish source: %s" publishSource
    printfn "Resolved package name: %s" packageName
    printfn "Resolved package version: %s" packageVersion
    printfn "Resolved publish tag: %s" publishTag
    printfn "Resolved source repo: %s" sourceRepo
    printfn "Resolved source commit: %s" sourceCommit
    printfn "Resolved source ref: %s" (if String.IsNullOrEmpty(sourceRef) then "<missing>" else sourceRef)
    printfn "Resolved ClawHub workdir: %s" clawhubWorkdir
    printfn "Publish auth: GitHub Actions OIDC via ClawHub short-lived token"

    printf "Publish command:"

    for argument in publishCommand do
        printf " %s" (shellQuote argument)

    printfn ""

    let extraEnvironment = [ ("CLAWHUB_WORKDIR", clawhubWorkdir) ]

    if mode = "--dry-run" then
        let exitCode = runCommand clawhubExecutable (publishCommand @ [ "--dry-run" ]) extraEnvironment
        if exitCode = 0 then 0 else exitCode
    else
        runCommand clawhubExecutable publishCommand extraEnvironment
