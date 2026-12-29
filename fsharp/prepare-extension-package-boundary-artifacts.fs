// abstraction-provenance: {"artifact_sha256": "783f8a354c354f7da1904c4743ba9ad06c686836cc152e6899c42066406e5ab9", "source_sha256": "033b6d00128ccffceb64f65df6223a18c3c1b1204d86ee3e2331dc484301fb33", "target_language": "fsharp"}
// prepare-extension-package-boundary-artifacts.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/prepare-extension-package-boundary-artifacts.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module PrepareExtensionPackageBoundaryArtifacts

open System
open System.Diagnostics
open System.IO
open System.Text
open System.Threading
open System.Threading.Tasks

let private repoRoot =
    Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))

let private tscBin =
    Path.Combine(repoRoot, "node_modules", "typescript", "bin", "tsc")

let private typeInputExtensions =
    set [ ".ts"; ".tsx"; ".d.ts"; ".js"; ".mjs"; ".json" ]

let private validModes = set [ "all"; "package-boundary" ]

let private rootDtsInputs =
    [ "tsconfig.json"
      "tsconfig.plugin-sdk.dts.json"
      "src/channels/plugins"
      "src/plugin-sdk"
      "src/video-generation/dashscope-compatible.ts"
      "src/video-generation/types.ts"
      "src/types" ]

let private rootDtsOutputs =
    [ "dist/plugin-sdk/.tsbuildinfo"
      "dist/plugin-sdk/src/plugin-sdk/error-runtime.d.ts"
      "dist/plugin-sdk/src/plugin-sdk/plugin-entry.d.ts"
      "dist/plugin-sdk/src/plugin-sdk/provider-auth.d.ts"
      "dist/plugin-sdk/src/plugin-sdk/video-generation.d.ts" ]

let private packageDtsInputs =
    [ "tsconfig.json"
      "packages/plugin-sdk/tsconfig.json"
      "src/channels/plugins"
      "src/plugin-sdk"
      "src/video-generation/dashscope-compatible.ts"
      "src/video-generation/types.ts"
      "src/types" ]

let private packageDtsOutputs =
    [ "packages/plugin-sdk/dist/.tsbuildinfo"
      "packages/plugin-sdk/dist/src/plugin-sdk/error-runtime.d.ts"
      "packages/plugin-sdk/dist/src/plugin-sdk/plugin-entry.d.ts"
      "packages/plugin-sdk/dist/src/plugin-sdk/provider-auth.d.ts"
      "packages/plugin-sdk/dist/src/plugin-sdk/video-generation.d.ts" ]

let private entryShimsInputs =
    [ "scripts/write-plugin-sdk-entry-dts.ts"
      "scripts/lib/plugin-sdk-entrypoints.json"
      "scripts/lib/plugin-sdk-entries.mjs" ]

let private resolvePath rootDir relativePath =
    Path.GetFullPath(Path.Combine(rootDir, relativePath))

let private isRelevantTypeInput (filePath: string) =
    let basename = Path.GetFileName(filePath)
    not (basename.EndsWith(".test.ts", StringComparison.Ordinal))
    && typeInputExtensions.Contains(Path.GetExtension(filePath))

let parseMode (argv: string array) =
    let modeArg =
        argv
        |> Array.tryFind (fun arg -> arg.StartsWith("--mode=", StringComparison.Ordinal))

    let mode =
        match modeArg with
        | Some arg -> arg.Substring("--mode=".Length)
        | None -> "all"

    if not (validModes.Contains(mode)) then
        raise (InvalidOperationException($"Unknown mode: {mode}"))

    mode

type ArtifactSetFreshnessParams =
    { InputPaths: string list
      OutputPaths: string list
      RootDir: string option
      IncludeFile: (string -> bool) option }

let private collectNewestMtime paths rootDir includeFile =
    let mutable newestMtimeMs = 0.0

    let rec visit entryPath =
        if Directory.Exists(entryPath) then
            for child in Directory.EnumerateFileSystemEntries(entryPath) do
                visit child
        elif File.Exists(entryPath) then
            if includeFile entryPath then
                let mtimeMs =
                    File.GetLastWriteTimeUtc(entryPath)
                        .Subtract(DateTime.UnixEpoch)
                        .TotalMilliseconds

                newestMtimeMs <- max newestMtimeMs mtimeMs

    for relativePath in paths do
        visit (resolvePath rootDir relativePath)

    newestMtimeMs

