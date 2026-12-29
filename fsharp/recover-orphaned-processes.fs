// abstraction-provenance: {"artifact_sha256": "dfbe7702b7a5bba0a41640d9cb660109aab9cd6404474e5a2b8b0612a02c2707", "source_sha256": "fb758d6839889536b8c614e3eeae8bf16b595283b7e0b680d6bbb9606448105e", "target_language": "fsharp"}
// recover-orphaned-processes.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/recover-orphaned-processes.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.ComponentModel
open System.Diagnostics
open System.Globalization
open System.IO
open System.Text.Json
open System.Text.Json.Serialization
open System.Text.RegularExpressions

[<CLIMutable>]
type OrphanedProcess =
    { pid: int
      cmd: string
      cwd: string
      started: string }

[<CLIMutable>]
type Output =
    { orphaned: OrphanedProcess array
      ts: string }

let usage () =
    Console.WriteLine("Usage: recover-orphaned-processes.sh")
    Console.WriteLine()
    Console.WriteLine("Scans for likely orphaned coding agent processes and prints JSON.")

let options =
    JsonSerializerOptions(
        Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    )

let runFileDetailed (file: string) (args: string list) =
    try
        use process = new Process()
        process.StartInfo.FileName <- file
        process.StartInfo.UseShellExecute <- false
        process.StartInfo.RedirectStandardOutput <- true
        process.StartInfo.RedirectStandardError <- true

        for arg in args do
            process.StartInfo.ArgumentList.Add(arg)

        if process.Start() then
            let stderrTask = process.StandardError.ReadToEndAsync()
            let stdout = process.StandardOutput.ReadToEnd()
            process.WaitForExit()
            stderrTask.GetAwaiter().GetResult() |> ignore
            stdout, false
        else
            "", false
    with
    | :? Win32Exception as ex when ex.NativeErrorCode = 2 -> "", true
    | :? FileNotFoundException -> "", true
    | _ -> "", false

let runFile file args =
    runFileDetailed file args |> fst

let resolveStarted pid =
    let started = runFile "ps" [ "-o"; "lstart="; "-p"; string pid ] |> fun value -> value.Trim()
    if started.Length > 0 then started else "unknown"

let resolveCwd pid =
    if OperatingSystem.IsLinux() then
        try
            let target = File.ResolveLinkTarget($"/proc/{pid}/cwd", true)
            if isNull target then "unknown" else target.FullName
        with
        | _ -> "unknown"
    else
        let lsof = runFile "lsof" [ "-a"; "-d"; "cwd"; "-p"; string pid; "-Fn" ]
        let matchResult = Regex.Match(lsof, @"^n(.+)$", RegexOptions.Multiline)
        if matchResult.Success then matchResult.Groups.[1].Value else "unknown"

let sanitizeCommand (cmd: string) =
    cmd
    |> fun value ->
        Regex.Replace(
            value,
            @"(--(?:token|api[-_]?key|password|secret|authorization)\s+)([^\s]+)",
            "$1<redacted>",
            RegexOptions.IgnoreCase
        )
    |> fun value ->
        Regex.Replace(
            value,
            @"((?:token|api[-_]?key|password|secret|authorization)=)([^\s]+)",
            "$1<redacted>",
            RegexOptions.IgnoreCase
        )
    |> fun value ->
        Regex.Replace(
            value,
            @"(Bearer\s+)[A-Za-z0-9._~+/=-]+",
            "$1<redacted>"
        )

let getTimestamp () =
    DateTime.UtcNow.ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture)

let args = Environment.GetCommandLineArgs() |> Array.skip 1

if args.Length > 0 && (args.[0] = "--help" || args.[0] = "-h") then
    usage ()
elif args.Length > 0 then
    Console.Error.WriteLine("Usage: recover-orphaned-processes.sh")
    Console.Error.WriteLine()
    Console.Error.WriteLine("Scans for likely orphaned coding agent processes and prints JSON.")
    Environment.ExitCode <- 2
else
    let rawUsername =
        match Environment.GetEnvironmentVariable("USER") with
        | value when not (String.IsNullOrEmpty(value)) -> value
        | _ ->
            match Environment.GetEnvironmentVariable("LOGNAME") with
            | value when not (String.IsNullOrEmpty(value)) -> value
            | _ -> ""

    let username =
        if Regex.IsMatch(rawUsername, @"^[a-zA-Z0-9._-]+$") then rawUsername else ""

    let pgrepArgs =
        if username.Length > 0 then [ "-u"; username; "-f"; "codex|claude" ]
        else [ "-f"; "codex|claude" ]

    let pgrepResult, pgrepUnavailable = runFileDetailed "pgrep" pgrepArgs

    let candidatePids =
        pgrepResult.Split('\n')
        |> Array.map (fun value -> value.Trim())
        |> Array.filter (fun value ->
            value.Length > 0 && Regex.IsMatch(value, @"^\d+$"))

    let lines =
        if candidatePids.Length > 0 then
            runFile "ps" [ "-o"; "pid=,command="; "-p"; String.Join(",", candidatePids) ]
                .Split('\n')
        elif pgrepUnavailable && username.Length > 0 then
            runFile "ps" [ "-U"; username; "-o"; "pid=,command=" ].Split('\n')
        elif pgrepUnavailable then
            runFile "ps" [ "-axo"; "pid=,command=" ].Split('\n')
        else
            [||]

    let includePattern = Regex(@"codex|claude", RegexOptions.IgnoreCase)

    let excludePatterns =
        [| Regex(@"openclaw-gateway", RegexOptions.IgnoreCase)
           Regex(@"signal-cli", RegexOptions.IgnoreCase)
           Regex(@"node_modules/\.bin/openclaw", RegexOptions.IgnoreCase)
           Regex(@"recover-orphaned-processes\.sh", RegexOptions.IgnoreCase) |]

    let orphaned =
        lines
        |> Array.choose (fun rawLine ->
            let line = rawLine.Trim()

            if line.Length = 0 then
                None
            else
                let matchResult = Regex.Match(line, @"^(\d+)\s+(.+)$")

                if not matchResult.Success then
                    None
                else
                    match Int32.TryParse(matchResult.Groups.[1].Value, NumberStyles.None, CultureInfo.InvariantCulture) with
                    | false, _ -> None
                    | true, pid ->
                        let cmd = matchResult.Groups.[2].Value

                        if pid <= 0
                           || pid = Environment.ProcessId
                           || not (includePattern.IsMatch(cmd))
                           || excludePatterns |> Array.exists (fun pattern -> pattern.IsMatch(cmd)) then
                            None
                        else
                            Some
                                { pid = pid
                                  cmd = sanitizeCommand cmd
                                  cwd = resolveCwd pid
                                  started = resolveStarted pid })

    let output =
        { orphaned = orphaned
          ts = getTimestamp () }

    Console.WriteLine(JsonSerializer.Serialize(output, options))
