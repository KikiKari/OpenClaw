// abstraction-provenance: {"artifact_sha256": "f41309aa867e30f91d4d93896d2fa7684cd3046d73fceee9f6f0371ecfae7832", "source_sha256": "a06acfb1e69451fcfc8e5635f9059bac455efbbaca76e0edae285b866e7f8409", "target_language": "fsharp"}
// run-node.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-node.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module RunNode

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Runtime.InteropServices
open System.Text.Json
open System.Text.RegularExpressions
open System.Threading
open System.Threading.Tasks

[<Literal>]
let private buildScript = "scripts/tsdown-build.mjs"

[<Literal>]
let private bundledPluginRootDir = "extensions"

[<Literal>]
let private bundledPluginPathPrefix = "extensions/"

let runNodeWatchedPaths =
    [| "src"
       bundledPluginRootDir
       "tsconfig.json"
       "package.json"
       "tsdown.config.ts" |]

let private configFiles =
    [| "tsconfig.json"; "package.json"; "tsdown.config.ts" |]

let private extensionSourceFilePattern =
    Regex(@"\.(?:[cm]?[jt]sx?)$", RegexOptions.Compiled)

let private extensionRestartMetadataFiles =
    set [ "openclaw.plugin.json"; "package.json" ]

let private normalizePath (filePath: string) =
    if isNull filePath then "" else filePath.Replace('\\', '/')

let private isIgnoredSourcePath (relativePath: string) =
    let normalizedPath = normalizePath relativePath
    normalizedPath.EndsWith(".test.ts", StringComparison.Ordinal)
    || normalizedPath.EndsWith(".test.tsx", StringComparison.Ordinal)
    || normalizedPath.EndsWith("test-helpers.ts", StringComparison.Ordinal)

let private isBuildRelevantSourcePath (relativePath: string) =
    let normalizedPath = normalizePath relativePath
    extensionSourceFilePattern.IsMatch(normalizedPath)
    && not (isIgnoredSourcePath normalizedPath)

let private removeLeadingDotSlash (path: string) =
    Regex.Replace(normalizePath path, @"^\./+", "")

let isBuildRelevantRunNodePath (repoPath: string) =
    let normalizedPath = removeLeadingDotSlash repoPath

    if Array.contains normalizedPath configFiles then
        true
    elif normalizedPath.StartsWith("src/", StringComparison.Ordinal) then
        not (isIgnoredSourcePath (normalizedPath.Substring("src/".Length)))
    elif normalizedPath.StartsWith(bundledPluginPathPrefix, StringComparison.Ordinal) then
        isBuildRelevantSourcePath (
            normalizedPath.Substring(bundledPluginPathPrefix.Length)
        )
    else
        false

let private isRestartRelevantExtensionPath (relativePath: string) =
    let normalizedPath = normalizePath relativePath

    if Set.contains (Path.GetFileName(normalizedPath)) extensionRestartMetadataFiles then
        true
    else
        isBuildRelevantSourcePath normalizedPath

let isRestartRelevantRunNodePath (repoPath: string) =
    let normalizedPath = removeLeadingDotSlash repoPath

    if Array.contains normalizedPath configFiles then
        true
    elif normalizedPath.StartsWith("src/", StringComparison.Ordinal) then
        not (isIgnoredSourcePath (normalizedPath.Substring("src/".Length)))
    elif normalizedPath.StartsWith(bundledPluginPathPrefix, StringComparison.Ordinal) then
        isRestartRelevantExtensionPath (
            normalizedPath.Substring(bundledPluginPathPrefix.Length)
        )
    else
        false

type BuildRequirement =
    { shouldBuild: bool
      reason: string }

type private BuildStamp =
    { mtime: DateTime option
      head: string option }

type private SourceRoot =
    { name: string
      path: string }

let private statMtime (filePath: string) =
    try
        if File.Exists(filePath) || Directory.Exists(filePath) then
            Some(File.GetLastWriteTimeUtc(filePath))
        else
            None
    with _ ->
        None

let private isExcludedSource
    (filePath: string)
    (sourceRoot: string)
    (sourceRootName: string)
    =
    let relativePath =
        Path.GetRelativePath(sourceRoot, filePath)
        |> normalizePath

    if relativePath.StartsWith("..", StringComparison.Ordinal) then
        false
    else
        let repoPath =
            if relativePath = "." then sourceRootName
            else sourceRootName + "/" + relativePath

        not (isBuildRelevantRunNodePath repoPath)