let private collectOldestMtime paths rootDir =
    let mutable oldestMtimeMs = Double.PositiveInfinity
    let mutable missing = false

    for relativePath in paths do
        let absolutePath = resolvePath rootDir relativePath

        if not (File.Exists(absolutePath) || Directory.Exists(absolutePath)) then
            missing <- true
        else
            let mtimeMs =
                File.GetLastWriteTimeUtc(absolutePath)
                    .Subtract(DateTime.UnixEpoch)
                    .TotalMilliseconds

            oldestMtimeMs <- min oldestMtimeMs mtimeMs

    if missing || Double.IsInfinity(oldestMtimeMs) then
        None
    else
        Some oldestMtimeMs

let isArtifactSetFresh (params: ArtifactSetFreshnessParams) =
    let rootDir = defaultArg params.RootDir repoRoot
    let includeFile = defaultArg params.IncludeFile (fun _ -> true)

    let newestInputMtimeMs =
        collectNewestMtime params.InputPaths rootDir includeFile

    let oldestOutputMtimeMs =
        collectOldestMtime params.OutputPaths rootDir

    match oldestOutputMtimeMs with
    | Some oldest -> oldest >= newestInputMtimeMs
    | None -> false

let private hasMissingOutput paths =
    paths
    |> List.exists (fun relativePath ->
        let path = resolvePath repoRoot relativePath
        not (File.Exists(path) || Directory.Exists(path)))

type PrefixedOutputWriter(label: string, target: TextWriter) =
    let mutable buffered = StringBuilder()
    let prefix = $"[{label}] "

    member _.Write(chunk: string) =
        buffered.Append(chunk) |> ignore
        let mutable newlineIndex = buffered.ToString().IndexOf('\n')

        while newlineIndex <> -1 do
            let line = buffered.ToString(0, newlineIndex + 1)
            target.Write(prefix + line)
            buffered.Remove(0, newlineIndex + 1) |> ignore
            newlineIndex <- buffered.ToString().IndexOf('\n')

    member _.Flush() =
        if buffered.Length > 0 then
            target.Write(prefix + buffered.ToString())
            buffered.Clear() |> ignore

let createPrefixedOutputWriter label target =
    PrefixedOutputWriter(label, target)

let private abortSiblingSteps (abortController: CancellationTokenSource option) =
    match abortController with
    | Some controller when not controller.IsCancellationRequested ->
        try
            controller.Cancel()
        with _ ->
            ()
    | _ -> ()

type RunNodeStepParams =
    { AbortController: CancellationTokenSource option }

let private killProcess (child: Process) =
    try
        if not child.HasExited then
            child.Kill(true)
    with _ ->
        ()

let private copyOutput (reader: StreamReader) (writer: PrefixedOutputWriter) =
    task {
        let buffer = Array.zeroCreate<char> 4096
        let mutable reading = true

        while reading do
            let! count = reader.ReadAsync(buffer, 0, buffer.Length)

            if count = 0 then
                reading <- false
                writer.Flush()
            else
                writer.Write(String(buffer, 0, count))
    }

let runNodeStep label (args: string array) timeoutMs (params: RunNodeStepParams) =
    task {
        let abortController = params.AbortController

        let startInfo = ProcessStartInfo()
        startInfo.FileName <- "node"
        startInfo.WorkingDirectory <- repoRoot
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.CreateNoWindow <- true

        for arg in args do
            startInfo.ArgumentList.Add(arg)

        match abortController with
        | Some controller ->
            startInfo.Environment["NODE_OPTIONS"] <-
                startInfo.Environment.TryGetValue("NODE_OPTIONS")
                |> function
                    | true, value -> value
                    | false, _ -> ""
        | None -> ()

        use child = new Process()
        child.StartInfo <- startInfo

        let started =
            try
                child.Start()
            with error ->
                abortSiblingSteps abortController
                raise (InvalidOperationException($"{label} failed to start: {error.Message}"))

        if not started then
            abortSiblingSteps abortController
            raise (InvalidOperationException($"{label} failed to start: process could not be started"))

        let stdoutWriter = createPrefixedOutputWriter label Console.Out
        let stderrWriter = createPrefixedOutputWriter label Console.Error
        let stdoutTask = copyOutput child.StandardOutput stdoutWriter
        let stderrTask = copyOutput child.StandardError stderrWriter
        let exitTask = child.WaitForExitAsync()

        let cancellationToken =
            match abortController with
            | Some controller -> controller.Token
            | None -> CancellationToken.None

        let cancellationTask =
            if cancellationToken.CanBeCanceled then
                Task.Delay(Timeout.Infinite, cancellationToken) :> Task
            else
                Task.Delay(Timeout.Infinite) :> Task

        let timeoutTask = Task.Delay(timeoutMs)

        let! completed =
            Task.WhenAny(
                [| exitTask :> Task
                   timeoutTask :> Task
                   cancellationTask |]
            )

        if obj.ReferenceEquals(completed, timeoutTask) then
            killProcess child
            do! exitTask
            do! Task.WhenAll(stdoutTask, stderrTask)
            abortSiblingSteps abortController
            raise (TimeoutException($"{label} timed out after {timeoutMs}ms"))

        if obj.ReferenceEquals(completed, cancellationTask) then
            killProcess child
            do! exitTask
            do! Task.WhenAll(stdoutTask, stderrTask)
            raise (InvalidOperationException($"{label} canceled after sibling failure"))

        do! exitTask
        do! Task.WhenAll(stdoutTask, stderrTask)

        if child.ExitCode <> 0 then
            if cancellationToken.IsCancellationRequested then
                raise (InvalidOperationException($"{label} canceled after sibling failure"))

            abortSiblingSteps abortController
            raise (InvalidOperationException($"{label} failed with exit code {child.ExitCode}"))
    }

