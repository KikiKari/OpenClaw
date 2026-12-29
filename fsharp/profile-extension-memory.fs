// abstraction-provenance: {"artifact_sha256": "82ee47afc6fb50e57e670a93e08f0464cbc680d9466643f54d0147cd38b38d22", "source_sha256": "93ecf5d3490bf6c88b3f288ec409b9375009242d467e26772ba3a10251e1d9b7", "target_language": "fsharp"}
// profile-extension-memory.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/profile-extension-memory.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Collections.Concurrent
open System.Diagnostics
open System.Globalization
open System.IO
open System.Text
open System.Text.Json
open System.Text.Json.Nodes
open System.Text.RegularExpressions
open System.Threading.Tasks

let defaultConcurrency = 6
let defaultTimeoutMs = 90_000
let defaultCombinedTimeoutMs = 180_000
let defaultTop = 10
let rssMarker = "__OPENCLAW_MAX_RSS_KB__="

type Options =
    { Extensions: string list
      Concurrency: int
      TimeoutMs: int
      CombinedTimeoutMs: int
      Top: int
      JsonPath: string option
      SkipCombined: bool }

type ExtensionEntry =
    { Dir: string
      File: string }

type CaseResult =
    { Name: string
      Code: int option
      TimedOut: bool
      Stdout: string
      Stderr: string
      MaxRssMb: float option }

type ExtensionResult =
    { Dir: string
      File: string
      Status: string
      MaxRssMb: float option
      DeltaFromBaselineMb: float option
      StderrPreview: string }

let printHelp () =
    printfn """Usage: node scripts/profile-extension-memory.mjs [options]

Profiles peak RSS for built bundled plugin entrypoints.
Run pnpm build first if you want stats for the latest source changes.

Options:
  --extension, -e <id>     Limit profiling to one or more extension ids (repeatable)
  --concurrency <n>        Number of per-extension workers (default: %d)
  --timeout-ms <ms>        Per-extension timeout in milliseconds (default: %d)
  --combined-timeout-ms <ms>
                           Combined-import timeout in milliseconds (default: %d)
  --top <n>                Show top N entries by delta from baseline (default: %d)
  --json <path>            Write full JSON report to this path
  --skip-combined          Skip the combined all-imports measurement
  --help                   Show this help

Examples:
  pnpm test:extensions:memory
  pnpm test:extensions:memory -- --extension discord
  pnpm test:extensions:memory -- --extension discord --extension telegram --skip-combined
""" defaultConcurrency defaultTimeoutMs defaultCombinedTimeoutMs defaultTop

let parsePositiveInt raw flagName =
    let text = if isNull raw then "" else raw
    let matched = Regex.Match(text, @"^\s*([+-]?\d+)")
    let mutable parsed = 0L

    if not matched.Success
       || not (Int64.TryParse(matched.Groups[1].Value, NumberStyles.Integer, CultureInfo.InvariantCulture, &parsed))
       || parsed <= 0L
       || parsed > int64 Int32.MaxValue then
        raise (Exception($"{flagName} must be a positive integer"))

    int parsed

let parseArgs (argv: string array) =
    let extensions = ResizeArray<string>()
    let mutable concurrency = defaultConcurrency
    let mutable timeoutMs = defaultTimeoutMs
    let mutable combinedTimeoutMs = defaultCombinedTimeoutMs
    let mutable top = defaultTop
    let mutable jsonPath: string option = None
    let mutable skipCombined = false
    let mutable index = 0

    while index < argv.Length do
        let arg = argv[index]

        let nextValue () =
            if index + 1 < argv.Length then argv[index + 1] else null

        match arg with
        | "--" -> ()
        | "--extension"
        | "-e" ->
            let next = nextValue ()
            if String.IsNullOrEmpty next then
                raise (Exception($"{arg} requires a value"))
            extensions.Add next
            index <- index + 1
        | "--concurrency" ->
            concurrency <- parsePositiveInt (nextValue ()) arg
            index <- index + 1
        | "--timeout-ms" ->
            timeoutMs <- parsePositiveInt (nextValue ()) arg
            index <- index + 1
        | "--combined-timeout-ms" ->
            combinedTimeoutMs <- parsePositiveInt (nextValue ()) arg
            index <- index + 1
        | "--top" ->
            top <- parsePositiveInt (nextValue ()) arg
            index <- index + 1
        | "--json" ->
            let next = nextValue ()
            if String.IsNullOrEmpty next then
                raise (Exception($"{arg} requires a value"))
            jsonPath <- Some(Path.GetFullPath next)
            index <- index + 1
        | "--skip-combined" -> skipCombined <- true
        | "--help"
        | "-h" ->
            printHelp ()
            Environment.Exit 0
        | _ -> raise (Exception($"Unknown argument: {arg}"))

        index <- index + 1

    { Extensions = List.ofSeq extensions
      Concurrency = concurrency
      TimeoutMs = timeoutMs
      CombinedTimeoutMs = combinedTimeoutMs
      Top = top
      JsonPath = jsonPath
      SkipCombined = skipCombined }

