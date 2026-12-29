// abstraction-provenance: {"artifact_sha256": "91fc7b74fc501a05afde530daf84d9f045627af44402196303a09505bef4fbfa", "source_sha256": "9da46bf831d7d99c68850d766b0c55de71b630dac716192c623cc171a4285e04", "target_language": "fsharp"}
// perf-online-benchmark.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/apps/android/scripts/perf-online-benchmark.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.Globalization
open System.IO
open System.Text.RegularExpressions
open System.Threading
open System.Threading.Tasks

let usage =
    """Usage:
  ./scripts/perf-online-benchmark.sh [options]

Measures the fully-online Android app path on a connected device/emulator.
Assumes the app can reach a live gateway and will show "Connected" in the UI.

Options:
  --device <serial>          adb device serial
  --package <pkg>            package name (default: ai.openclaw.app)
  --activity <activity>      launch activity (default: .MainActivity)
  --skip-install             skip :app:installDebug
  --launch-runs <n>          launch-to-connected runs (default: 4)
  --screen-loops <n>         screen benchmark loops (default: 6)
  --chat-loops <n>           chat benchmark loops (default: 8)
  --screen-mode <mode>       transition | scroll (default: transition)
  --chat-mode <mode>         session-switch | scroll (default: session-switch)
  -h, --help                 show help"""

let invariant = CultureInfo.InvariantCulture

let formatFloat1 (value: float) = value.ToString("F1", invariant)

let execute
    (executable: string)
    (arguments: string list)
    (workingDirectory: string option)
    (ignoreExitCode: bool)
    =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- executable
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    match workingDirectory with
    | Some directory -> startInfo.WorkingDirectory <- directory
    | None -> ()

    use process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        failwithf "Failed to start %s." executable

    let stdoutTask = process.StandardOutput.ReadToEndAsync()
    let stderrTask = process.StandardError.ReadToEndAsync()
    process.WaitForExit()

    let stdout = stdoutTask.GetAwaiter().GetResult()
    let stderr = stderrTask.GetAwaiter().GetResult()

    if process.ExitCode <> 0 && not ignoreExitCode then
        let details = (stdout + stderr).Trim()
        if String.IsNullOrWhiteSpace(details) then
            failwithf "%s exited with status %d." executable process.ExitCode
        else
            failwithf "%s exited with status %d: %s" executable process.ExitCode details

    stdout, stderr

let ensureExecutableExists (name: string) =
    let pathValue = Environment.GetEnvironmentVariable("PATH")
    let paths =
        if String.IsNullOrEmpty(pathValue) then
            [||]
        else
            pathValue.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)

    let extensions =
        if OperatingSystem.IsWindows() then
            let pathExt = Environment.GetEnvironmentVariable("PATHEXT")
            if String.IsNullOrEmpty(pathExt) then [| ""; ".exe"; ".bat"; ".cmd" |]
            else
                Array.append [| "" |] (pathExt.Split(';', StringSplitOptions.RemoveEmptyEntries))
        else
            [| "" |]

    let found =
        paths
        |> Array.exists (fun directory ->
            extensions
            |> Array.exists (fun extension ->
                File.Exists(Path.Combine(directory, name + extension))))

    if not found then
        eprintfn "%s required but missing." name
        Environment.Exit(1)

