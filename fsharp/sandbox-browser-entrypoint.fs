// abstraction-provenance: {"artifact_sha256": "4a6865c25cc51cbc4e79739b008eb938c6f67e3809762c1adac5746d90213850", "source_sha256": "29aab8d3e497ddaa7ec77edf107b153fe17970d064df8a91d7cfcedb7e30a7fd", "target_language": "fsharp"}
// sandbox-browser-entrypoint.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-browser-entrypoint.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Net.Http
open System.Runtime.InteropServices
open System.Text.RegularExpressions
open System.Threading
open System.Threading.Tasks

module private Native =
    [<Literal>]
    let SIGKILL = 9

    [<Literal>]
    let SIGTERM = 15

    [<DllImport("libc", SetLastError = true)>]
    extern int kill(int pid, int sig)

    let trySignal (pid: int) (sig: int) =
        try
            kill(pid, sig) = 0
        with _ ->
            false

module Entrypoint =
    let private getEnvDefault (name: string) (defaultValue: string) =
        match Environment.GetEnvironmentVariable(name) with
        | null
        | "" -> defaultValue
        | v -> v

    let private isTruthy (value: string) =
        Regex.IsMatch(value.ToLowerInvariant(), "^(1|true|yes|on)$")

    let private validateUint (name: string) (value: string) (minVal: uint64) (maxVal: uint64) =
        if not (Regex.IsMatch(value, "^[0-9]+$")) then
            eprintfn "[sandbox] ERROR: %s must be an integer, got: %s" name value
            exit 1

        let mutable parsed = 0UL
        if not (UInt64.TryParse(value, &parsed)) || parsed < minVal || parsed > maxVal then
            eprintfn "[sandbox] ERROR: %s out of range (%d..%d), got: %s" name minVal maxVal value
            exit 1

    let private startProcess (fileName: string) (args: seq<string>) (redirectStdout: bool) =
        let psi = ProcessStartInfo(fileName)
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- redirectStdout
        for a in args do
            psi.ArgumentList.Add(a)

        let proc = Process.Start(psi)
        if isNull proc then
            failwithf "Failed to start process: %s" fileName
        proc

    let private cleanupLock = obj ()
    let mutable private cleanedUp = false

    let mutable private xvfbProc: Process option = None
    let mutable private chromeProc: Process option = None
    let mutable private socatProc: Process option = None
    let mutable private x11vncProc: Process option = None
    let mutable private websockifyProc: Process option = None

    let private getTrackedProcesses () =
        [ websockifyProc; x11vncProc; socatProc; chromeProc; xvfbProc ]
        |> List.choose id

    let private cleanup (code: int) =
        let shouldRun =
            lock cleanupLock (fun () ->
                if cleanedUp then
                    false
                else
                    cleanedUp <- true
                    true)

        if shouldRun then
            let procs = getTrackedProcesses ()
            if not (List.isEmpty procs) then
                for p in procs do
                    try
                        if not p.HasExited then
                            Native.trySignal p.Id Native.SIGTERM |> ignore
                    with _ ->
                        ()

                let mutable attempt = 0
                let mutable alive = true
                while attempt < 10 && alive do
                    alive <-
                        procs
                        |> List.exists (fun p ->
                            try
                                not p.HasExited
                            with _ ->
                                false)

                    if alive then
                        Thread.Sleep(200)
                        attempt <- attempt + 1

                for p in procs do
                    try
                        if not p.HasExited then
                            Native.trySignal p.Id Native.SIGKILL |> ignore
                    with _ ->
                        ()

                for p in procs do
                    try
                        p.WaitForExit()
                    with _ ->
                        ()

        Environment.Exit(code)

    [<EntryPoint>]
    let main _argv =
        Environment.SetEnvironmentVariable("DBUS_SESSION_BUS_ADDRESS", "/dev/null")

        let display = ":1"
        let home = "/tmp/openclaw-home"
        let xdgConfigHome = Path.Combine(home, ".config")
        let xdgCacheHome = Path.Combine(home, ".cache")

        Environment.SetEnvironmentVariable("DISPLAY", display)
        Environment.SetEnvironmentVariable("HOME", home)
        Environment.SetEnvironmentVariable("XDG_CONFIG_HOME", xdgConfigHome)
        Environment.SetEnvironmentVariable("XDG_CACHE_HOME", xdgCacheHome)

        let cdpPortStr = getEnvDefault "OPENCLAW_BROWSER_CDP_PORT" "9222"
        let cdpSourceRange = getEnvDefault "OPENCLAW_BROWSER_CDP_SOURCE_RANGE" ""
        let vncPortStr = getEnvDefault "OPENCLAW_BROWSER_VNC_PORT" "5900"
        let novncPortStr = getEnvDefault "OPENCLAW_BROWSER_NOVNC_PORT" "6080"
        let enableNovnc = getEnvDefault "OPENCLAW_BROWSER_ENABLE_NOVNC" "1"
        let headless = getEnvDefault "OPENCLAW_BROWSER_HEADLESS" "0"
        let allowNoSandbox = getEnvDefault "OPENCLAW_BROWSER_NO_SANDBOX" "0"
        let mutable novncPassword = getEnvDefault "OPENCLAW_BROWSER_NOVNC_PASSWORD" ""

        let disableGraphicsFlags = getEnvDefault "OPENCLAW_BROWSER_DISABLE_GRAPHICS_FLAGS" "1"
        let disableExtensions = getEnvDefault "OPENCLAW_BROWSER_DISABLE_EXTENSIONS" "1"
        let rendererProcessLimit = getEnvDefault "OPENCLAW_BROWSER_RENDERER_PROCESS_LIMIT" "2"
        let autoStartTimeoutMsStr = getEnvDefault "OPENCLAW_BROWSER_AUTO_START_TIMEOUT_MS" "12000"

        validateUint "CDP_PORT" cdpPortStr 1UL 65535UL
        validateUint "VNC_PORT" vncPortStr 1UL 65535UL
        validateUint "NOVNC_PORT" novncPortStr 1UL 65535UL
        validateUint "AUTO_START_TIMEOUT_MS" autoStartTimeoutMsStr 1UL 2147483647UL
        if not (String.IsNullOrEmpty(rendererProcessLimit)) then
            validateUint "RENDERER_PROCESS_LIMIT" rendererProcessLimit 0UL 2147483647UL

        let cdpPort = int cdpPortStr
        let vncPort = int vncPortStr
        let novncPort = int novncPortStr
        let autoStartTimeoutMs = int64 autoStartTimeoutMsStr

        use _sigintReg =
            PosixSignalRegistration.Create(
                PosixSignal.SIGINT,
                fun ctx ->
                    ctx.Cancel <- true
                    cleanup 130
            )

        use _sigtermReg =
            PosixSignalRegistration.Create(
                PosixSignal.SIGTERM,
                fun ctx ->
                    ctx.Cancel <- true
                    cleanup 143
            )

        let mutable exitCode = 1

        try
            Directory.CreateDirectory(home) |> ignore
            Directory.CreateDirectory(Path.Combine(home, ".chrome")) |> ignore
            Directory.CreateDirectory(xdgConfigHome) |> ignore
            Directory.CreateDirectory(xdgCacheHome) |> ignore

            let xvfb =
                startProcess "Xvfb" [ ":1"; "-screen"; "0"; "1280x800x24"; "-ac"; "-nolisten"; "tcp" ] false
            xvfbProc <- Some xvfb
            printfn "[sandbox] Xvfb started (PID: %d)" xvfb.Id

            let chromeCdpPort =
                if cdpPort >= 65535 then cdpPort - 1 else cdpPort + 1

            let chromeArgs = ResizeArray<string>()
            chromeArgs.AddRange(
                [ "--remote-debugging-address=127.0.0.1"
                  $"--remote-debugging-port={chromeCdpPort}"
                  $"--user-data-dir={home}/.chrome"
                  "--no-first-run"
                  "--no-default-browser-check"
                  "--disable-dev-shm-usage"
                  "--disable-background-networking"
                  "--disable-breakpad"
                  "--disable-crash-reporter"
                  "--no-zygote"
                  "--metrics-recording-only"
                  "--password-store=basic"
                  "--use-mock-keychain" ]
            )

            if headless = "1" then
                chromeArgs.Add("--headless=new")

            if allowNoSandbox = "1" then
                chromeArgs.Add("--no-sandbox")
                chromeArgs.Add("--disable-setuid-sandbox")

            if isTruthy disableGraphicsFlags then
                chromeArgs.Add("--disable-3d-apis")
                chromeArgs.Add("--disable-gpu")
                chromeArgs.Add("--disable-software-rasterizer")

            if isTruthy disableExtensions then
                chromeArgs.Add("--disable-extensions")

            if Regex.IsMatch(rendererProcessLimit, "^[0-9]+$") then
                let mutable rpl = 0
                if Int32.TryParse(rendererProcessLimit, &rpl) && rpl > 0 then
                    chromeArgs.Add($"--renderer-process-limit={rendererProcessLimit}")

            chromeArgs.Add("about:blank")

            printfn "[sandbox] Starting Chromium..."
            let chrome = startProcess "chromium" chromeArgs false
            chromeProc <- Some chrome
            printfn "[sandbox] Chromium started (PID: %d)" chrome.Id

            let startMs = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()
            let deadlineMs = startMs + autoStartTimeoutMs
            let mutable cdpReady = false
            let probeUrl = $"http://127.0.0.1:{chromeCdpPort}/json/version"

            printfn "[sandbox] Waiting up to %dms for CDP on port %d..." autoStartTimeoutMs chromeCdpPort

            use httpClient = new HttpClient()
            httpClient.Timeout <- TimeSpan.FromMilliseconds(500.0)

            while not cdpReady && DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() < deadlineMs do
                if chrome.HasExited then
                    printfn "[sandbox] ERROR: Chromium exited before CDP became ready."
                    cleanup 1

                try
                    use resp = httpClient.GetAsync(probeUrl).GetAwaiter().GetResult()
                    if resp.IsSuccessStatusCode then
                        cdpReady <- true
                with _ ->
                    ()

                if not cdpReady then
                    Thread.Sleep(200)

            if not cdpReady then
                printfn "[sandbox] ERROR: CDP failed to start within %dms." autoStartTimeoutMs
                cleanup 1

            printfn "[sandbox] CDP ready. Starting socat..."

            if String.IsNullOrEmpty(cdpSourceRange) then
                eprintfn "[sandbox-browser] WARNING: CDP_SOURCE_RANGE unset; socat CDP relay will not start."
                eprintfn "[sandbox-browser] Set OPENCLAW_BROWSER_CDP_SOURCE_RANGE to an explicit CIDR to enable CDP access."
            else
                let socatListenAddr =
                    $"TCP-LISTEN:{cdpPort},fork,reuseaddr,bind=0.0.0.0,range={cdpSourceRange}"
                let socat =
                    startProcess "socat" [ socatListenAddr; $"TCP:127.0.0.1:{chromeCdpPort}" ] false
                socatProc <- Some socat
                printfn "[sandbox] socat started (PID: %d)" socat.Id

            if enableNovnc = "1" && headless <> "1" then
                if String.IsNullOrEmpty(novncPassword) then
                    let rawUuid =
                        if File.Exists("/proc/sys/kernel/random/uuid") then
                            File.ReadAllText("/proc/sys/kernel/random/uuid").Trim()
                        else
                            Guid.NewGuid().ToString()

                    let stripped = rawUuid.Replace("-", "")
                    novncPassword <- if stripped.Length >= 8 then stripped.Substring(0, 8) else stripped

                let vncDir = Path.Combine(home, ".vnc")
                let passwdFile = Path.Combine(vncDir, "passwd")
                Directory.CreateDirectory(vncDir) |> ignore

                let storeProc = startProcess "x11vnc" [ "-storepasswd"; novncPassword; passwdFile ] true
                storeProc.StandardOutput.ReadToEnd() |> ignore
                storeProc.WaitForExit()
                if storeProc.ExitCode <> 0 then
                    cleanup storeProc.ExitCode

                if OperatingSystem.IsLinux() || OperatingSystem.IsMacOS() then
                    File.SetUnixFileMode(passwdFile, UnixFileMode.UserRead ||| UnixFileMode.UserWrite)

                let x11vnc =
                    startProcess
                        "x11vnc"
                        [ "-display"
                          ":1"
                          "-rfbport"
                          string vncPort
                          "-shared"
                          "-forever"
                          "-rfbauth"
                          passwdFile
                          "-localhost" ]
                        false
                x11vncProc <- Some x11vnc
                printfn "[sandbox] x11vnc started (PID: %d)" x11vnc.Id

                let websockify =
                    startProcess
                        "websockify"
                        [ "--web"; "/usr/share/novnc/"; string novncPort; $"localhost:{vncPort}" ]
                        false
                websockifyProc <- Some websockify
                printfn "[sandbox] websockify started (PID: %d)" websockify.Id

            printfn "[sandbox] Container running. Monitoring all sub-processes..."

            let waitTasks =
                getTrackedProcesses ()
                |> List.map (fun p ->
                    task {
                        do! p.WaitForExitAsync()
                        return p.ExitCode
                    })
                |> Array.ofList

            let finished = Task.WhenAny(waitTasks).GetAwaiter().GetResult()
            exitCode <- finished.GetAwaiter().GetResult()
        with ex ->
            eprintfn "[sandbox] ERROR: %s" ex.Message
            exitCode <- 1

        cleanup exitCode
        exitCode