let parseMaxRssMb (stderr: string) =
    let matches = Regex.Matches(stderr, "^" + Regex.Escape rssMarker + @"(\d+)\s*$", RegexOptions.Multiline)
    if matches.Count = 0 then
        None
    else
        let last = matches[matches.Count - 1]
        Some(Double.Parse(last.Groups[1].Value, CultureInfo.InvariantCulture) / 1024.0)

let summarizeStderr (stderr: string) lines =
    stderr.Trim().Split('\n')
    |> Array.map (fun line -> line.TrimEnd('\r'))
    |> Array.filter (fun line -> not (String.IsNullOrWhiteSpace line))
    |> Array.truncate lines
    |> String.concat "\n"

let buildImportBody (entryFiles: string list) label =
    let imports =
        entryFiles
        |> List.map (fun filePath -> $"await import({JsonSerializer.Serialize filePath});")
        |> String.concat "\n"

    $"{imports}\nconsole.log({JsonSerializer.Serialize label});\nprocess.exit(0);\n"

let runCase repoRoot envVars hookPath name body timeoutMs =
    task {
        use process = new Process()
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- "node"
        startInfo.WorkingDirectory <- repoRoot
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.CreateNoWindow <- true

        startInfo.ArgumentList.Add "--import"
        startInfo.ArgumentList.Add hookPath
        startInfo.ArgumentList.Add "--input-type=module"
        startInfo.ArgumentList.Add "--eval"
        startInfo.ArgumentList.Add body

        for KeyValue(key, value) in envVars do
            startInfo.Environment[key] <- value

        process.StartInfo <- startInfo

        if not (process.Start()) then
            raise (Exception("Failed to start Node.js"))

        let stdoutTask = process.StandardOutput.ReadToEndAsync()
        let stderrTask = process.StandardError.ReadToEndAsync()
        let exitTask = process.WaitForExitAsync()
        let timeoutTask = Task.Delay timeoutMs
        let! completed = Task.WhenAny(exitTask, timeoutTask)
        let timedOut = not (Object.ReferenceEquals(completed, exitTask))

        if timedOut then
            try
                process.Kill(true)
            with _ ->
                ()

        do! exitTask
        let! stdout = stdoutTask
        let! stderr = stderrTask

        return
            { Name = name
              Code = Some process.ExitCode
              TimedOut = timedOut
              Stdout = stdout
              Stderr = stderr
              MaxRssMb = parseMaxRssMb stderr }
    }

let statusOf (result: CaseResult) =
    if result.TimedOut then "timeout"
    elif result.Code = Some 0 then "ok"
    else "fail"

let findExtensionEntries repoRoot =
    let extensionsDir = Path.Combine(repoRoot, "dist", "extensions")

    if not (Directory.Exists extensionsDir) then
        raise (Exception("dist/extensions not found. Run pnpm build first."))

    let entries =
        Directory.GetDirectories extensionsDir
        |> Array.map (fun dir ->
            let name = Path.GetFileName dir
            { Dir = name
              File = Path.Combine(dir, "index.js") })
        |> Array.filter (fun entry -> File.Exists entry.File)
        |> Array.sortWith (fun a b -> String.Compare(a.Dir, b.Dir, StringComparison.CurrentCulture))

    if entries.Length = 0 then
        raise (Exception("No built bundled plugin entrypoints found in the dist plugin tree"))

    entries

let jsonValue value = JsonValue.Create(value) :> JsonNode

let jsonNullableFloat value =
    match value with
    | Some number -> jsonValue number
    | None -> null

let resultToJson (entry: ExtensionResult) =
    let obj = JsonObject()
    obj["dir"] <- jsonValue entry.Dir
    obj["file"] <- jsonValue entry.File
    obj["status"] <- jsonValue entry.Status
    obj["maxRssMb"] <- jsonNullableFloat entry.MaxRssMb
    obj["deltaFromBaselineMb"] <- jsonNullableFloat entry.DeltaFromBaselineMb
    obj["stderrPreview"] <- jsonValue entry.StderrPreview
    obj