let runNodeStepsInParallel (steps: (string * string array * int) list) =
    task {
        use abortController = new CancellationTokenSource()

        let tasks =
            steps
            |> List.map (fun (label, args, timeoutMs) ->
                runNodeStep
                    label
                    args
                    timeoutMs
                    { AbortController = Some abortController })

        let! results =
            tasks
            |> List.map (fun task -> task.ContinueWith(fun (completed: Task) -> completed))
            |> Task.WhenAll

        match results |> Array.tryFind (fun result -> result.IsFaulted || result.IsCanceled) with
        | Some result when result.IsFaulted ->
            let error = result.Exception.GetBaseException()
            raise error
        | Some _ ->
            raise (InvalidOperationException("A boundary artifact step was canceled"))
        | None -> ()
    }

let private removeIncrementalStateForMissingOutput outputPaths tsBuildInfoPath =
    if hasMissingOutput outputPaths then
        let buildInfoPath = resolvePath repoRoot tsBuildInfoPath

        if File.Exists(buildInfoPath) then
            File.Delete(buildInfoPath)

let main (argv: string array) =
    task {
        try
            let mode = parseMode argv

            let rootDtsFresh =
                isArtifactSetFresh
                    { InputPaths = rootDtsInputs
                      OutputPaths = rootDtsOutputs
                      RootDir = None
                      IncludeFile = Some isRelevantTypeInput }

            let packageDtsFresh =
                isArtifactSetFresh
                    { InputPaths = packageDtsInputs
                      OutputPaths = packageDtsOutputs
                      RootDir = None
                      IncludeFile = Some isRelevantTypeInput }

            let entryShimsFresh =
                isArtifactSetFresh
                    { InputPaths =
                        entryShimsInputs
                        @ [ "dist/plugin-sdk/.tsbuildinfo"
                            "packages/plugin-sdk/dist/.tsbuildinfo" ]
                      OutputPaths = [ "dist/plugin-sdk/.boundary-entry-shims.stamp" ]
                      RootDir = None
                      IncludeFile = None }

            let pendingSteps = ResizeArray<string * string array * int>()

            if mode = "all" then
                if not rootDtsFresh then
                    removeIncrementalStateForMissingOutput
                        rootDtsOutputs
                        "dist/plugin-sdk/.tsbuildinfo"

                    pendingSteps.Add(
                        ("plugin-sdk boundary dts",
                         [| tscBin; "-p"; "tsconfig.plugin-sdk.dts.json" |],
                         300_000)
                    )
                else
                    Console.Out.WriteLine("[plugin-sdk boundary dts] fresh; skipping")

            if not packageDtsFresh then
                removeIncrementalStateForMissingOutput
                    packageDtsOutputs
                    "packages/plugin-sdk/dist/.tsbuildinfo"

                pendingSteps.Add(
                    ("plugin-sdk package boundary dts",
                     [| tscBin; "-p"; "packages/plugin-sdk/tsconfig.json" |],
                     300_000)
                )
            else
                Console.Out.WriteLine("[plugin-sdk package boundary dts] fresh; skipping")

            if pendingSteps.Count > 0 then
                do! runNodeStepsInParallel (List.ofSeq pendingSteps)

            if mode = "all" && (not entryShimsFresh || pendingSteps.Count > 0) then
                do!
                    runNodeStep
                        "plugin-sdk boundary root shims"
                        [| "--import"
                           "tsx"
                           resolvePath repoRoot "scripts/write-plugin-sdk-entry-dts.ts" |]
                        120_000
                        { AbortController = None }
            elif mode = "all" then
                Console.Out.WriteLine("[plugin-sdk boundary root shims] fresh; skipping")
        with error ->
            Console.Error.WriteLine(error.Message)
            Environment.ExitCode <- 1
    }

[<EntryPoint>]
let entryPoint argv =
    main argv
        .GetAwaiter()
        .GetResult()

    Environment.ExitCode
