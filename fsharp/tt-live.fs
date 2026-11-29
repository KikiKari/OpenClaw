// abstraction-provenance: {"artifact_sha256": "51d4963556ddd015c5f7942a452df8220bbb768d3526e239a954683429781cf1", "source_sha256": "e7e13a539e59c7952bacfa7da43ad153e7fbded31854b768a7094755c29ef158", "target_language": "fsharp"}
// tt-live.sh — portiert nach fsharp
// Quelle: shell, workspace@local:tiktok-monitor/tt-live.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module TtLive

open System
open System.Diagnostics
open System.IO
open System.Threading

// ---------------------------------------------------------------------------
// Paths
// ---------------------------------------------------------------------------

let private getScriptDir () =
    Path.GetDirectoryName(System.Reflection.Assembly.GetExecutingAssembly().Location)

let private scriptDir = getScriptDir ()
let private pyCore = Path.Combine(scriptDir, "tt_live.py")

// Workspace root: env override or default. Mirrors tt_live.py's logic so the
// wrapper-managed log directory ends up under the same workspace.
let private workspace = 
    match Environment.GetEnvironmentVariable("TT_LIVE_WORKSPACE") with
    | null | "" -> Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".openclaw", "workspace", "tiktok-monitor")
    | value -> value

let private logDir = Path.Combine(workspace, "logs")
let private eventsDir = Path.Combine(workspace, "state", "tt-live")

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

let private err (msg: string) =
    Console.Error.WriteLine(msg)

let private usage () =
    let text = """
Usage:
  tt-live.sh check  <username> [--room-info]
  tt-live.sh url    <username> [--verbose|-v] [--json]
  tt-live.sh daemon <username> [--hours N] [--poll-min M]
  tt-live.sh help | --help | -h

Subcommands:
  check    One-shot live status check; JSON to stdout.
           --room-info: when live, add an 'info' object (title, viewers, …).
           Exit 0 = live, 1 = offline, 2 = error.

  url      Resolve current m3u8 stream URL.
           Default: bare URL to stdout. --json: one JSON object
           {url, source, room_id, unique_id, nickname, info, qualities}.
           Exit 0 = ok, 1 = offline, 2 = error.

  daemon   Spawn a background daemon that polls the user for --hours hours
           (default 24) at --poll-min minute intervals (minimum 10).
           Prints pid, log path, workspace, and events dir to stdout.
           Exit 0 = spawned, 2 = spawn failed.

Environment:
  TT_LIVE_WORKSPACE   Workspace root.
                      Default: ~/.openclaw/workspace/tiktok-monitor
"""
    Console.Write(text)

let private requirePython () =
    if Process.Start("python3", "--version") = null then
        err "error: python3 not found on PATH"
        exit 2

let private requireCore () =
    if not (File.Exists(pyCore)) then
        err $"error: tt_live.py not found at: {pyCore}"
        exit 2

// ---------------------------------------------------------------------------
// Dispatch
// ---------------------------------------------------------------------------

[<EntryPoint>]
let main args =
    match args with
    | [||] -> 
        usage()
        0
    | _ ->
        match args.[0] with
        | "check" ->
            requirePython()
            requireCore()
            let startArgs = Array.append [| "check" |] (Array.sub args 1 (args.Length - 1))
            let psi = ProcessStartInfo("python3", String.Join(" ", (Array.append [| pyCore |] startArgs)))
            psi.UseShellExecute <- false
            use proc = Process.Start(psi)
            proc.WaitForExit()
            proc.ExitCode

        | "url" ->
            requirePython()
            requireCore()
            let startArgs = Array.append [| "url" |] (Array.sub args 1 (args.Length - 1))
            let psi = ProcessStartInfo("python3", String.Join(" ", (Array.append [| pyCore |] startArgs)))
            psi.UseShellExecute <- false
            use proc = Process.Start(psi)
            proc.WaitForExit()
            proc.ExitCode

        | "daemon" ->
            requirePython()
            requireCore()

            if args.Length < 2 then
                err "error: daemon requires a username argument"
                err ""
                usage()
                exit 2

            // Capture username for the log filename only; do NOT consume it from args
            // because tt_live.py daemon still expects it as the first positional.
            let username = args.[1]

            // Reject obviously malformed usernames so the log filename stays sane.
            // tt_live.py applies its own validation through TikTok's response.
            if username.StartsWith("-") || username.Contains("/") || username.Contains("\\") || username = "" then
                err $"error: invalid username argument: {username}"
                exit 2

            Directory.CreateDirectory(logDir) |> ignore

            let ts = DateTime.UtcNow.ToString("yyyyMMddTHHmmssZ")
            let logFile = Path.Combine(logDir, $"daemon-{username}-{ts}.log")

            // Start the Python process with nohup equivalent behavior
            let startArgs = Array.append [| "daemon" |] (Array.sub args 1 (args.Length - 1))
            let psi = ProcessStartInfo("python3", String.Join(" ", (Array.append [| pyCore |] startArgs)))
            psi.UseShellExecute <- false
            psi.RedirectStandardOutput <- true
            psi.RedirectStandardError <- true
            psi.CreateNoWindow <- true
            
            let proc = Process.Start(psi)
            
            // Redirect output to log file
            use logFileStream = new FileStream(logFile, FileMode.Append, FileAccess.Write, FileShare.Read)
            use logWriter = new StreamWriter(logFileStream)
            
            proc.OutputDataReceived.Add(fun e -> 
                if not (String.IsNullOrEmpty(e.Data)) then
                    logWriter.WriteLine(e.Data)
                    logWriter.Flush()
            )
            
            proc.ErrorDataReceived.Add(fun e -> 
                if not (String.IsNullOrEmpty(e.Data)) then
                    logWriter.WriteLine(e.Data)
                    logWriter.Flush()
            )
            
            proc.BeginOutputReadLine()
            proc.BeginErrorReadLine()
            
            // Brief liveness probe: if the daemon failed to start (missing module,
            // syntax error, immediate fetch failure with exit 2) it'll be gone in
            // about a second. Wait briefly, then verify the process still exists.
            Thread.Sleep(1000)
            if proc.HasExited then
                err "error: daemon exited immediately. Check log:"
                err $"  {logFile}"
                exit 2

            // Report what the sub-agent / caller needs to find the daemon and its
            // outputs. The events file is named <sec_uid>.events inside EVENTS_DIR;
            // the sub-agent should run `tt-live.sh check <user>` to learn sec_uid.
            printfn "pid=%d" proc.Id
            printfn "username=%s" username
            printfn "workspace=%s" workspace
            printfn "log=%s" logFile
            printfn "events_dir=%s" eventsDir
            0

        | "help" | "-h" | "--help" ->
            usage()
            0

        | unknown ->
            err $"error: unknown subcommand: {unknown}"
            err ""
            usage()
            2