let main () =
    task {
        let options = parseArgs (Environment.GetCommandLineArgs() |> Array.skip 1)
        let repoRoot = Environment.CurrentDirectory
        let allEntries = findExtensionEntries repoRoot

        let selectedEntries =
            if List.isEmpty options.Extensions then
                allEntries
            else
                allEntries
                |> Array.filter (fun entry -> List.contains entry.Dir options.Extensions)

        let missing =
            options.Extensions
            |> List.filter (fun id -> not (allEntries |> Array.exists (fun entry -> entry.Dir = id)))

        if not (List.isEmpty missing) then
            raise (Exception($"Unknown built extension ids: {String.Join(", ", missing)}"))

        if selectedEntries.Length = 0 then
            raise (Exception("No extensions selected for profiling"))

        let tmpHome = Path.Combine(Path.GetTempPath(), "openclaw-extension-memory-" + Guid.NewGuid().ToString("N"))
        Directory.CreateDirectory tmpHome |> ignore

        let hookPath = Path.Combine(tmpHome, "measure-rss.mjs")
        let jsonPath =
            options.JsonPath
            |> Option.defaultValue (Path.Combine(Path.GetTempPath(), "openclaw-extension-memory.json"))

        let hookContent =
            String.Join(
                "\n",
                [| "process.on('exit', () => {"
                   "  const usage = typeof process.resourceUsage === 'function' ? process.resourceUsage() : null;"
                   $"  if (usage && typeof usage.maxRSS === 'number') console.error('{rssMarker}' + String(usage.maxRSS));"
                   "});"
                   "" |]
            )

        File.WriteAllText(hookPath, hookContent, UTF8Encoding(false))

        let envVars = Dictionary<string, string>(StringComparer.Ordinal)
        for KeyValue(key, value) in Environment.GetEnvironmentVariables() do
            envVars[string key] <- string value

        envVars["HOME"] <- tmpHome
        envVars["USERPROFILE"] <- tmpHome
        envVars["XDG_CONFIG_HOME"] <- Path.Combine(tmpHome, ".config")
        envVars["XDG_DATA_HOME"] <- Path.Combine(tmpHome, ".local", "share")
        envVars["XDG_CACHE_HOME"] <- Path.Combine(tmpHome, ".cache")
        envVars["NODE_DISABLE_COMPILE_CACHE"] <- "1"
        envVars["OPENCLAW_NO_RESPAWN"] <- "1"

        if not (envVars.ContainsKey "TERM") || String.IsNullOrEmpty envVars["TERM"] then
            envVars["TERM"] <- "dumb"

        if not (envVars.ContainsKey "LANG") || String.IsNullOrEmpty envVars["LANG"] then
            envVars["LANG"] <- "C.UTF-8"

        try
            let! baseline =
                runCase repoRoot envVars hookPath "baseline" "process.exit(0)" options.TimeoutMs

            let! combined =
                if options.SkipCombined then
                    Task.FromResult None
                else
                    task {
                        let body =
                            selectedEntries
                            |> Array.map (fun entry -> entry.File)
                            |> Array.toList
                            |> fun files -> buildImportBody files "IMPORTED_ALL"

                        let! result =
                            runCase repoRoot envVars hookPath "combined" body options.CombinedTimeoutMs

                        return Some result
                    }

            let pending = Queue<ExtensionEntry>(selectedEntries)
            let pendingLock = obj ()
            let results = ConcurrentBag<ExtensionResult>()

            let takeNext () =
                lock pendingLock (fun () ->
                    if pending.Count = 0 then None else Some(pending.Dequeue()))

            let rec worker () =
                task {
                    match takeNext () with
                    | None -> ()
                    | Some entry ->
                        let body = buildImportBody [ entry.File ] "IMPORTED"
                        let! result = runCase repoRoot envVars hookPath entry.Dir body options.TimeoutMs

                        let delta =
                            match result.MaxRssMb, baseline.MaxRssMb with
                            | Some measured, Some baseValue -> Some(measured - baseValue)
                            | _ -> None

                        let extensionResult =
                            { Dir = entry.Dir
                              File = entry.File
                              Status = statusOf result
                              MaxRssMb = result.MaxRssMb
                              DeltaFromBaselineMb = delta
                              StderrPreview = summarizeStderr result.Stderr 8 }

                        results.Add extensionResult

                        let rss =
                            match result.MaxRssMb with
                            | None -> "n/a"
                            | Some value -> $"{value:F1} MB"

                        printfn "[extension-memory] %s: %s %s" entry.Dir extensionResult.Status rss
                        do! worker ()
                }

            let workerCount = min options.Concurrency selectedEntries.Length
            let workers = Array.init workerCount (fun _ -> worker ())
            do! Task.WhenAll workers

            let sortedResults =
                results
                |> Seq.sortWith (fun a b -> String.Compare(a.Dir, b.Dir, StringComparison.CurrentCulture))
                |> Seq.toArray

            let top =
                sortedResults
                |> Array.filter (fun entry -> entry.Status = "ok" && entry.DeltaFromBaselineMb.IsSome)
                |> Array.sortByDescending (fun entry -> entry.DeltaFromBaselineMb.Value)
                |> Array.truncate options.Top

            let report = JsonObject()
            report["generatedAt"] <- jsonValue (DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture))
            report["repoRoot"] <- jsonValue repoRoot

            let selectedJson = JsonArray()
            for entry in selectedEntries do
                selectedJson.Add(jsonValue entry.Dir)
            report["selectedExtensions"] <- selectedJson

            let baselineJson = JsonObject()
            baselineJson["status"] <- jsonValue (statusOf baseline)
            baselineJson["maxRssMb"] <- jsonNullableFloat baseline.MaxRssMb
            report["baseline"] <- baselineJson

            match combined with
            | None -> report["combined"] <- null
            | Some combinedResult ->
                let combinedJson = JsonObject()
                combinedJson["status"] <- jsonValue (statusOf combinedResult)
                combinedJson["maxRssMb"] <- jsonNullableFloat combinedResult.MaxRssMb
                combinedJson["stderrPreview"] <- jsonValue (summarizeStderr combinedResult.Stderr 12)
                report["combined"] <- combinedJson

            let countsJson = JsonObject()
            countsJson["totalEntries"] <- jsonValue selectedEntries.Length
            countsJson["ok"] <- jsonValue (sortedResults |> Array.filter (fun entry -> entry.Status = "ok") |> Array.length)
            countsJson["fail"] <- jsonValue (sortedResults |> Array.filter (fun entry -> entry.Status = "fail") |> Array.length)
            countsJson["timeout"] <- jsonValue (sortedResults |> Array.filter (fun entry -> entry.Status = "timeout") |> Array.length)
            report["counts"] <- countsJson

            let optionsJson = JsonObject()
            optionsJson["concurrency"] <- jsonValue options.Concurrency
            optionsJson["timeoutMs"] <- jsonValue options.TimeoutMs
            optionsJson["combinedTimeoutMs"] <- jsonValue options.CombinedTimeoutMs
            optionsJson["skipCombined"] <- jsonValue options.SkipCombined
            report["options"] <- optionsJson

            let topJson = JsonArray()
            for entry in top do
                topJson.Add(resultToJson entry)
            report["topByDeltaMb"] <- topJson

            let resultsJson = JsonArray()
            for entry in sortedResults do
                resultsJson.Add(resultToJson entry)
            report["results"] <- resultsJson

            let serializerOptions = JsonSerializerOptions(WriteIndented = true)
            File.WriteAllText(jsonPath, report.ToJsonString(serializerOptions) + "\n", UTF8Encoding(false))

            printfn "[extension-memory] report: %s" jsonPath

            let summary = JsonObject()
            summary["baselineMb"] <- jsonNullableFloat baseline.MaxRssMb
            summary["combinedMb"] <-
                match combined with
                | Some result -> jsonNullableFloat result.MaxRssMb
                | None -> null

            let summaryCounts = JsonObject()
            summaryCounts["totalEntries"] <- jsonValue selectedEntries.Length
            summaryCounts["ok"] <- jsonValue (sortedResults |> Array.filter (fun entry -> entry.Status = "ok") |> Array.length)
            summaryCounts["fail"] <- jsonValue (sortedResults |> Array.filter (fun entry -> entry.Status = "fail") |> Array.length)
            summaryCounts["timeout"] <- jsonValue (sortedResults |> Array.filter (fun entry -> entry.Status = "timeout") |> Array.length)
            summary["counts"] <- summaryCounts

            let summaryTop = JsonArray()
            for entry in top do
                summaryTop.Add(resultToJson entry)
            summary["topByDeltaMb"] <- summaryTop

            printfn "%s" (summary.ToJsonString(serializerOptions))
        finally
            try
                Directory.Delete(tmpHome, true)
            with _ ->
                ()
    }

try
    main().GetAwaiter().GetResult()
with error ->
    let message =
        if String.IsNullOrEmpty error.Message then
            string error
        else
            error.Message

    eprintfn "[extension-memory] %s" message
    Environment.ExitCode <- 1
