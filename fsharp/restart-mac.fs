// abstraction-provenance: {"artifact_sha256": "7552d6ccf8eef8a82400774c754a09076b2035d94e4c3456d8f4931c79629e33", "source_sha256": "fbf046d1988d19407db864ee85d468151b410a1dc1cab4374f1f8119c6fb9897", "target_language": "fsharp"}
// restart-mac.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/restart-mac.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Security.Cryptography
open System.Text
open System.Diagnostics
open System.Threading

type TeeWriter(primary: TextWriter, secondary: TextWriter) =
    inherit TextWriter()

    let gate = obj ()

    override _.Encoding = primary.Encoding

    override _.Write(value: char) =
        lock gate (fun () ->
            primary.Write(value)
            secondary.Write(value))

    override _.Write(value: string) =
        lock gate (fun () ->
            primary.Write(value)
            secondary.Write(value))

    override _.Write(buffer: char array, index: int, count: int) =
        lock gate (fun () ->
            primary.Write(buffer, index, count)
            secondary.Write(buffer, index, count))

    override _.Flush() =
        lock gate (fun () ->
            primary.Flush()
            secondary.Flush())

exception ScriptFailure of string

module RestartMac =
    let rootDir =
        Directory.GetParent(__SOURCE_DIRECTORY__).FullName

    let home =
        Environment.GetEnvironmentVariable("HOME")
        |> Option.ofObj
        |> Option.defaultValue ""

    let appProcessPattern = "OpenClaw.app/Contents/MacOS/OpenClaw"
    let debugProcessPattern = Path.Combine(rootDir, "apps/macos/.build/debug/OpenClaw")
    let localProcessPattern = Path.Combine(rootDir, "apps/macos/.build-local/debug/OpenClaw")
    let releaseProcessPattern = Path.Combine(rootDir, "apps/macos/.build/release/OpenClaw")
    let launchAgent = Path.Combine(home, "Library/LaunchAgents/ai.openclaw.mac.plist")
    let launchAgentDisableMarker = Path.Combine(home, ".openclaw/disable-launchagent")

    let rootHash =
        SHA256.HashData(Encoding.UTF8.GetBytes(rootDir))
        |> Convert.ToHexString
        |> fun value -> value.ToLowerInvariant().Substring(0, 8)

    let tempDir =
        Environment.GetEnvironmentVariable("TMPDIR")
        |> Option.ofObj
        |> Option.defaultValue "/tmp"

    let lockDir = Path.Combine(tempDir, "openclaw-restart-" + rootHash)
    let lockPidFile = Path.Combine(lockDir, "pid")

    let mutable waitForLock = false
    let mutable noSign = false
    let mutable sign = false
    let mutable autoDetectSigning = true
    let mutable attachOnly = true
    let mutable appBundle =
        Environment.GetEnvironmentVariable("OPENCLAW_APP_BUNDLE")
        |> Option.ofObj
        |> Option.defaultValue ""

    let logPath =
        Environment.GetEnvironmentVariable("OPENCLAW_RESTART_LOG")
        |> Option.ofObj
        |> Option.defaultValue "/tmp/openclaw-restart.log"

    let mutable lockAcquired = false

    let log (message: string) =
        Console.Out.WriteLine(message)

    let fail (message: string) =
        raise (ScriptFailure message)

    let setEnvironment name value =
        Environment.SetEnvironmentVariable(name, value)

    let private execute
        (executable: string)
        (arguments: string list)
        (workingDirectory: string option)
        (environment: Map<string, string option>)
        (clearEnvironment: bool)
        (emitStdout: bool)
        (emitStderr: bool)
        =
        try
            let startInfo = ProcessStartInfo()
            startInfo.FileName <- executable
            startInfo.UseShellExecute <- false
            startInfo.RedirectStandardOutput <- true
            startInfo.RedirectStandardError <- true
            workingDirectory |> Option.iter (fun directory -> startInfo.WorkingDirectory <- directory)

            if clearEnvironment then
                startInfo.Environment.Clear()

            for argument in arguments do
                startInfo.ArgumentList.Add(argument)

            for KeyValue(name, value) in environment do
                match value with
                | Some content -> startInfo.Environment[name] <- content
                | None -> startInfo.Environment.Remove(name) |> ignore

            use process = new Process()
            process.StartInfo <- startInfo

            if not (process.Start()) then
                127, "", "Unable to start process"

            else
                let stdoutTask = process.StandardOutput.ReadToEndAsync()
                let stderrTask = process.StandardError.ReadToEndAsync()
                process.WaitForExit()
                let stdout = stdoutTask.GetAwaiter().GetResult()
                let stderr = stderrTask.GetAwaiter().GetResult()

                if emitStdout && stdout.Length > 0 then
                    Console.Out.Write(stdout)

                if emitStderr && stderr.Length > 0 then
                    Console.Error.Write(stderr)

                process.ExitCode, stdout, stderr
        with ex ->
            if emitStderr then
                Console.Error.WriteLine(ex.Message)
            127, "", ex.Message

    let run executable arguments =
        let code, _, _ =
            execute executable arguments None Map.empty false true true
        code

    let runQuiet executable arguments =
        let code, _, _ =
            execute executable arguments None Map.empty false false false
        code

    let runWithEnvironment executable arguments environment =
        let code, _, _ =
            execute executable arguments None environment false true true
        code

    let runStep label action =
        log ("==> " + label)
        if action () <> 0 then
            fail (label + " failed")

    let shell command =
        run "bash" [ "-lc"; command ]

    let shellQuote (value: string) =
        "'" + value.Replace("'", "'\\''") + "'"

    let cleanup () =
        try
            if Directory.Exists(lockDir) then
                Directory.Delete(lockDir, true)
        with _ ->
            ()

    let processIsAlive pid =
        runQuiet "kill" [ "-0"; pid ] = 0

    let acquireLock () =
        let rec loop () =
            try
                Directory.CreateDirectory(lockDir) |> ignore
                File.WriteAllText(lockPidFile, string Environment.ProcessId + Environment.NewLine)
                lockAcquired <- true
            with
            | :? IOException ->
                let existingPid =
                    try
                        if File.Exists(lockPidFile) then
                            File.ReadAllText(lockPidFile).Trim()
                        else
                            ""
                    with _ ->
                        ""

                if existingPid <> "" && processIsAlive existingPid then
                    if waitForLock then
                        log ("==> Another restart is running (pid " + existingPid + "); waiting...")
                        while processIsAlive existingPid do
                            Thread.Sleep(1000)
                        loop ()
                    else
                        log ("==> Another restart is running (pid " + existingPid + "); re-run with --wait.")
                else
                    try
                        if Directory.Exists(lockDir) then
                            Directory.Delete(lockDir, true)
                    with _ ->
                        ()
                    loop ()
        loop ()

    let checkSigningKeys () =
        let command =
            "security find-identity -p codesigning -v 2>/dev/null | grep -Eq '(Developer ID Application|Apple Distribution|Apple Development)'"
        run "bash" [ "-lc"; command ] = 0

    let killAllOpenClaw () =
        let patterns =
            [ appProcessPattern
              debugProcessPattern
              localProcessPattern
              releaseProcessPattern ]

        let mutable stopped = false
        for _ in 1 .. 10 do
            for pattern in patterns do
                runQuiet "pkill" [ "-f"; pattern ] |> ignore
            runQuiet "pkill" [ "-x"; "OpenClaw" ] |> ignore

            let anyAlive =
                (patterns |> List.exists (fun pattern -> runQuiet "pgrep" [ "-f"; pattern ] = 0))
                || runQuiet "pgrep" [ "-x"; "OpenClaw" ] = 0

            if not anyAlive then
                stopped <- true
            else
                Thread.Sleep(300)

        stopped |> ignore

    let stopLaunchAgent () =
        let uidCode, uidOutput, _ =
            execute "id" [ "-u" ] None Map.empty false false false
        let uid = if uidCode = 0 then uidOutput.Trim() else ""
        runQuiet "launchctl" [ "bootout"; "gui/" + uid + "/ai.openclaw.mac" ] |> ignore

    let showHelp () =
        let scriptName =
            Environment.GetCommandLineArgs()
            |> Array.tryHead
            |> Option.map Path.GetFileName
            |> Option.defaultValue "restart-mac.sh"

        log ("Usage: " + scriptName + " [--wait] [--no-sign] [--sign] [--attach-only|--no-attach-only]")
        log "  --wait    Wait for other restart to complete instead of exiting"
        log "  --no-sign Force no code signing (fastest for development)"
        log "  --sign    Force code signing (will fail if no signing key available)"
        log "  --attach-only    Launch app with --attach-only (skip launchd install)"
        log "  --no-attach-only Launch app without attach-only override"
        log ""
        log "Env:"
        log "  OPENCLAW_GATEWAY_WAIT_SECONDS=0  Wait time before gateway port check (unsigned only)"
        log ""
        log "Unsigned recovery:"
        log "  node openclaw.mjs daemon install --force --runtime node"
        log "  node openclaw.mjs daemon restart"
        log ""
        log "Reset unsigned overrides:"
        log "  rm ~/.openclaw/disable-launchagent"
        log ""
        log "Default behavior: Auto-detect signing keys, fallback to --no-sign if none found"

    let chooseAppBundle () =
        if appBundle <> "" && Directory.Exists(appBundle) then
            ()
        elif Directory.Exists("/Applications/OpenClaw.app") then
            appBundle <- "/Applications/OpenClaw.app"
        else
            let distBundle = Path.Combine(rootDir, "dist/OpenClaw.app")
            if Directory.Exists(distBundle) then
                appBundle <- distBundle
                if not (Directory.Exists(Path.Combine(appBundle, "Contents/Frameworks/Sparkle.framework"))) then
                    fail "dist/OpenClaw.app missing Sparkle after packaging"
            else
                fail "App bundle not found. Set OPENCLAW_APP_BUNDLE to your installed OpenClaw.app"

    let gatewayWaitSeconds =
        Environment.GetEnvironmentVariable("OPENCLAW_GATEWAY_WAIT_SECONDS")
        |> Option.ofObj
        |> Option.defaultValue "0"

    let runMain (arguments: string array) =
        let mutable showHelpRequested = false

        for argument in arguments do
            match argument with
            | "--wait"
            | "-w" -> waitForLock <- true
            | "--no-sign" ->
                noSign <- true
                autoDetectSigning <- false
            | "--sign" ->
                sign <- true
                autoDetectSigning <- false
            | "--attach-only" -> attachOnly <- true
            | "--no-attach-only" -> attachOnly <- false
            | "--help"
            | "-h" -> showHelpRequested <- true
            | _ -> ()

        if showHelpRequested then
            showHelp ()
            0
        else
            if noSign && sign then
                fail "Cannot use --sign and --no-sign together"

            let logDirectory = Path.GetDirectoryName(logPath)
            if not (String.IsNullOrEmpty(logDirectory)) then
                Directory.CreateDirectory(logDirectory) |> ignore
            if File.Exists(logPath) then
                File.Delete(logPath)

            let logFile = new StreamWriter(logPath, false, UTF8Encoding(false))
            logFile.AutoFlush <- true
            let originalOut = Console.Out
            let originalError = Console.Error
            let tee = new TeeWriter(originalOut, logFile)
            Console.SetOut(tee)
            Console.SetError(tee)

            try
                log ("==> Log: " + logPath)

                if noSign then
                    log "==> Using --no-sign (unsigned flow enabled)"
                if attachOnly then
                    log "==> Using --attach-only (skip launchd install)"

                let oldPath =
                    Environment.GetEnvironmentVariable("PATH")
                    |> Option.ofObj
                    |> Option.defaultValue ""
                setEnvironment("PATH", Path.Combine(rootDir, "node_modules/.bin") + ":" + oldPath)

                acquireLock ()

                log "==> Killing existing OpenClaw instances"
                killAllOpenClaw ()
                stopLaunchAgent ()

                runStep "bundle canvas a2ui" (fun () ->
                    shell ("cd " + shellQuote rootDir + " && pnpm canvas:a2ui:bundle"))

                let macosDir = Path.Combine(rootDir, "apps/macos")
                runStep "clean build cache" (fun () ->
                    shell ("cd " + shellQuote macosDir + " && rm -rf .build .build-swift .swiftpm 2>/dev/null || true"))

                runStep "swift build" (fun () ->
                    shell ("cd " + shellQuote macosDir + " && swift build -q --product OpenClaw"))

                if autoDetectSigning then
                    if checkSigningKeys () then
                        log "==> Signing keys detected, will code sign"
                        sign <- true
                    else
                        log "==> No signing keys found, will skip code signing (--no-sign)"
                        noSign <- true

                if noSign then
                    setEnvironment("ALLOW_ADHOC_SIGNING", "1")
                    setEnvironment("SIGN_IDENTITY", "-")
                    Directory.CreateDirectory(Path.Combine(home, ".openclaw")) |> ignore
                    runStep "disable launchagent writes" (fun () ->
                        run "/usr/bin/touch" [ launchAgentDisableMarker ])
                elif sign then
                    if not (checkSigningKeys ()) then
                        fail "No signing identity found. Use --no-sign or install a signing key."
                    setEnvironment("ALLOW_ADHOC_SIGNING", null)
                    setEnvironment("SIGN_IDENTITY", null)

                let skipTsc =
                    Environment.GetEnvironmentVariable("SKIP_TSC")
                    |> Option.ofObj
                    |> Option.defaultValue "1"

                runStep "package app" (fun () ->
                    shell (
                        "cd " + shellQuote rootDir
                        + " && SKIP_TSC=" + shellQuote skipTsc + " "
                        + shellQuote (Path.Combine(rootDir, "scripts/package-mac-app.sh"))
                    ))

                chooseAppBundle ()

                if not noSign && not attachOnly && File.Exists(launchAgentDisableMarker) then
                    runStep "clear launchagent disable marker" (fun () ->
                        run "/bin/rm" [ "-f"; launchAgentDisableMarker ])

                if noSign && not attachOnly then
                    runStep "install gateway launch agent (unsigned)" (fun () ->
                        shell ("cd " + shellQuote rootDir + " && node openclaw.mjs daemon install --force --runtime node"))

                    runStep "restart gateway daemon (unsigned)" (fun () ->
                        shell ("cd " + shellQuote rootDir + " && node openclaw.mjs daemon restart"))

                    match Int32.TryParse(gatewayWaitSeconds) with
                    | true, seconds when seconds > 0 ->
                        runStep "wait for gateway (unsigned)" (fun () ->
                            Thread.Sleep(seconds * 1000)
                            0)
                    | _ -> ()

                    let nodeScript =
                        "const fs = require(\"node:fs\"); "
                        + "const path = require(\"node:path\"); "
                        + "try { "
                        + "const raw = fs.readFileSync(path.join(process.env.HOME, \".openclaw\", \"openclaw.json\"), \"utf8\"); "
                        + "const cfg = JSON.parse(raw); "
                        + "const port = cfg && cfg.gateway && typeof cfg.gateway.port === \"number\" ? cfg.gateway.port : 18789; "
                        + "process.stdout.write(String(port)); "
                        + "} catch { process.stdout.write(\"18789\"); }"

                    let _, gatewayPortOutput, _ =
                        execute "node" [ "-e"; nodeScript ] None Map.empty false false true
                    let gatewayPort =
                        if String.IsNullOrWhiteSpace(gatewayPortOutput) then "18789"
                        else gatewayPortOutput.Trim()

                    runStep ("verify gateway port " + gatewayPort + " (unsigned)") (fun () ->
                        shell (
                            "lsof -iTCP:" + gatewayPort
                            + " -sTCP:LISTEN | head -n 5 || true"
                        ))

                let userName =
                    Environment.GetEnvironmentVariable("USER")
                    |> Option.ofObj
                    |> Option.filter (String.IsNullOrEmpty >> not)
                    |> Option.defaultWith (fun () ->
                        let code, output, _ =
                            execute "id" [ "-un" ] None Map.empty false false false
                        if code = 0 then output.Trim() else "")

                let logName =
                    Environment.GetEnvironmentVariable("LOGNAME")
                    |> Option.ofObj
                    |> Option.filter (String.IsNullOrEmpty >> not)
                    |> Option.defaultValue userName

                let tmpPath =
                    Environment.GetEnvironmentVariable("TMPDIR")
                    |> Option.ofObj
                    |> Option.filter (String.IsNullOrEmpty >> not)
                    |> Option.defaultValue "/tmp"

                let language =
                    Environment.GetEnvironmentVariable("LANG")
                    |> Option.ofObj
                    |> Option.filter (String.IsNullOrEmpty >> not)
                    |> Option.defaultValue "en_US.UTF-8"

                let launchEnvironment =
                    Map.ofList
                        [ "HOME", Some home
                          "USER", Some userName
                          "LOGNAME", Some logName
                          "TMPDIR", Some tmpPath
                          "PATH", Some "/usr/bin:/bin:/usr/sbin:/sbin"
                          "LANG", Some language ]

                let launchArguments =
                    [ appBundle ]
                    @ (if attachOnly then [ "--args"; "--attach-only" ] else [])

                runStep "launch app" (fun () ->
                    let code, _, _ =
                        execute "/usr/bin/open" launchArguments None launchEnvironment true true true
                    code)

                Thread.Sleep(1500)

                if runQuiet "pgrep" [ "-f"; appProcessPattern ] = 0 then
                    log "OK: OpenClaw is running."
                else
                    fail ("App exited immediately. Check " + logPath + " or Console.app (User Reports).")

                if noSign && not attachOnly then
                    runStep "show gateway launch agent args (unsigned)" (fun () ->
                        shell (
                            "/usr/bin/plutil -p "
                            + shellQuote (Path.Combine(home, "Library/LaunchAgents/ai.openclaw.gateway.plist"))
                            + " | head -n 40 || true"
                        ))

                0
            finally
                cleanup ()
                Console.SetOut(originalOut)
                Console.SetError(originalError)
                logFile.Dispose()

[<EntryPoint>]
let main argv =
    let signalHandler =
        Console.CancelKeyPress.Add(fun event ->
            event.Cancel <- true
            RestartMac.cleanup ()
            Environment.Exit(130))

    use signalHandler = signalHandler

    try
        RestartMac.runMain argv
    with
    | ScriptFailure message ->
        Console.Error.WriteLine("ERROR: " + message)
        1
    | ex ->
        Console.Error.WriteLine("ERROR: " + ex.Message)
        1
