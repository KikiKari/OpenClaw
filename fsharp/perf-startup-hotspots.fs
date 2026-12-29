// abstraction-provenance: {"artifact_sha256": "9c5011adc45c5f0dc3e97b269a5bd7e6832e917aa0fcabc4d2b9a4f6bca5aa3f", "source_sha256": "55408b572fd0e3d68f1f7059db797774eafe6728c992409ac3d2eab75e6710aa", "target_language": "fsharp"}
// perf-startup-hotspots.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/apps/android/scripts/perf-startup-hotspots.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.Globalization
open System.IO
open System.Text
open System.Text.RegularExpressions
open System.Threading.Tasks

let usage () =
    printfn "Usage:"
    printfn "  ./scripts/perf-startup-hotspots.sh [--package <pkg>] [--activity <activity>] [--duration <sec>] [--out <perf.data>]"
    printfn ""
    printfn "Captures startup CPU profile via simpleperf (app_profiler.py), then prints concise hotspot summaries."
    printfn "Default package/activity target OpenClaw Android startup."

let findExecutable name =
    let path = Environment.GetEnvironmentVariable("PATH")
    if String.IsNullOrEmpty(path) then
        None
    else
        path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
        |> Array.tryPick (fun directory ->
            let candidate = Path.Combine(directory, name)
            if File.Exists(candidate) then Some candidate else None)

let createProcessStartInfo executable arguments workingDirectory =
    let info = ProcessStartInfo()
    info.FileName <- executable
    info.WorkingDirectory <- workingDirectory
    info.UseShellExecute <- false
    info.RedirectStandardOutput <- true
    info.RedirectStandardError <- true
    for argument in arguments do
        info.ArgumentList.Add(argument)
    info

let runCapture executable arguments workingDirectory =
    use process = new Process()
    process.StartInfo <- createProcessStartInfo executable arguments workingDirectory
    process.Start() |> ignore
    let stdoutTask = process.StandardOutput.ReadToEndAsync()
    let stderrTask = process.StandardError.ReadToEndAsync()
    process.WaitForExit()
    let stdout = stdoutTask.GetAwaiter().GetResult()
    let stderr = stderrTask.GetAwaiter().GetResult()
    process.ExitCode, stdout, stderr

let runToFiles executable arguments workingDirectory stdoutPath stderrPath =
    use process = new Process()
    process.StartInfo <- createProcessStartInfo executable arguments workingDirectory
    process.Start() |> ignore
    use stdoutFile = new FileStream(stdoutPath, FileMode.Create, FileAccess.Write, FileShare.Read)
    use stderrFile = new FileStream(stderrPath, FileMode.Create, FileAccess.Write, FileShare.Read)
    let stdoutTask = process.StandardOutput.BaseStream.CopyToAsync(stdoutFile)
    let stderrTask = process.StandardError.BaseStream.CopyToAsync(stderrFile)
    process.WaitForExit()
    Task.WaitAll([| stdoutTask :> Task; stderrTask :> Task |])
    stdoutFile.Flush()
    stderrFile.Flush()
    process.ExitCode

let runMergedToFile executable arguments workingDirectory outputPath =
    use process = new Process()
    process.StartInfo <- createProcessStartInfo executable arguments workingDirectory
    process.Start() |> ignore
    let stdoutTask = process.StandardOutput.ReadToEndAsync()
    let stderrTask = process.StandardError.ReadToEndAsync()
    process.WaitForExit()
    let stdout = stdoutTask.GetAwaiter().GetResult()
    let stderr = stderrTask.GetAwaiter().GetResult()
    File.WriteAllText(outputPath, stdout + stderr)
    process.ExitCode

let naturalCompare (left: string) (right: string) =
    let tokenPattern = Regex(@"\d+|\D+")
    let leftTokens = tokenPattern.Matches(left) |> Seq.cast<Match> |> Seq.map (fun m -> m.Value) |> Seq.toArray
    let rightTokens = tokenPattern.Matches(right) |> Seq.cast<Match> |> Seq.map (fun m -> m.Value) |> Seq.toArray
    let mutable result = 0
    let mutable index = 0
    while result = 0 && index < min leftTokens.Length rightTokens.Length do
        let a = leftTokens[index]
        let b = rightTokens[index]
        let aIsNumber = a.Length > 0 && Char.IsDigit(a[0])
        let bIsNumber = b.Length > 0 && Char.IsDigit(b[0])
        if aIsNumber && bIsNumber then
            let normalizedA = a.TrimStart('0')
            let normalizedB = b.TrimStart('0')
            let normalizedA = if normalizedA = "" then "0" else normalizedA
            let normalizedB = if normalizedB = "" then "0" else normalizedB
            result <- compare normalizedA.Length normalizedB.Length
            if result = 0 then
                result <- String.CompareOrdinal(normalizedA, normalizedB)
            if result = 0 then
                result <- compare a.Length b.Length
        else
            result <- String.Compare(a, b, StringComparison.OrdinalIgnoreCase)
        index <- index + 1
    if result <> 0 then result else compare leftTokens.Length rightTokens.Length

