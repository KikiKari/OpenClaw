// abstraction-provenance: {"artifact_sha256": "73341044ecd355f072d9a29db8777da4123b96c47eab7ebd62205ba56861e7dd", "source_sha256": "b9f9f7d077816c22c00e1b63104179e775df75e2d0c7148a2b5af200ff8a17a6", "target_language": "fsharp"}
// gateway-network-docker.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/gateway-network-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

exception CommandFailed of int

let rootDir = Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, "..", ".."))
let imageName = "openclaw-gateway-network-e2e"
let port = "18789"
let token = sprintf "e2e-%d-%d" (DateTimeOffset.UtcNow.ToUnixTimeSeconds()) Environment.ProcessId
let netName = sprintf "openclaw-net-e2e-%d" Environment.ProcessId
let gatewayName = sprintf "openclaw-gateway-e2e-%d" Environment.ProcessId

let startProcess (executable: string) (arguments: string list) redirectOutput =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- executable
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- redirectOutput
    startInfo.RedirectStandardError <- redirectOutput

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    Process.Start(startInfo)

let run (executable: string) (arguments: string list) =
    use process = startProcess executable arguments false
    process.WaitForExit()
    if process.ExitCode <> 0 then
        raise (CommandFailed process.ExitCode)

let runIgnoringFailure (executable: string) (arguments: string list) =
    try
        use process = startProcess executable arguments true
        process.WaitForExit()
    with _ ->
        ()

let runCapture (executable: string) (arguments: string list) =
    use process = startProcess executable arguments true
    let stdoutTask = process.StandardOutput.ReadToEndAsync()
    let stderrTask = process.StandardError.ReadToEndAsync()
    process.WaitForExit()
    let stdout = stdoutTask.GetAwaiter().GetResult()
    let stderr = stderrTask.GetAwaiter().GetResult()
    process.ExitCode, stdout, stderr

let runLogged (_label: string) executable arguments =
    run executable arguments

let cleanup () =
    runIgnoringFailure "docker" [ "rm"; "-f"; gatewayName ]
    runIgnoringFailure "docker" [ "network"; "rm"; netName ]

let containerIsRunning () =
    let exitCode, stdout, _ =
        runCapture "docker" [ "inspect"; "-f"; "{{.State.Running}}"; gatewayName ]

    exitCode = 0 && stdout.Trim() = "true"

