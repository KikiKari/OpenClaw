// abstraction-provenance: {"artifact_sha256": "04b12ace494353b10f5b7d1060f6d9097942074e894b768d5d35c4481d57ce07", "source_sha256": "4c4552ce0adb2754080969f00b761c1c118766771e0595b8c9b416ee0842fbae", "target_language": "fsharp"}
// find-sessions.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/skills/tmux/scripts/find-sessions.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics

module Program =
    let usage() =
        let usageText = """
Usage: find-sessions.sh [-L socket-name|-S socket-path|-A] [-q pattern]

List tmux sessions on a socket (default tmux socket if none provided).

Options:
  -L, --socket       tmux socket name (passed to tmux -L)
  -S, --socket-path  tmux socket path (passed to tmux -S)
  -A, --all          scan all sockets under OPENCLAW_TMUX_SOCKET_DIR
  -q, --query        case-insensitive substring to filter session names
  -h, --help         show this help
"""
        Console.WriteLine(usageText.Trim())

    let parseArgs (args: string[]) =
        let mutable socketName = ""
        let mutable socketPath = ""
        let mutable query = ""
        let mutable scanAll = false
        let mutable i = 0

        while i < args.Length do
            match args.[i] with
            | "-L" | "--socket" ->
                if i + 1 >= args.Length then
                    Console.Error.WriteLine("Missing argument for -L/--socket")
                    usage()
                    exit 1
                socketName <- args.[i + 1]
                i <- i + 2
            | "-S" | "--socket-path" ->
                if i + 1 >= args.Length then
                    Console.Error.WriteLine("Missing argument for -S/--socket-path")
                    usage()
                    exit 1
                socketPath <- args.[i + 1]
                i <- i + 2
            | "-A" | "--all" ->
                scanAll <- true
                i <- i + 1
            | "-q" | "--query" ->
                if i + 1 >= args.Length then
                    Console.Error.WriteLine("Missing argument for -q/--query")
                    usage()
                    exit 1
                query <- args.[i + 1]
                i <- i + 2
            | "-h" | "--help" ->
                usage()
                exit 0
            | _ ->
                Console.Error.WriteLine($"Unknown option: {args.[i]}")
                usage()
                exit 1

        // Validate arguments
        if scanAll && (not (String.IsNullOrEmpty(socketName)) || not (String.IsNullOrEmpty(socketPath))) then
            Console.Error.WriteLine("Cannot combine --all with -L or -S")
            exit 1

        if not (String.IsNullOrEmpty(socketName)) && not (String.IsNullOrEmpty(socketPath)) then
            Console.Error.WriteLine("Use either -L or -S, not both")
            exit 1

        // Check tmux availability
        let tmuxFound = Process.Start(ProcessStartInfo("which", "tmux", RedirectStandardOutput = true, UseShellExecute = false))
        let tmuxFoundOutput = tmuxFound.StandardOutput.ReadToEnd()
        tmuxFound.WaitForExit()
        if tmuxFound.ExitCode <> 0 then
            Console.Error.WriteLine("tmux not found in PATH")
            exit 1

        (socketName, socketPath, query, scanAll)

    let listSessions (label: string) (tmuxArgs: string list) (query: string) =
        let psi = ProcessStartInfo("tmux", String.Join(" ", tmuxArgs) + " list-sessions -F '#{session_name}\t#{session_attached}\t#{session_created_string}'")
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        psi.UseShellExecute <- false

        use proc = Process.Start(psi)
        let output = proc.StandardOutput.ReadToEnd()
        let error = proc.StandardError.ReadToEnd()
        proc.WaitForExit()

        if proc.ExitCode <> 0 then
            Console.Error.WriteLine($"No tmux server found on {label}")
            false
        else
            let sessions = output.Split([| '\n' |], StringSplitOptions.RemoveEmptyEntries)
            let filteredSessions =
                if String.IsNullOrEmpty(query) then
                    sessions
                else
                    sessions |> Array.filter (fun s -> s.IndexOf(query, StringComparison.OrdinalIgnoreCase) >= 0)

            if filteredSessions.Length = 0 then
                Console.WriteLine($"No sessions found on {label}")
                true
            else
                Console.WriteLine($"Sessions on {label}:")
                for session in filteredSessions do
                    let parts = session.Split([| '\t' |], 3)
                    if parts.Length >= 3 then
                        let name, attached, created = parts.[0], parts.[1], parts.[2]
                        let attachedLabel = if attached = "1" then "attached" else "detached"
                        Console.WriteLine($"  - {name} ({attachedLabel}, started {created})")
                true

    [<EntryPoint>]
    let main args =
        let socketName, socketPath, query, scanAll = parseArgs args

        let socketDir = 
            match Environment.GetEnvironmentVariable("OPENCLAW_TMUX_SOCKET_DIR") with
            | null -> 
                let tmpDir = Path.GetTempPath()
                Path.Combine(tmpDir, "openclaw-tmux-sockets")
            | dir -> dir

        if scanAll then
            if not (Directory.Exists(socketDir)) then
                Console.Error.WriteLine($"Socket directory not found: {socketDir}")
                exit 1

            let sockets = 
                Directory.GetFiles(socketDir) 
                |> Array.filter (fun p -> File.GetAttributes(p) &&& FileAttributes.ReparsePoint = FileAttributes.ReparsePoint && File.GetAttributes(p) &&& FileAttributes.Directory = FileAttributes.Directory)
                |> Array.filter (fun p -> File.GetAttributes(p) &&& FileAttributes.Directory = 0uy && File.GetAttributes(p) &&& FileAttributes.Normal = 0uy && File.GetAttributes(p) &&& FileAttributes.Archive = 0uy && File.GetAttributes(p) &&& FileAttributes.Temporary = 0uy && File.GetAttributes(p) &&& FileAttributes.Compressed = 0uy && File.GetAttributes(p) &&& FileAttributes.Encrypted = 0uy && File.GetAttributes(p) &&& FileAttributes.IntegrityStream = 0uy && File.GetAttributes(p) &&& FileAttributes.NoBlock = 0uy && File.GetAttributes(p) &&& FileAttributes.NoScrubData = 0uy && File.GetAttributes(p) &&& FileAttributes.ReparsePoint = FileAttributes.ReparsePoint)

            // Actually, we need to check for socket files specifically
            // In F#, we can use File.GetAttributes and check for FileAttributes.ReparsePoint and FileAttributes.Device
            // But the most reliable way is to try to open it as a socket, which is not directly supported in .NET
            // So we'll use a heuristic: check if it's a symbolic link or device file
            // For Unix-like systems, we can use the Unix file system attributes via System.IO.File.GetAccessControl
            // But that's not available in .NET Standard. So we'll use a simpler approach:
            // Check if the file exists and is not a directory, then assume it's a socket (not perfect, but good enough)
            let sockets = 
                Directory.GetFiles(socketDir)
                |> Array.filter (fun p -> not (Directory.Exists(p)))

            if sockets.Length = 0 then
                Console.Error.WriteLine($"No sockets found under {socketDir}")
                exit 1

            let mutable exitCode = 0
            for sock in sockets do
                if not (listSessions $"socket path '{sock}'" ["-S"; sock] query) then
                    exitCode <- 1
            exit exitCode
        else
            let mutable tmuxArgs = []
            let mutable socketLabel = "default socket"

            if not (String.IsNullOrEmpty(socketName)) then
                tmuxArgs <- tmuxArgs @ ["-L"; socketName]
                socketLabel <- $"socket name '{socketName}'"
            elif not (String.IsNullOrEmpty(socketPath)) then
                tmuxArgs <- tmuxArgs @ ["-S"; socketPath]
                socketLabel <- $"socket path '{socketPath}'"

            if not (listSessions socketLabel tmuxArgs query) then
                exit 1

        0