let getField (fields: string array) index =
    if index >= 0 && index < fields.Length then fields[index] else ""

let printSummary csvPath maxRows symbolMode =
    let lines = File.ReadAllLines(csvPath)
    let headerIndex = lines |> Array.tryFindIndex (fun line -> line.StartsWith("Overhead|", StringComparison.Ordinal))
    match headerIndex with
    | None -> ()
    | Some index ->
        let rows = lines |> Array.skip (index + 1) |> Array.truncate maxRows
        for row in rows do
            let fields = row.Split('|')
            if symbolMode then
                printfn "  %s  %s :: %s" (getField fields 0) (getField fields 1) (getField fields 2)
            else
                printfn "  %s  %s" (getField fields 0) (getField fields 1)

let main () =
    let scriptDirectory = __SOURCE_DIRECTORY__ |> Path.GetFullPath
    let androidDirectory = Path.GetFullPath(Path.Combine(scriptDirectory, ".."))
    let mutable package = "ai.openclaw.app"
    let mutable activity = ".MainActivity"
    let mutable durationSeconds = "10"
    let mutable outputPerfData = ""
    let mutable parseError = false
    let mutable showHelp = false
    let mutable index = 0
    let arguments = Environment.GetCommandLineArgs() |> Array.skip 1

    while index < arguments.Length && not parseError && not showHelp do
        match arguments[index] with
        | "--package" ->
            package <- if index + 1 < arguments.Length then arguments[index + 1] else ""
            index <- index + 2
        | "--activity" ->
            activity <- if index + 1 < arguments.Length then arguments[index + 1] else ""
            index <- index + 2
        | "--duration" ->
            durationSeconds <- if index + 1 < arguments.Length then arguments[index + 1] else ""
            index <- index + 2
        | "--out" ->
            outputPerfData <- if index + 1 < arguments.Length then arguments[index + 1] else ""
            index <- index + 2
        | "-h"
        | "--help" ->
            showHelp <- true
        | unknown ->
            eprintfn "Unknown arg: %s" unknown
            usage ()
            parseError <- true

    if showHelp then
        usage ()
        0
    elif parseError then
        2
    else
        match findExecutable "uv" with
        | None ->
            eprintfn "uv required but missing."
            1
        | Some uvPath ->
            match findExecutable "adb" with
            | None ->
                eprintfn "adb required but missing."
                1
            | Some adbPath ->
                if String.IsNullOrEmpty(outputPerfData) then
                    outputPerfData <- "/tmp/openclaw-startup-" + DateTime.Now.ToString("yyyyMMdd-HHmmss", CultureInfo.InvariantCulture) + ".perf.data"

                let adbExitCode, adbOutput, _ = runCapture adbPath [ "devices" ] Environment.CurrentDirectory
                if adbExitCode <> 0 then
                    adbExitCode
                else
                    let deviceCount =
                        adbOutput.Split([| '\n'; '\r' |], StringSplitOptions.RemoveEmptyEntries)
                        |> Array.skip (min 1 (adbOutput.Split([| '\n'; '\r' |], StringSplitOptions.RemoveEmptyEntries).Length))
                        |> Array.sumBy (fun line ->
                            let fields = Regex.Split(line.Trim(), @"\s+")
                            if fields.Length > 1 && fields[1] = "device" then 1 else 0)

                    if deviceCount < 1 then
                        eprintfn "No connected Android device (adb state=device)."
                        1
                    else
                        let ndkHome = Environment.GetEnvironmentVariable("ANDROID_NDK_HOME")
                        let ndkRoot = Environment.GetEnvironmentVariable("ANDROID_NDK_ROOT")
                        let validProfiler path = File.Exists(Path.Combine(path, "simpleperf", "app_profiler.py"))
                        let simpleperfDirectory =
                            if not (String.IsNullOrEmpty(ndkHome)) && validProfiler ndkHome then
                                Some(Path.Combine(ndkHome, "simpleperf"))
                            elif not (String.IsNullOrEmpty(ndkRoot)) && validProfiler ndkRoot then
                                Some(Path.Combine(ndkRoot, "simpleperf"))
                            else
                                let home =
                                    match Environment.GetEnvironmentVariable("HOME") with
                                    | null
                                    | "" -> Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)
                                    | value -> value
                                let ndkDirectory = Path.Combine(home, "Library", "Android", "sdk", "ndk")
                                if Directory.Exists(ndkDirectory) then
                                    Directory.GetDirectories(ndkDirectory)
                                    |> Array.map (fun directory -> Path.Combine(directory, "simpleperf"))
                                    |> Array.sortWith (fun a b -> naturalCompare a b)
                                    |> Array.tryLast
                                    |> Option.filter (fun path -> File.Exists(Path.Combine(path, "app_profiler.py")))
                                else
                                    None

                        match simpleperfDirectory with
                        | None ->
                            eprintfn "simpleperf not found. Set ANDROID_NDK_HOME or install NDK under ~/Library/Android/sdk/ndk/."
                            1
                        | Some simpleperfDir ->
                            let appProfiler = Path.Combine(simpleperfDir, "app_profiler.py")
                            let reportPy = Path.Combine(simpleperfDir, "report.py")
                            let ndkPath = Path.GetFullPath(Path.Combine(simpleperfDir, ".."))
                            let temporaryDirectory =
                                Path.Combine(Path.GetTempPath(), "openclaw-android-hotspots." + Guid.NewGuid().ToString("N").Substring(0, 6))
                            Directory.CreateDirectory(temporaryDirectory) |> ignore

                            try
                                let installLog = Path.Combine(temporaryDirectory, "install.log")
                                let installExitCode =
                                    runMergedToFile
                                        (Path.Combine(androidDirectory, "gradlew"))
                                        [ ":app:installDebug"; "--console=plain" ]
                                        androidDirectory
                                        installLog

                                if installExitCode <> 0 then
                                    installExitCode
                                else
                                    let captureLog = Path.Combine(temporaryDirectory, "capture.log")
                                    let captureArguments =
                                        [ "run"; "--no-project"; "python3"; appProfiler
                                          "-p"; package
                                          "-a"; activity
                                          "-o"; outputPerfData
                                          "--ndk_path"; ndkPath
                                          "-r"; "-e task-clock:u -f 1000 -g --duration " + durationSeconds ]
                                    let captureExitCode = runMergedToFile uvPath captureArguments androidDirectory captureLog

                                    if captureExitCode <> 0 then
                                        eprintfn "simpleperf capture failed. tail(capture_log):"
                                        let captureLines = File.ReadAllLines(captureLog)
                                        captureLines
                                        |> Array.skip (max 0 (captureLines.Length - 120))
                                        |> Array.iter (fun line -> eprintfn "%s" line)
                                        1
                                    else
                                        let dsoCsv = Path.Combine(temporaryDirectory, "dso.csv")
                                        let symbolsCsv = Path.Combine(temporaryDirectory, "symbols.csv")
                                        let childrenTxt = Path.Combine(temporaryDirectory, "children.txt")
                                        let reportDsoError = Path.Combine(temporaryDirectory, "report-dso.err")
                                        let reportSymbolsError = Path.Combine(temporaryDirectory, "report-symbols.err")
                                        let reportChildrenError = Path.Combine(temporaryDirectory, "report-children.err")

                                        let runReport outputPath errorPath reportArguments =
                                            runToFiles uvPath
                                                ([ "run"; "--no-project"; "python3"; reportPy ] @ reportArguments)
                                                androidDirectory outputPath errorPath

                                        let dsoExitCode =
                                            runReport dsoCsv reportDsoError
                                                [ "-i"; outputPerfData
                                                  "--sort"; "dso"
                                                  "--csv"
                                                  "--csv-separator"; "|"
                                                  "--include-process-name"; package ]

                                        if dsoExitCode <> 0 then
                                            dsoExitCode
                                        else
                                            let symbolsExitCode =
                                                runReport symbolsCsv reportSymbolsError
                                                    [ "-i"; outputPerfData
                                                      "--sort"; "dso,symbol"
                                                      "--csv"
                                                      "--csv-separator"; "|"
                                                      "--include-process-name"; package ]

                                            if symbolsExitCode <> 0 then
                                                symbolsExitCode
                                            else
                                                let childrenExitCode =
                                                    runReport childrenTxt reportChildrenError
                                                        [ "-i"; outputPerfData
                                                          "--children"
                                                          "--sort"; "dso,symbol"
                                                          "-n"
                                                          "--percent-limit"; "0.2"
                                                          "--include-process-name"; package ]

                                                if childrenExitCode <> 0 then
                                                    childrenExitCode
                                                else
                                                    printfn "perf_data=%s" outputPerfData
                                                    printfn ""
                                                    printfn "top_dso_self:"
                                                    printSummary dsoCsv 10 false
                                                    printfn ""
                                                    printfn "top_symbols_self:"
                                                    printSummary symbolsCsv 20 true
                                                    printfn ""
                                                    printfn "app_path_clues_children:"
                                                    let cluePattern = Regex(@"androidx\.compose|MainActivity|NodeRuntime|NodeForegroundService|SecurePrefs|WebView|libwebviewchromium")
                                                    File.ReadAllLines(childrenTxt)
                                                    |> Array.filter (fun line -> cluePattern.IsMatch(line))
                                                    |> Array.truncate 20
                                                    |> Array.iter (fun line -> printfn "%s" line)
                                                    0
                            finally
                                if Directory.Exists(temporaryDirectory) then
                                    Directory.Delete(temporaryDirectory, true)

Environment.Exit(main())