let main () =
    try
        try
            printfn "Building Docker image..."
            runLogged
                "gateway-network-build"
                "docker"
                [ "build"
                  "-t"; imageName
                  "-f"; Path.Combine(rootDir, "scripts", "e2e", "Dockerfile")
                  rootDir ]

            printfn "Creating Docker network..."
            run "docker" [ "network"; "create"; netName ]

            printfn "Starting gateway container..."
            let gatewayCommand =
                """set -euo pipefail; entry=dist/index.mjs; [ -f "$entry" ] || entry=dist/index.js; node "$entry" config set gateway.controlUi.enabled false >/dev/null; node "$entry" gateway --port """
                + port
                + """ --bind lan --allow-unconfigured > /tmp/gateway-net-e2e.log 2>&1"""

            run
                "docker"
                [ "run"; "-d"
                  "--name"; gatewayName
                  "--network"; netName
                  "-e"; "OPENCLAW_GATEWAY_TOKEN=" + token
                  "-e"; "OPENCLAW_SKIP_CHANNELS=1"
                  "-e"; "OPENCLAW_SKIP_GMAIL_WATCHER=1"
                  "-e"; "OPENCLAW_SKIP_CRON=1"
                  "-e"; "OPENCLAW_SKIP_CANVAS_HOST=1"
                  imageName
                  "bash"; "-lc"; gatewayCommand ]

            printfn "Waiting for gateway to come up..."
            let mutable ready = false
            let mutable attempt = 0

            while not ready && attempt < 40 do
                attempt <- attempt + 1

                if not (containerIsRunning ()) then
                    attempt <- 40
                else
                    let connectionCheck =
                        sprintf
                            """node --input-type=module -e '
import net from "node:net";
const socket = net.createConnection({ host: "127.0.0.1", port: %s });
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
' >/dev/null 2>&1"""
                            port

                    let connectionResult =
                        runCapture
                            "docker"
                            [ "exec"; gatewayName; "bash"; "-lc"; connectionCheck ]

                    if fst3 connectionResult = 0 then
                        ready <- true
                    else
                        let logCheck =
                            runCapture
                                "docker"
                                [ "exec"
                                  gatewayName
                                  "bash"
                                  "-lc"
                                  "grep -q \"listening on ws://\" /tmp/gateway-net-e2e.log 2>/dev/null" ]

                        if fst3 logCheck = 0 then
                            ready <- true
                        else
                            System.Threading.Thread.Sleep(500)

            if not ready then
                printfn "Gateway failed to start"

                if containerIsRunning () then
                    runIgnoringFailure
                        "docker"
                        [ "exec"
                          gatewayName
                          "bash"
                          "-lc"
                          "tail -n 80 /tmp/gateway-net-e2e.log" ]
                else
                    let exitCode, stdout, stderr = runCapture "docker" [ "logs"; gatewayName ]
                    let output = stdout + stderr
                    let lines = output.Split([| "\r\n"; "\n"; "\r" |], StringSplitOptions.None)
                    let start = max 0 (lines.Length - 120)
                    for index in start .. lines.Length - 1 do
                        printfn "%s" lines[index]

                1
            else
                printfn "Running client container (connect + health)..."

                let clientScript =
                    """import { WebSocket } from "ws";
import { PROTOCOL_VERSION } from "./src/gateway/protocol/index.ts";

const url = process.env.GW_URL;
const token = process.env.GW_TOKEN;
if (!url || !token) throw new Error("missing GW_URL/GW_TOKEN");

const ws = new WebSocket(url);
await new Promise((resolve, reject) => {
  const t = setTimeout(() => reject(new Error("ws open timeout")), 5000);
  ws.once("open", () => {
    clearTimeout(t);
    resolve();
  });
});

function onceFrame(filter, timeoutMs = 5000) {
  return new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("timeout")), timeoutMs);
    const handler = (data) => {
      const obj = JSON.parse(String(data));
      if (!filter(obj)) return;
      clearTimeout(t);
      ws.off("message", handler);
      resolve(obj);
    };
    ws.on("message", handler);
  });
}

ws.send(
  JSON.stringify({
    type: "req",
    id: "c1",
    method: "connect",
    params: {
      minProtocol: PROTOCOL_VERSION,
      maxProtocol: PROTOCOL_VERSION,
      client: {
        id: "test",
        displayName: "docker-net-e2e",
        version: "dev",
        platform: process.platform,
        mode: "test",
      },
      caps: [],
      auth: { token },
    },
  }),
);
const connectRes = await onceFrame((o) => o?.type === "res" && o?.id === "c1");
if (!connectRes.ok) throw new Error("connect failed: " + (connectRes.error?.message ?? "unknown"));

ws.close();
console.log("ok");"""

                let clientCommand =
                    "node --import tsx - <<'NODE'\n"
                    + clientScript
                    + "\nNODE"

                runLogged
                    "gateway-network-client"
                    "docker"
                    [ "run"; "--rm"
                      "--network"; netName
                      "-e"; "GW_URL=ws://" + gatewayName + ":" + port
                      "-e"; "GW_TOKEN=" + token
                      imageName
                      "bash"; "-lc"; clientCommand ]

                printfn "OK"
                0
        with
        | CommandFailed exitCode -> exitCode
        | error ->
            eprintfn "%s" error.Message
            1
    finally
        cleanup ()

[<EntryPoint>]
let main _ =
    main ()