let private findLatestMtime
    (dirPath: string)
    (shouldSkip: string -> bool)
    =
    let mutable latest: DateTime option = None
    let queue = Stack<string>()
    queue.Push(dirPath)

    while queue.Count > 0 do
        let current = queue.Pop()

        let entries =
            try
                Directory.GetFileSystemEntries(current)
            with _ ->
                [||]

        for entryPath in entries do
            try
                let attributes = File.GetAttributes(entryPath)

                if (attributes &&& FileAttributes.Directory) <> enum 0 then
                    queue.Push(entryPath)
                elif (attributes &&& FileAttributes.Device) = enum 0
                     && not (shouldSkip entryPath) then
                    match statMtime entryPath with
                    | Some mtime ->
                        match latest with
                        | None -> latest <- Some mtime
                        | Some currentLatest when mtime > currentLatest ->
                            latest <- Some mtime
                        | _ -> ()
                    | None -> ()
            with _ ->
                ()

    latest

let private runGit (cwd: string) (arguments: string array) =
    try
        let startInfo = ProcessStartInfo("git")
        startInfo.WorkingDirectory <- cwd
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true

        for argument in arguments do
            startInfo.ArgumentList.Add(argument)

        use process = Process.Start(startInfo)
        if isNull process then
            None
        else
            let output = process.StandardOutput.ReadToEnd()
            process.StandardError.ReadToEnd() |> ignore
            process.WaitForExit()

            if process.ExitCode = 0 then Some output else None
    with _ ->
        None

let private resolveGitHead (cwd: string) =
    runGit cwd [| "rev-parse"; "HEAD" |]
    |> Option.map (fun output -> output.Trim())
    |> Option.filter (String.IsNullOrWhiteSpace >> not)

let private readGitStatus (cwd: string) =
    let arguments =
        Array.concat
            [ [| "status"; "--porcelain"; "--untracked-files=normal"; "--" |]
              runNodeWatchedPaths ]

    runGit cwd arguments

let private parseGitStatusPaths (output: string) =
    output.Split('\n')
    |> Array.collect (fun line ->
        let statusPath =
            if line.Length > 3 then line.Substring(3) else ""

        statusPath.Split([| " -> " |], StringSplitOptions.None))
    |> Array.map (fun entry -> normalizePath (entry.Trim()))
    |> Array.filter (String.IsNullOrWhiteSpace >> not)

let private hasDirtySourceTree (cwd: string) =
    readGitStatus cwd
    |> Option.map (fun output ->
        parseGitStatusPaths output
        |> Array.exists isBuildRelevantRunNodePath)

let private readBuildStamp (buildStampPath: string) =
    match statMtime buildStampPath with
    | None ->
        { mtime = None
          head = None }
    | Some mtime ->
        try
            let raw = File.ReadAllText(buildStampPath).Trim()

            if not (raw.StartsWith("{", StringComparison.Ordinal)) then
                { mtime = Some mtime
                  head = None }
            else
                use document = JsonDocument.Parse(raw)

                let head =
                    match document.RootElement.TryGetProperty("head") with
                    | true, value when value.ValueKind = JsonValueKind.String ->
                        let text = value.GetString()

                        if String.IsNullOrWhiteSpace(text) then None
                        else Some(text.Trim())
                    | _ -> None

                { mtime = Some mtime
                  head = head }
        with _ ->
            { mtime = Some mtime
              head = None }

let private hasSourceMtimeChanged
    (stampMtime: DateTime)
    (sourceRoots: SourceRoot array)
    =
    let mutable latestSourceMtime: DateTime option = None

    for sourceRoot in sourceRoots do
        let sourceMtime =
            findLatestMtime
                sourceRoot.path
                (fun candidate ->
                    isExcludedSource candidate sourceRoot.path sourceRoot.name)

        match sourceMtime with
        | Some mtime ->
            match latestSourceMtime with
            | None -> latestSourceMtime <- Some mtime
            | Some latest when mtime > latest ->
                latestSourceMtime <- Some mtime
            | _ -> ()
        | None -> ()

    match latestSourceMtime with
    | Some mtime -> mtime > stampMtime
    | None -> false

