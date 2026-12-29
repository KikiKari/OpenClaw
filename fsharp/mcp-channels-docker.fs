// abstraction-provenance: {"artifact_sha256": "1bf76fb3746cc9f53e048fcc8a12bfc3e08dde0258e7ae1261b150109a1f5adc", "source_sha256": "d475c1091b4c0b52fc4d92df5232840a9ac8501d3e5681b72da1ef0670a8a5fe", "target_language": "fsharp"}
// mcp-channels-docker.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/mcp-channels-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

let rootDir =
    Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, "..", ".."))

let imageName =
    match Environment.GetEnvironmentVariable("OPENCLAW_IMAGE") with
    | null
    | "" -> "openclaw-mcp-channels-e2e"
    | value -> value

let port = "18789"
let processId = Environment.ProcessId
let token = sprintf "mcp-e2e-%d-%d" (DateTimeOffset.UtcNow.ToUnixTimeSeconds()) processId
let containerName = sprintf "openclaw-mcp-e2e-%d" processId

let createClientLog () =
    let rec create () =
        let path =
            Path.Combine(
                Path.GetTempPath(),
                "openclaw-mcp-client-log." + Guid.NewGuid().ToString("N")
            )

        try
            use _file = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.Read)
            path
        with :? IOException ->
            create ()

    create ()

let clientLog = createClientLog ()

let runLogged label executable arguments =
    printfn "==> %s" label
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- executable
    startInfo.UseShellExecute <- false

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo
    if not (process.Start()) then
        1
    else
        process.WaitForExit()
        process.ExitCode

let runDockerSmoke () =
    let innerScript =
        """set -euo pipefail
    entry=dist/index.mjs
    [ -f "$entry" ] || entry=dist/index.js
    node --import tsx scripts/e2e/mcp-channels-seed.ts >/tmp/mcp-channels-seed.log
    node "$entry" gateway --port __PORT__ --bind loopback --allow-unconfigured >/tmp/mcp-channels-gateway.log 2>&1 &
    gateway_pid=$!
    cleanup_inner() {
      kill "$gateway_pid" >/dev/null 2>&1 || true
      wait "$gateway_pid" >/dev/null 2>&1 || true
    }
    dump_gateway_log_on_error() {
      status=$?
      if [ "$status" -ne 0 ]; then
        tail -n 80 /tmp/mcp-channels-gateway.log 2>/dev/null || true
      fi
      cleanup_inner
      exit "$status"
    }
    trap cleanup_inner EXIT
    trap dump_gateway_log_on_error ERR
    for _ in $(seq 1 80); do
      if node --input-type=module -e '
        import net from "node:net";
        const socket = net.createConnection({ host: "127.0.0.1", port: __PORT__ });
        const timeout = setTimeout(() => {
          socket.destroy();
          process.exit(1);
        }, 400);
        socket.on("connect", () => {
          clearTimeout(timeout);
          socket.end();
          process.exit(0);
        });
        socket.on("error", () => {
          clearTimeout(timeout);
          process.exit(1);
        });
      ' >/dev/null 2>&1; then
        break
      fi
      sleep 0.25
    done
    node --import tsx scripts/e2e/mcp-channels-docker-client.ts
  """
        .Replace("__PORT__", port)

    let startInfo = ProcessStartInfo()
    startInfo.FileName <- "docker"
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true

    let arguments =
        [| "run"
           "--rm"
           "--name"
           containerName
           "-e"
           ("OPENCLAW_GATEWAY_TOKEN=" + token)
           "-e"
           "OPENCLAW_SKIP_CHANNELS=1"
           "-e"
           "OPENCLAW_SKIP_GMAIL_WATCHER=1"
           "-e"
           "OPENCLAW_SKIP_CRON=1"
           "-e"
           "OPENCLAW_SKIP_CANVAS_HOST=1"
           "-e"
           "OPENCLAW_STATE_DIR=/tmp/openclaw-state"
           "-e"
           "OPENCLAW_CONFIG_PATH=/tmp/openclaw-state/openclaw.json"
           "-e"
           ("GW_URL=ws://127.0.0.1:" + port)
           "-e"
           ("GW_TOKEN=" + token)
           "-e"
           "OPENCLAW_ALLOW_INSECURE_PRIVATE_WS=1"
           imageName
           "bash"
           "-lc"
           innerScript |]

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        1
    else
        use writer = new StreamWriter(clientLog, false)
        writer.AutoFlush <- true

        process.OutputDataReceived.Add(fun eventArgs ->
            if not (isNull eventArgs.Data) then
                lock writer (fun () -> writer.WriteLine(eventArgs.Data)))

        process.ErrorDataReceived.Add(fun eventArgs ->
            if not (isNull eventArgs.Data) then
                lock writer (fun () -> writer.WriteLine(eventArgs.Data)))

        process.BeginOutputReadLine()
        process.BeginErrorReadLine()
        process.WaitForExit()
        process.WaitForExit()
        writer.Flush()
        process.ExitCode

let cleanup () =
    try
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- "docker"
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.ArgumentList.Add("rm")
        startInfo.ArgumentList.Add("-f")
        startInfo.ArgumentList.Add(containerName)

        use process = new Process()
        process.StartInfo <- startInfo

        if process.Start() then
            process.WaitForExit()
    with _ ->
        ()

    try
        File.Delete(clientLog)
    with _ ->
        ()

let main () =
    try
        printfn "Building Docker image..."

        let buildStatus =
            runLogged
                "mcp-channels-build"
                "docker"
                [| "build"
                   "-t"
                   imageName
                   "-f"
                   Path.Combine(rootDir, "scripts", "e2e", "Dockerfile")
                   rootDir |]

        if buildStatus <> 0 then
            buildStatus
        else
            printfn "Running in-container gateway + MCP smoke..."
            let status = runDockerSmoke ()

            if status <> 0 then
                printfn "Docker MCP smoke failed"
                if File.Exists(clientLog) then
                    Console.Out.Write(File.ReadAllText(clientLog))
                status
            else
                printfn "OK"
                0
    finally
        cleanup ()

exit (main ())
