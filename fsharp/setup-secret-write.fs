// abstraction-provenance: {"artifact_sha256": "a4f4ce183ec05a8c6b3429a3a8716d411d051083bd625e6626c49a3ce8630292", "source_sha256": "eb329c9ad90fe7f2c211dd5d35aed9557a4387c1092c4569ebb4e3f4db2d3557", "target_language": "fsharp"}
// setup-secret-write.sh — portiert nach fsharp
// Quelle: shell, workspace@local:scripts/setup-secret-write.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text

let run (command: string) (arguments: string list) =
    let startInfo = ProcessStartInfo(command)
    startInfo.UseShellExecute <- false

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = Process.Start(startInfo)
    process.WaitForExit()

    if process.ExitCode <> 0 then
        failwithf "Command failed with exit code %d: %s" process.ExitCode command

let runCapture (command: string) (arguments: string list) =
    let startInfo = ProcessStartInfo(command)
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = Process.Start(startInfo)
    let output = process.StandardOutput.ReadToEnd()
    process.WaitForExit()

    if process.ExitCode <> 0 then
        failwithf "Command failed with exit code %d: %s" process.ExitCode command

    output

let runWithInput (command: string) (arguments: string list) (input: string) =
    let startInfo = ProcessStartInfo(command)
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardInput <- true
    startInfo.RedirectStandardOutput <- true

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = Process.Start(startInfo)
    process.StandardInput.Write(input)
    process.StandardInput.Close()
    process.StandardOutput.ReadToEnd() |> ignore
    process.WaitForExit()

    if process.ExitCode <> 0 then
        failwithf "Command failed with exit code %d: %s" process.ExitCode command

let envScript =
    "set -euo pipefail\n" +
    "source /home/openclaw/.config/openclaw/env\n" +
    "printf '%s\\0%s\\0' \"$OPENROUTER_API_KEY\" \"$OPENAI_API_KEY\""

let envOutput = runCapture "/bin/bash" [ "-c"; envScript ]
let keys = envOutput.Split([| '\000' |], StringSplitOptions.None)

if keys.Length < 2 then
    failwith "Could not read API keys from the environment file."

let openRouterApiKey = keys.[0]
let openAiApiKey = keys.[1]

let secretsDir = "/secret-store"
let yamlPath = "/home/openclaw/.openclaw/workspace/memory/model-pools.yaml"

run "sudo" [ "mkdir"; "-p"; secretsDir ]
run "sudo" [ "chmod"; "750"; secretsDir ]
run "sudo" [ "chown"; "openclaw:openclaw"; secretsDir ]

runWithInput "sudo" [ "tee"; secretsDir + "/default-model.json" ]
    (sprintf "{ \"provider\": \"openrouter\", \"token\": \"%s\" }\n" openRouterApiKey)

runWithInput "sudo" [ "tee"; secretsDir + "/proxy-model.json" ]
    (sprintf "{ \"provider\": \"openai\", \"token\": \"%s\" }\n" openAiApiKey)

run "sudo"
    [ "chmod"; "600"; secretsDir + "/default-model.json"; secretsDir + "/proxy-model.json" ]

let yamlContent =
    """pools:
  - name: pool_default
    id: default
    model: openrouter/moonshotai/kimi-k3
    weight: 0.8
    secretsPath: /secret-store/default-model.json

  - name: pool_proxy
    id: proxy
    model: openrouter/auto
    weight: 0.2
    secretsPath: /secret-store/proxy-model.json

routing:
  - name: latency_and_error_based
    criteria:
      - latency_ms: "< 200"
      - error_rate_pct: "< 1"
    route_to: pool_default
  - name: fallback_if_issues
    criteria:
      - latency_ms: ">= 200"
      - error_rate_pct: ">= 1"
    route_to: pool_proxy

fallbacks:
  - model: openrouter/moonshotai/kimi-k3
  - model: openai/gpt-5.6-luna

logging:
  events:
    request_decisions: true
    memory_store_path: /memory/logs/model-routing.log
  retention_days: 14

security:
  secrets_encryption: true
  access_control:
    - role: model-operator
      allow: [read, write]
    - role: monitor
      allow: [read]
"""

File.WriteAllText(yamlPath, yamlContent, UTF8Encoding(false))

Console.WriteLine("=== ERLEDIGT ===")
Console.WriteLine("Secrets:")
run "sudo" [ "ls"; "-la"; secretsDir + "/" ]
Console.WriteLine()
Console.WriteLine("YAML: " + yamlPath)
run "ls" [ "-la"; yamlPath ]