let main (argv: string array) =
    let scriptDir = __SOURCE_DIRECTORY__
    let androidDir = Path.GetFullPath(Path.Combine(scriptDir, ".."))
    let resultsDir = Path.Combine(androidDir, "benchmark", "results")

    let mutable packageName = "ai.openclaw.app"
    let mutable activity = ".MainActivity"
    let mutable deviceSerial = ""
    let mutable installApp = true
    let mutable launchRuns = "4"
    let mutable screenLoops = "6"
    let mutable chatLoops = "8"
    let mutable pollAttempts = "40"
    let pollIntervalSeconds = 0.3
    let mutable screenMode = "transition"
    let mutable chatMode = "session-switch"
    let mutable showHelp = false
    let mutable parseError: string option = None

    let mutable index = 0

    let setOptionValue optionName setter =
        if index + 1 >= argv.Length then
            parseError <- Some(sprintf "Missing value for %s." optionName)
            index <- argv.Length
        else
            setter argv[index + 1]
            index <- index + 2

    while index < argv.Length && parseError.IsNone && not showHelp do
        match argv[index] with
        | "--device" -> setOptionValue "--device" (fun value -> deviceSerial <- value)
        | "--package" -> setOptionValue "--package" (fun value -> packageName <- value)
        | "--activity" -> setOptionValue "--activity" (fun value -> activity <- value)
        | "--launch-runs" -> setOptionValue "--launch-runs" (fun value -> launchRuns <- value)
        | "--screen-loops" -> setOptionValue "--screen-loops" (fun value -> screenLoops <- value)
        | "--chat-loops" -> setOptionValue "--chat-loops" (fun value -> chatLoops <- value)
        | "--screen-mode" -> setOptionValue "--screen-mode" (fun value -> screenMode <- value)
        | "--chat-mode" -> setOptionValue "--chat-mode" (fun value -> chatMode <- value)
        | "--skip-install" ->
            installApp <- false
            index <- index + 1
        | "-h"
        | "--help" ->
            showHelp <- true
            index <- index + 1
        | unknown ->
            parseError <- Some(sprintf "Unknown arg: %s" unknown)

    match parseError with
    | Some message ->
        eprintfn "%s" message
        eprintfn "%s" usage
        2
    | None when showHelp ->
        printfn "%s" usage
        0
    | None ->
        try
            ensureExecutableExists "adb"

            let adb (arguments: string list) =
                let fullArguments =
                    if String.IsNullOrEmpty(deviceSerial) then arguments
                    else [ "-s"; deviceSerial ] @ arguments

                execute "adb" fullArguments None false |> fst

            let devicesOutput = execute "adb" [ "devices" ] None false |> fst
            let deviceCount =
                devicesOutput.Split('\n', StringSplitOptions.RemoveEmptyEntries)
                |> Array.skip (min 1 (devicesOutput.Split('\n', StringSplitOptions.RemoveEmptyEntries).Length))
                |> Array.filter (fun line ->
                    let fields = Regex.Split(line.Trim(), @"\s+")
                    fields.Length >= 2 && fields[1] = "device")
                |> Array.length

            if String.IsNullOrEmpty(deviceSerial) && deviceCount < 1 then
                eprintfn "No connected Android device (adb state=device)."
                1
            elif String.IsNullOrEmpty(deviceSerial) && deviceCount > 1 then
                eprintfn "Multiple adb devices found. Pass --device <serial>."
                let details = execute "adb" [ "devices"; "-l" ] None true |> fst
                eprintf "%s" details
                1
            elif screenMode <> "transition" && screenMode <> "scroll" then
                eprintfn "Unsupported --screen-mode: %s" screenMode
                2
            elif chatMode <> "session-switch" && chatMode <> "scroll" then
                eprintfn "Unsupported --chat-mode: %s" chatMode
                2
            else
                Directory.CreateDirectory(resultsDir) |> ignore
                let timestamp = DateTime.Now.ToString("yyyyMMdd-HHmmss", invariant)
                let runDir = Path.Combine(resultsDir, "online-" + timestamp)
                Directory.CreateDirectory(runDir) |> ignore

                let summaryFile = Path.Combine(runDir, "summary.txt")

                let writeSummaryLine line =
                    File.AppendAllText(summaryFile, line + Environment.NewLine)

                let cleanup () =
                    if Directory.Exists(runDir) then
                        for file in Directory.GetFiles(runDir, "ui-*.xml") do
                            try File.Delete(file) with _ -> ()

                try
                    if installApp then
                        let gradleWrapper = Path.Combine(androidDir, "gradlew")
                        let _, _ =
                            execute gradleWrapper [ ":app:installDebug"; "--console=plain" ] (Some androidDir) false
                        ()

                    let displayOutput = adb [ "shell"; "wm"; "size" ]
                    let displayMatch = Regex.Match(displayOutput, @"Physical size:\s*(\d+)x(\d+)")
                    if not displayMatch.Success then
                        failwith "Failed to read device display size."

                    let displayWidth = Int32.Parse(displayMatch.Groups[1].Value, invariant)
                    let displayHeight = Int32.Parse(displayMatch.Groups[2].Value, invariant)

                    let pctOf total pct = int (float total * pct)

                    let tabConnectX = pctOf displayWidth 0.11
                    let tabChatX = pctOf displayWidth 0.31
                    let tabScreenX = pctOf displayWidth 0.69
                    let tabY = pctOf displayHeight 0.93
                    let chatSessionY = pctOf displayHeight 0.13
                    let chatSessionLeftX = pctOf displayWidth 0.16
                    let chatSessionRightX = pctOf displayWidth 0.85
                    let centerX = pctOf displayWidth 0.50
                    let screenSwipeTopY = pctOf displayHeight 0.27
                    let screenSwipeMidY = pctOf displayHeight 0.38
                    let screenSwipeLowY = pctOf displayHeight 0.75
                    let screenSwipeBottomY = pctOf displayHeight 0.77
                    let chatSwipeTopY = pctOf displayHeight 0.29
                    let chatSwipeMidY = pctOf displayHeight 0.38
                    let chatSwipeBottomY = pctOf displayHeight 0.71

                    let dumpUi name =
                        let remotePath = "/sdcard/" + name + ".xml"
                        adb [ "shell"; "uiautomator"; "dump"; remotePath ] |> ignore
                        let contents = adb [ "shell"; "cat"; remotePath ]
                        let file = Path.Combine(runDir, "ui-" + name + ".xml")
                        File.WriteAllText(file, contents)
                        file

                    let uiHas pattern name =
                        let file = dumpUi name
                        Regex.IsMatch(File.ReadAllText(file), pattern)

                    let waitForPattern pattern prefix =
                        let mutable found = false
                        let mutable attempt = 1
                        while attempt <= Int32.Parse(pollAttempts, invariant) && not found do
                            found <- uiHas pattern (sprintf "%s-%d" prefix attempt)
                            if not found then
                                Thread.Sleep(TimeSpan.FromSeconds(pollIntervalSeconds))
                            attempt <- attempt + 1
                        found

                    let ensureConnected () =
                        if not (waitForPattern "text=\"Connected\"" "connected") then
                            failwith "App never reached visible Connected state."

                    let ensureScreenOnline () =
                        adb [ "shell"; "input"; "tap"; string tabScreenX; string tabY ] |> ignore
                        Thread.Sleep(TimeSpan.FromSeconds(2.0))
                        if not (uiHas @"android\.webkit\.WebView" "screen") then
                            failwith "Screen benchmark expected a live WebView."

                    let ensureChatOnline () =
                        adb [ "shell"; "input"; "tap"; string tabChatX; string tabY ] |> ignore
                        Thread.Sleep(TimeSpan.FromSeconds(2.0))
                        if not (uiHas "Type a message" "chat") then
                            failwith "Chat benchmark expected the live chat composer."

                    let captureMem file =
                        let output = adb [ "shell"; "dumpsys"; "meminfo"; packageName ]
                        File.WriteAllText(file, output)

                    let startCpuSampler file samples =
                        File.WriteAllText(file, "")
                        Task.Run(fun () ->
                            for _ in 1 .. samples do
                                let topOutput = adb [ "shell"; "top"; "-b"; "-n"; "1" ]
                                let values =
                                    topOutput.Split('\n')
                                    |> Array.choose (fun line ->
                                        let fields =
                                            Regex.Split(line.Trim(), @"\s+")
                                            |> Array.filter (String.IsNullOrEmpty >> not)

                                        if fields.Length >= 9 && fields[fields.Length - 1] = packageName then
                                            Some fields[8]
                                        else
                                            None)

                                if values.Length > 0 then
                                    File.AppendAllText(file, String.Join(Environment.NewLine, values) + Environment.NewLine)

                                Thread.Sleep(TimeSpan.FromSeconds(0.5)))

                    let numericLines file =
                        File.ReadAllLines(file)
                        |> Array.choose (fun line ->
                            match Double.TryParse(line.Trim(), NumberStyles.Float, invariant) with
                            | true, value -> Some(line.Trim(), value)
                            | _ -> None)

                    let summarizeCpu file prefix =
                        let samples = numericLines file
                        let avg =
                            if samples.Length = 0 then 0.0
                            else samples |> Array.averageBy snd
                        let sorted = samples |> Array.map snd |> Array.sort
                        let median =
                            if sorted.Length = 0 then 0.0
                            elif sorted.Length % 2 = 1 then sorted[sorted.Length / 2]
                            else (sorted[sorted.Length / 2 - 1] + sorted[sorted.Length / 2]) / 2.0
                        let peak =
                            if samples.Length = 0 then ""
                            else samples |> Array.maxBy snd |> fst
                        writeSummaryLine (sprintf "%s.cpu_avg_pct=%s" prefix (formatFloat1 avg))
                        writeSummaryLine (sprintf "%s.cpu_median_pct=%s" prefix (formatFloat1 median))
                        writeSummaryLine (sprintf "%s.cpu_peak_pct=%s" prefix peak)
                        writeSummaryLine (sprintf "%s.cpu_count=%d" prefix samples.Length)

                    let summarizeMem file prefix =
                        for line in File.ReadLines(file) do
                            let fields =
                                Regex.Split(line.Trim(), @"\s+")
                                |> Array.filter (String.IsNullOrEmpty >> not)

                            if line.Contains("TOTAL PSS:") && fields.Length >= 6 then
                                writeSummaryLine (sprintf "%s.pss_kb=%s" prefix fields[2])
                                writeSummaryLine (sprintf "%s.rss_kb=%s" prefix fields[5])
                            if line.Contains("Graphics:") && fields.Length >= 2 then
                                writeSummaryLine (sprintf "%s.graphics_kb=%s" prefix fields[1])
                            if line.Contains("WebViews:") && fields.Length >= 1 then
                                writeSummaryLine (sprintf "%s.webviews=%s" prefix fields[fields.Length - 1])

                    let summarizeGfx file prefix =
                        for line in File.ReadLines(file) do
                            let fields =
                                Regex.Split(line.Trim(), @"\s+")
                                |> Array.filter (String.IsNullOrEmpty >> not)

                            if line.Contains("Total frames rendered:") && fields.Length >= 4 then
                                writeSummaryLine (sprintf "%s.frames=%s" prefix fields[3])

                            if line.Contains("Janky frames:") && fields.Length >= 4 && fields[3].Contains("(") then
                                let percentage = Regex.Replace(fields[3], @"[()%]", "")
                                writeSummaryLine (sprintf "%s.janky_frames=%s" prefix fields[2])
                                writeSummaryLine (sprintf "%s.janky_pct=%s" prefix percentage)

                            let percentilePatterns =
                                [ ("50th percentile:", "p50_ms")
                                  ("90th percentile:", "p90_ms")
                                  ("95th percentile:", "p95_ms")
                                  ("99th percentile:", "p99_ms") ]

                            for marker, key in percentilePatterns do
                                if line.Contains(marker) && fields.Length >= 3 then
                                    let value = fields[2].Replace("ms", "")
                                    writeSummaryLine (sprintf "%s.%s=%s" prefix key value)

                    let measureLaunch () =
                        let launchRunsFile = Path.Combine(runDir, "launch-runs.txt")
                        File.WriteAllText(launchRunsFile, "")

                        for run in 1 .. Int32.Parse(launchRuns, invariant) do
                            adb [ "shell"; "am"; "force-stop"; packageName ] |> ignore
                            Thread.Sleep(TimeSpan.FromSeconds(1.0))
                            let startMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                            let amOutput = adb [ "shell"; "am"; "start"; "-W"; "-n"; packageName + "/" + activity ]

                            let totalTimeMatch = Regex.Match(amOutput, @"TotalTime:\s*(.*)")
                            let totalTime =
                                if totalTimeMatch.Success then totalTimeMatch.Groups[1].Value.Trim()
                                else "na"

                            let mutable connectedMs = "timeout"
                            let mutable attempt = 1
                            let attempts = Int32.Parse(pollAttempts, invariant)

                            while attempt <= attempts && connectedMs = "timeout" do
                                if uiHas "text=\"Connected\"" (sprintf "launch-run-%d" run) then
                                    let nowMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
                                    connectedMs <- string (nowMs - startMs)
                                else
                                    Thread.Sleep(TimeSpan.FromSeconds(pollIntervalSeconds))
                                attempt <- attempt + 1

                            let output =
                                sprintf "run=%d total_time_ms=%s connected_ms=%s" run totalTime connectedMs
                            printfn "%s" output
                            File.AppendAllText(launchRunsFile, output + Environment.NewLine)

                        let summarize key prefix =
                            let values =
                                File.ReadLines(launchRunsFile)
                                |> Seq.choose (fun line ->
                                    let matchValue = Regex.Match(line, key + @"=(\d+)")
                                    if matchValue.Success then
                                        match Int64.TryParse(matchValue.Groups[1].Value, invariant) with
                                        | true, value -> Some value
                                        | _ -> None
                                    else
                                        None)
                                |> Seq.toArray

                            if values.Length > 0 then
                                let average = float (Array.sum values) / float values.Length
                                let minimum = Array.min values
                                let maximum = Array.max values
                                writeSummaryLine (sprintf "%s_avg_ms=%s" prefix (formatFloat1 average))
                                writeSummaryLine (sprintf "%s_min_ms=%d" prefix minimum)
                                writeSummaryLine (sprintf "%s_max_ms=%d" prefix maximum)

                        summarize "total_time_ms" "launch.total_time"
                        summarize "connected_ms" "launch.connected"

                    let runScreenBenchmark () =
                        ensureScreenOnline()
                        captureMem (Path.Combine(runDir, "screen-mem-before.txt"))
                        adb [ "shell"; "dumpsys"; "gfxinfo"; packageName; "reset" ] |> ignore
                        let cpuTask = startCpuSampler (Path.Combine(runDir, "screen-cpu.txt")) 18

                        if screenMode = "transition" then
                            for _ in 1 .. Int32.Parse(screenLoops, invariant) do
                                adb [ "shell"; "input"; "tap"; string tabScreenX; string tabY ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(1.0))
                                adb [ "shell"; "input"; "tap"; string tabChatX; string tabY ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(0.8))
                        else
                            adb [ "shell"; "input"; "tap"; string tabScreenX; string tabY ] |> ignore
                            Thread.Sleep(TimeSpan.FromSeconds(1.5))
                            for _ in 1 .. Int32.Parse(screenLoops, invariant) do
                                adb [ "shell"; "input"; "swipe"; string centerX; string screenSwipeBottomY; string centerX; string screenSwipeTopY; "250" ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(0.35))
                                adb [ "shell"; "input"; "swipe"; string centerX; string screenSwipeMidY; string centerX; string screenSwipeLowY; "250" ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(0.35))

                        cpuTask.GetAwaiter().GetResult()
                        File.WriteAllText(Path.Combine(runDir, "screen-gfx.txt"), adb [ "shell"; "dumpsys"; "gfxinfo"; packageName ])
                        captureMem (Path.Combine(runDir, "screen-mem-after.txt"))
                        summarizeGfx (Path.Combine(runDir, "screen-gfx.txt")) "screen"
                        summarizeCpu (Path.Combine(runDir, "screen-cpu.txt")) "screen"
                        summarizeMem (Path.Combine(runDir, "screen-mem-before.txt")) "screen.before"
                        summarizeMem (Path.Combine(runDir, "screen-mem-after.txt")) "screen.after"

                    let runChatBenchmark () =
                        ensureChatOnline()
                        captureMem (Path.Combine(runDir, "chat-mem-before.txt"))
                        adb [ "shell"; "dumpsys"; "gfxinfo"; packageName; "reset" ] |> ignore
                        let cpuTask = startCpuSampler (Path.Combine(runDir, "chat-cpu.txt")) 18

                        if chatMode = "session-switch" then
                            for _ in 1 .. Int32.Parse(chatLoops, invariant) do
                                adb [ "shell"; "input"; "tap"; string chatSessionLeftX; string chatSessionY ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(0.8))
                                adb [ "shell"; "input"; "tap"; string chatSessionRightX; string chatSessionY ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(0.8))
                        else
                            for _ in 1 .. Int32.Parse(chatLoops, invariant) do
                                adb [ "shell"; "input"; "swipe"; string centerX; string chatSwipeBottomY; string centerX; string chatSwipeTopY; "250" ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(0.35))
                                adb [ "shell"; "input"; "swipe"; string centerX; string chatSwipeMidY; string centerX; string chatSwipeBottomY; "250" ] |> ignore
                                Thread.Sleep(TimeSpan.FromSeconds(0.35))

                        cpuTask.GetAwaiter().GetResult()
                        File.WriteAllText(Path.Combine(runDir, "chat-gfx.txt"), adb [ "shell"; "dumpsys"; "gfxinfo"; packageName ])
                        captureMem (Path.Combine(runDir, "chat-mem-after.txt"))
                        summarizeGfx (Path.Combine(runDir, "chat-gfx.txt")) "chat"
                        summarizeCpu (Path.Combine(runDir, "chat-cpu.txt")) "chat"
                        summarizeMem (Path.Combine(runDir, "chat-mem-before.txt")) "chat.before"
                        summarizeMem (Path.Combine(runDir, "chat-mem-after.txt")) "chat.after"

                    File.WriteAllText(
                        summaryFile,
                        sprintf "device.serial=%s%s" (if String.IsNullOrEmpty(deviceSerial) then "default" else deviceSerial) Environment.NewLine
                        + sprintf "device.display=%dx%d%s" displayWidth displayHeight Environment.NewLine
                        + sprintf "config.launch_runs=%s%s" launchRuns Environment.NewLine
                        + sprintf "config.screen_loops=%s%s" screenLoops Environment.NewLine
                        + sprintf "config.chat_loops=%s%s" chatLoops Environment.NewLine
                        + sprintf "config.screen_mode=%s%s" screenMode Environment.NewLine
                        + sprintf "config.chat_mode=%s%s" chatMode Environment.NewLine
                    )

                    ensureConnected()
                    measureLaunch()
                    ensureConnected()
                    runScreenBenchmark()
                    ensureConnected()
                    runChatBenchmark()

                    printfn "results_dir=%s" runDir
                    File.ReadAllText(summaryFile) |> printf "%s"
                    0
                finally
                    cleanup()
        with error ->
            eprintfn "%s" error.Message
            1

[<EntryPoint>]
let mainEntry argv = main argv