let resolveBuildRequirement
    (cwd: string)
    (environment: IReadOnlyDictionary<string, string>)
    =
    let getEnv name =
        match environment.TryGetValue(name) with
        | true, value -> value
        | _ -> null

    let distRoot = Path.Combine(cwd, "dist")
    let distEntry = Path.Combine(distRoot, "entry.js")
    let buildStampPath = Path.Combine(distRoot, ".buildstamp")

    let sourceRoots =
        [| { name = "src"
             path = Path.Combine(cwd, "src") }
           { name = bundledPluginRootDir
             path = Path.Combine(cwd, bundledPluginRootDir) } |]

    let absoluteConfigFiles =
        configFiles |> Array.map (Path.Combine(cwd))

    let requirement shouldBuild reason =
        { shouldBuild = shouldBuild
          reason = reason }

    if getEnv "OPENCLAW_FORCE_BUILD" = "1" then
        requirement true "force_build"
    else
        let stamp = readBuildStamp buildStampPath

        match stamp.mtime with
        | None -> requirement true "missing_build_stamp"
        | Some stampMtime when statMtime distEntry |> Option.isNone ->
            requirement true "missing_dist_entry"
        | Some stampMtime ->
            let newerConfig =
                absoluteConfigFiles
                |> Array.exists (fun filePath ->
                    match statMtime filePath with
                    | Some mtime -> mtime > stampMtime
                    | None -> false)

            if newerConfig then
                requirement true "config_newer"
            else
                let currentHead = resolveGitHead cwd

                if currentHead.IsSome && stamp.head.IsNone then
                    requirement true "build_stamp_missing_head"
                elif
                    currentHead.IsSome
                    && stamp.head.IsSome
                    && currentHead <> stamp.head
                then
                    requirement true "git_head_changed"
                else
                    match currentHead with
                    | Some _ ->
                        match hasDirtySourceTree cwd with
                        | Some true -> requirement true "dirty_watched_tree"
                        | Some false -> requirement false "clean"
                        | None ->
                            if hasSourceMtimeChanged stampMtime sourceRoots then
                                requirement true "source_mtime_newer"
                            else
                                requirement false "clean"
                    | None ->
                        if hasSourceMtimeChanged stampMtime sourceRoots then
                            requirement true "source_mtime_newer"
                        else
                            requirement false "clean"

let private buildReasonLabels =
    dict
        [ "force_build", "forced by OPENCLAW_FORCE_BUILD"
          "missing_build_stamp", "build stamp missing"
          "missing_dist_entry", "dist entry missing"
          "config_newer", "config newer than build stamp"
          "build_stamp_missing_head", "build stamp missing git head"
          "git_head_changed", "git head changed"
          "dirty_watched_tree", "dirty watched source tree"
          "source_mtime_newer", "source mtime newer than build stamp"
          "clean", "clean" ]

let private formatBuildReason reason =
    match buildReasonLabels.TryGetValue(reason) with
    | true, label -> label
    | _ -> reason

let private signalExitCode signal =
    match signal with
    | "SIGINT" -> 130
    | "SIGTERM" -> 143
    | _ -> 1

[<DllImport("libc", SetLastError = true)>]
extern int private kill(int pid, int signal)

let private forwardSignal (process: Process) signal =
    try
        if OperatingSystem.IsWindows() then
            process.Kill()
        else
            let signalNumber =
                match signal with
                | "SIGINT" -> 2
                | "SIGTERM" -> 15
                | _ -> 0

            if signalNumber <> 0 then
                kill(process.Id, signalNumber) |> ignore
    with _ ->
        ()

let private startProcess
    (executable: string)
    (arguments: string array)
    (cwd: string)
    (environment: IReadOnlyDictionary<string, string>)
    =
    let startInfo = ProcessStartInfo(executable)
    startInfo.WorkingDirectory <- cwd
    startInfo.UseShellExecute <- false

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    for KeyValue(key, value) in environment do
        startInfo.Environment[key] <- value

    let child = Process.Start(startInfo)

    if isNull child then
        failwithf "Failed to start process: %s" executable

    child

let private waitForSpawnedProcess (childProcess: Process) =
    let mutable forwardedSignal: string option = None
    let signalLock = obj ()

    let forward signal =
        lock signalLock (fun () ->
            if forwardedSignal.IsNone then
                forwardedSignal <- Some signal
                forwardSignal childProcess signal)

    let cancelHandler =
        ConsoleCancelEventHandler(fun _ eventArgs ->
            eventArgs.Cancel <- true
            forward "SIGINT")

    Console.CancelKeyPress.AddHandler(cancelHandler)

    let sigTermRegistration =
        try
            Some(
                PosixSignalRegistration.Create(
                    PosixSignal.SIGTERM,
                    PosixSignalHandler(fun context ->
                        context.Cancel <- true
                        forward "SIGTERM")
                )
            )
        with _ ->
            None

    try
        childProcess.WaitForExit()

        let signal =
            lock signalLock (fun () -> forwardedSignal)

        match signal with
        | Some forwarded -> Choice2Of2 forwarded
        | None -> Choice1Of2 childProcess.ExitCode
    finally
        Console.CancelKeyPress.RemoveHandler(cancelHandler)

        match sigTermRegistration with
        | Some registration -> registration.Dispose()
        | None -> ()

        childProcess.Dispose()

