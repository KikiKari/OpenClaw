// abstraction-provenance: {"artifact_sha256": "8d0587105d841c52fdf4cfcd5ca64da8b198b7f7a53dc7eac8f483e164afe017", "source_sha256": "a137d03b3b37332439a1592831d60479ff86315c7e6d6ed7da0fb799db0f13f7", "target_language": "fsharp"}
// find-sessions.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:skills/tmux/scripts/find-sessions.sh
// auch in: OpenClaw@gateway2:skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Text.RegularExpressions

let usage () =
    Console.Error.WriteLine """
Usage: find-sessions.sh [-L socket-name|-S socket-path|-A] [-q pattern]

List tmux sessions on a socket (default tmux socket if none provided).

Options:
  -L, --socket       tmux socket name (passed to tmux -L)
  -S, --socket-path  tmux socket path (passed to tmux -S)
  -A, --all          scan all sockets under CLAWDBOT_TMUX_SOCKET_DIR
  -q, --query        case-insensitive substring to filter session names
  -h, --help         show this help
"""
    exit 1

type Options = {
    SocketName: string option
    SocketPath: string option
    Query: string option
    ScanAll: bool
}

let parseArgs (args: string[]) : Options =
    let rec parse options rest =
        match rest with
        | [] -> options
        | "-L" :: socketName :: rest' ->
            parse { options with SocketName = Some socketName } rest'
        | "--socket" :: socketName :: rest' ->
            parse { options with SocketName = Some socketName } rest'
        | "-S" :: socketPath :: rest' ->
            parse { options with SocketPath = Some socketPath } rest'
        | "--socket-path" :: socketPath :: rest' ->
            parse { options with SocketPath = Some socketPath } rest'
        | "-A" :: rest' ->
            parse { options with ScanAll = true } rest'
        | "--all" :: rest' ->
            parse { options with ScanAll = true } rest'
        | "-q" :: query :: rest' ->
            parse { options with Query = Some query } rest'
        | "--query" :: query :: rest' ->
            parse { options with Query = Some query } rest'
        | "-h" :: _ ->
            usage()
        | "--help" :: _ ->
            usage()
        | arg :: _ when arg.StartsWith("-") ->
            Console.Error.WriteLine $"Unknown option: {arg}"
            usage()
        | _ :: rest' ->
            parse options rest'

    parse { SocketName = None; SocketPath = None; Query = None; ScanAll = false } (List.ofArray args)

let runTmuxCommand (args: string[]) : string option =
    let psi = ProcessStartInfo("tmux", String.concat " " args)
    psi.UseShellExecute <- false
    psi.RedirectStandardOutput <- true
    psi.RedirectStandardError <- true
    let proc = Process.Start(psi)
    proc.WaitForExit()
    if proc.ExitCode = 0 then
        Some(proc.StandardOutput.ReadToEnd().Trim())
    else
        None

let listSessions (label: string) (tmuxArgs: string[]) (query: string option) : int =
    let format = "#{session_name}\t#{session_attached}\t#{session_created_string}"
    let args = Array.append tmuxArgs [| "list-sessions"; "-F"; format |]
    match runTmuxCommand args with
    | None ->
        Console.Error.WriteLine $"No tmux server found on {label}"
        1
    | Some output ->
        let lines = output.Split('\n') |> Array.filter (fun line -> not (String.IsNullOrWhiteSpace(line)))
        let filteredLines =
            match query with
            | Some q ->
                lines
                |> Array.filter (fun line ->
                    let parts = line.Split('\t')
                    if parts.Length > 0 then
                        parts.[0].ToLower().Contains(q.ToLower())
                    else
                        false)
            | None -> lines

        if filteredLines.Length = 0 then
            Console.WriteLine $"No sessions found on {label}"
            0
        else
            Console.WriteLine $"Sessions on {label}:"
            for line in filteredLines do
                let parts = line.Split('\t')
                if parts.Length >= 3 then
                    let name = parts.[0]
                    let attached = if parts.[1] = "1" then "attached" else "detached"
                    let created = parts.[2]
                    Console.WriteLine $"  - {name} ({attached}, started {created})"
            0

[<EntryPoint>]
let main argv =
    if Process.GetProcessesByName("tmux").Length = 0 then
        Console.Error.WriteLine "tmux not found in PATH"
        exit 1

    let options = parseArgs argv

    if options.ScanAll && (options.SocketName.IsSome || options.SocketPath.IsSome) then
        Console.Error.WriteLine "Cannot combine --all with -L or -S"
        exit 1

    if options.SocketName.IsSome && options.SocketPath.IsSome then
        Console.Error.WriteLine "Use either -L or -S, not both"
        exit 1

    let socketDir = 
        match Environment.GetEnvironmentVariable("CLAWDBOT_TMUX_SOCKET_DIR") with
        | null -> Path.Combine(Path.GetTempPath(), "clawdbot-tmux-sockets")
        | dir -> dir

    if options.ScanAll then
        if not (Directory.Exists(socketDir)) then
            Console.Error.WriteLine $"Socket directory not found: {socketDir}"
            exit 1

        let sockets = Directory.GetFiles(socketDir, "*", SearchOption.TopDirectoryOnly)
        if sockets.Length = 0 then
            Console.Error.WriteLine $"No sockets found under {socketDir}"
            exit 1

        let mutable exitCode = 0
        for sock in sockets do
            let info = FileInfo(sock)
            if info.Attributes &&& FileAttributes.ReparsePoint = FileAttributes.ReparsePoint then
                ()
            elif info.Exists && info.Length = 0L then
                let result = listSessions $"socket path '{sock}'" [| "-S"; sock |] options.Query
                if result <> 0 then exitCode <- result
        exit exitCode

    let tmuxArgs, socketLabel =
        match options.SocketName, options.SocketPath with
        | Some name, _ ->
            [| "-L"; name |], $"socket name '{name}'"
        | _, Some path ->
            [| "-S"; path |], $"socket path '{path}'"
        | _ ->
            [||], "default socket"

    listSessions socketLabel tmuxArgs options.Query
    0