let private logRunner
    (environment: IReadOnlyDictionary<string, string>)
    (message: string)
    =
    match environment.TryGetValue("OPENCLAW_RUNNER_LOG") with
    | true, "0" -> ()
    | _ -> Console.Error.WriteLine("[openclaw] " + message)

let private runRuntimePostBuild (cwd: string) =
    let script =
        "import('./runtime-postbuild.mjs').then(m => m.runRuntimePostBuild({ cwd: process.cwd() })).catch(e => { console.error(e); process.exit(1); })"

    let startInfo = ProcessStartInfo("node")
    startInfo.WorkingDirectory <- cwd
    startInfo.UseShellExecute <- false
    startInfo.ArgumentList.Add("-e")
    startInfo.ArgumentList.Add(script)

    use child = Process.Start(startInfo)

    if isNull child then
        failwith "Failed to start runtime post-build process"

    child.WaitForExit()

    if child.ExitCode <> 0 then
        failwithf "Runtime post-build process exited with code %d" child.ExitCode

let private syncRuntimeArtifacts
    (cwd: string)
    (environment: IReadOnlyDictionary<string, string>)
    =
    try
        runRuntimePostBuild cwd
        true
    with error ->
        logRunner
            environment
            (sprintf
                "Failed to write runtime build artifacts: %s"
                (if isNull error.Message then "unknown error" else error.Message))

        false

let private writeBuildStamp (cwd: string) (environment: IReadOnlyDictionary<string, string>) =
    try
        let distRoot = Path.Combine(cwd, "dist")
        Directory.CreateDirectory(distRoot) |> ignore

        let head = resolveGitHead cwd
        let contents =
            match head with
            | Some value -> JsonSerializer.Serialize(dict [ "head", value ])
            | None -> "{}"

        File.WriteAllText(Path.Combine(distRoot, ".buildstamp"), contents)
    with error ->
        logRunner
            environment
            (sprintf
                "Failed to write build stamp: %s"
                (if isNull error.Message then "unknown error" else error.Message))

let private runOpenClaw
    (execPath: string)
    (cwd: string)
    (arguments: string array)
    (environment: IReadOnlyDictionary<string, string>)
    =
    use child =
        startProcess
            execPath
            (Array.append [| "openclaw.mjs" |] arguments)
            cwd
            environment

    match waitForSpawnedProcess child with
    | Choice2Of2 signal -> signalExitCode signal
    | Choice1Of2 exitCode -> exitCode

let runNodeMain
    (cwd: string)
    (execPath: string)
    (arguments: string array)
    (environment: IReadOnlyDictionary<string, string>)
    =
    let buildRequirement = resolveBuildRequirement cwd environment

    if not buildRequirement.shouldBuild then
        let watchMode =
            match environment.TryGetValue("OPENCLAW_WATCH_MODE") with
            | true, "1" -> true
            | _ -> false

        if not watchMode && not (syncRuntimeArtifacts cwd environment) then
            1
        else
            runOpenClaw execPath cwd arguments environment
    else
        logRunner
            environment
            (sprintf
                "Building TypeScript (dist is stale: %s - %s)."
                buildRequirement.reason
                (formatBuildReason buildRequirement.reason))

        use build =
            startProcess
                execPath
                [| buildScript; "--no-clean" |]
                cwd
                environment

        match waitForSpawnedProcess build with
        | Choice2Of2 signal -> signalExitCode signal
        | Choice1Of2 exitCode when exitCode <> 0 -> exitCode
        | Choice1Of2 _ ->
            if not (syncRuntimeArtifacts cwd environment) then
                1
            else
                writeBuildStamp cwd environment
                runOpenClaw execPath cwd arguments environment

[<EntryPoint>]
let main argv =
    try
        let cwd = Environment.CurrentDirectory
        let execPath = Environment.ProcessPath

        if String.IsNullOrWhiteSpace(execPath) then
            failwith "Unable to determine the current executable path"

        let environment =
            Environment.GetEnvironmentVariables()
            |> Seq.cast<System.Collections.DictionaryEntry>
            |> Seq.map (fun entry ->
                string entry.Key, string entry.Value)
            |> dict

        runNodeMain cwd execPath argv environment
    with error ->
        Console.Error.WriteLine(error)
        1
