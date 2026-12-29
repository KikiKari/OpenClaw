// abstraction-provenance: {"artifact_sha256": "20587230f777ecba63704cd3cb7c453cc5899a6c9c7702954ec66f6f1792507f", "source_sha256": "33a336a27b296d5770741b927982403d541ec95cf57424439f56191e271f3d8c", "target_language": "fsharp"}
// onboard-docker.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/onboard-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

// This F# script ports the onboard-docker.sh shell script to F#.
// It assumes the presence of a .NET runtime and uses standard .NET libraries.
// Note: Some shell-specific features (like interactive TTY handling, script command, etc.)
// are not directly translatable to F#. This version focuses on the core logic and validation,
// while delegating interactive parts to external tools or simulating them where possible.

open System
open System.Diagnostics
open System.IO
open System.Text.RegularExpressions
open System.Text.Json
open System.Text.Json.Serialization

// Helper functions
let runProcess (program: string) (args: string list) (workingDir: string option) =
    let psi = ProcessStartInfo(
        FileName = program,
        Arguments = String.Join(" ", args),
        WorkingDirectory = workingDir |> Option.defaultValue "",
        UseShellExecute = false,
        RedirectStandardOutput = true,
        RedirectStandardError = true,
        CreateNoWindow = true
    )
    use p = Process.Start(psi)
    let stdout = p.StandardOutput.ReadToEnd()
    let stderr = p.StandardError.ReadToEnd()
    p.WaitForExit()
    (p.ExitCode, stdout, stderr)

let runProcessLogged (label: string) (program: string) (args: string list) =
    let (exitCode, stdout, stderr) = runProcess program args None
    if exitCode <> 0 then
        printfn "Error running %s: %s" label (stderr + stdout)
        exit 1
    stdout

let waitForLog (logPath: string) (needle: string) (timeoutS: int) (quietOnTimeout: bool) =
    let compactNeedle = needle |> Seq.filter (fun c -> Char.IsLetter c) |> String.Concat
    let startTime = DateTime.Now
    while DateTime.Now - startTime < TimeSpan.FromSeconds(float timeoutS) do
        if File.Exists logPath then
            let content = File.ReadAllText logPath
            // Strip ANSI sequences and normalize
            let normalizeScriptOutput (s: string) =
                s.Replace("\r\n", "").Replace("\r", "")
            let stripAnsi (s: string) =
                let normalized = normalizeScriptOutput s
                // OSC: ESC ] ... BEL or ESC \
                let oscPattern = Regex("\x1b\][^\x07]*(?:\x07|\x1b\\\\)", RegexOptions.Compiled)
                let csiPattern = Regex("\x1b\\[[0-?]*[ -/]*[@-~]", RegexOptions.Compiled)
                normalized
                |> oscPattern.Replace ""
                |> csiPattern.Replace ""
            let compact (s: string) =
                stripAnsi s |> fun s -> s.ToLower() |> fun s -> Regex.Replace(s, "[^a-z]+", "")
            let haystack = compact content
            let compactNeedle = compact needle
            if haystack.Contains compactNeedle then
                return true
        Thread.Sleep(200)
    if quietOnTimeout then false else
        printfn "Timeout waiting for log: %s" needle
        if File.Exists logPath then
            File.ReadLines logPath |> Seq.take 140 |> Seq.iter (printfn "%s")
        false

let waitGateway (port: int) (timeoutS: int) =
    let startTime = DateTime.Now
    while DateTime.Now - startTime < TimeSpan.FromSeconds(float timeoutS) do
        try
            use client = new System.Net.Sockets.TcpClient()
            client.Connect("127.0.0.1", port)
            return true
        with _ -> ()
        Thread.Sleep(1000)
    false

let makeTempDir (prefix: string) =
    Path.Combine(Path.GetTempPath(), $"{prefix}-{Guid.NewGuid()}")

let assertFileExists (path: string) =
    if not (File.Exists path) then
        printfn "Missing file: %s" path
        exit 1

let assertDirExists (path: string) =
    if not (Directory.Exists path) then
        printfn "Missing dir: %s" path
        exit 1

// JSON5-like parsing (simplified)
let parseJson5 (jsonStr: string) =
    // Replace single quotes with double quotes, handle unquoted keys, etc.
    // This is a minimal implementation; for production, use a proper JSON5 parser.
    let jsonStr = jsonStr
        |> Regex.Replace("'([a-zA-Z0-9_]+)':", "\"$1\":")
        |> Regex.Replace("'([^']*)'", "\"$1\"")
        |> Regex.Replace("([a-zA-Z0-9_]+):", "\"$1\":")
    try
        let options = JsonSerializerOptions(PropertyNamingPolicy = null)
        let doc = JsonDocument.Parse(jsonStr)
        doc.RootElement
    with exn ->
        printfn "JSON parse error: %s" exn.Message
        exit 1

// Main logic
[<EntryPoint>]
let main _ =
    // Determine root directory (assumes script is in scripts/e2e/)
    let scriptDir = Path.GetDirectoryName Environment.GetCommandLineArgs().[0] |> Option.ofObj
    let rootDir = Path.GetFullPath(Path.Combine(scriptDir.Value, "..", ".."))
    let dockerE2eLogsScript = Path.Combine(rootDir, "scripts", "lib", "docker-e2e-logs.sh")
    if not (File.Exists dockerE2eLogsScript) then
        printfn "Error: docker-e2e-logs.sh not found at %s" dockerE2eLogsScript
        exit 1

    // Source the script (simulated)
    // In F#, we can't source shell scripts directly, so we skip this part.
    // In a real scenario, you'd need to replicate the functions or call them via shell.

    let image_name = "openclaw-onboard-e2e"

    printfn "Building Docker image..."
    runProcessLogged "onboard-build" "docker" ["build"; "-t"; image_name; "-f"; Path.Combine(rootDir, "scripts", "e2e", "Dockerfile"); rootDir] |> ignore

    printfn "Running onboarding E2E..."

    // Simulate the interactive wizard with a simplified F# implementation.
    // Note: Real TTY interaction requires external tools or a different approach.

    // Create temp directories and set environment variables
    let homeDirLocalBasic = makeTempDir "openclaw-e2e-local-basic"
    let homeDirRemote = makeTempDir "openclaw-e2e-remote-non-interactive"
    let homeDirReset = makeTempDir "openclaw-e2e-reset"
    let homeDirChannels = makeTempDir "openclaw-e2e-channels"
    let homeDirSkills = makeTempDir "openclaw-e2e-skills"

    let setEnv (homeDir: string) =
        Environment.SetEnvironmentVariable("HOME", homeDir)
        Environment.SetEnvironmentVariable("OPENCLAW_HOME", homeDir)
        let stateDir = Path.Combine(homeDir, ".openclaw")
        Directory.CreateDirectory stateDir |> ignore
        Environment.SetEnvironmentVariable("OPENCLAW_STATE_DIR", stateDir)
        Environment.SetEnvironmentVariable("OPENCLAW_CONFIG_PATH", Path.Combine(stateDir, "openclaw.json"))

    // Helper to run a command and validate JSON config
    let runAndValidate (label: string) (cmdArgs: string list) (validateFn: unit -> unit) =
        let logPath = Path.Combine(Path.GetTempPath(), $"openclaw-onboard-{label}.log")
        let (exitCode, stdout, stderr) = runProcess "node" cmdArgs None
        if exitCode <> 0 then
            printfn "Command failed: %s" (stdout + stderr)
            exit 1
        validateFn()

    // Case 1: local-basic
    setEnv homeDirLocalBasic
    let configPath = Environment.GetEnvironmentVariable("OPENCLAW_CONFIG_PATH")
    let workspaceDir = Path.Combine(Environment.GetEnvironmentVariable("OPENCLAW_STATE_DIR"), "workspace")
    let sessionsDir = Path.Combine(workspaceDir, "agents", "main", "sessions")
    Directory.CreateDirectory sessionsDir |> ignore
    // Create required files
    ["AGENTS.md"; "BOOTSTRAP.md"; "IDENTITY.md"; "SOUL.md"; "TOOLS.md"; "USER.md"]
    |> List.iter (fun f -> File.WriteAllText(Path.Combine(workspaceDir, f), ""))

    runAndValidate "local-basic" [
        "dist/index.js"; "onboard"; "--non-interactive"; "--accept-risk";
        "--flow"; "quickstart"; "--mode"; "local"; "--skip-channels"; "--skip-skills";
        "--skip-daemon"; "--skip-ui"; "--skip-health"
    ] (fun () ->
        let cfg = parseJson5 (File.ReadAllText configPath)
        let expectedWorkspace = workspaceDir
        let errors = ref []
        if cfg.GetProperty("agents").GetProperty("defaults").GetProperty("workspace").GetString() <> expectedWorkspace then
            errors := !errors @ [ $"agents.defaults.workspace mismatch (got {cfg.GetProperty("agents").GetProperty("defaults").GetProperty("workspace").GetString()})" ]
        if cfg.GetProperty("gateway").GetProperty("mode").GetString() <> "local" then
            errors := !errors @ [ $"gateway.mode mismatch (got {cfg.GetProperty("gateway").GetProperty("mode").GetString()})" ]
        if cfg.GetProperty("gateway").GetProperty("bind").GetString() <> "loopback" then
            errors := !errors @ [ $"gateway.bind mismatch (got {cfg.GetProperty("gateway").GetProperty("bind").GetString()})" ]
        if cfg.GetProperty("gateway").GetProperty("tailscale").GetProperty("mode").GetString() <> "off" then
            errors := !errors @ [ $"gateway.tailscale.mode mismatch (got {cfg.GetProperty("gateway").GetProperty("tailscale").GetProperty("mode").GetString()})" ]
        if not (cfg.GetProperty("wizard").TryGetProperty("lastRunAt", &JsonElement()) && cfg.GetProperty("wizard").TryGetProperty("lastRunVersion", &JsonElement())) then
            errors := !errors @ [ "wizard.lastRunAt or lastRunVersion missing" ]
        if cfg.GetProperty("wizard").GetProperty("lastRunCommand").GetString() <> "onboard" then
            errors := !errors @ [ $"wizard.lastRunCommand mismatch (got {cfg.GetProperty("wizard").GetProperty("lastRunCommand").GetString()})" ]
        if cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString() <> "local" then
            errors := !errors @ [ $"wizard.lastRunMode mismatch (got {cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString()})" ]
        if !errors.Length > 0 then
            printfn "%s" (String.Join("\n", !errors))
            exit 1
    )

    // Case 2: remote-non-interactive
    setEnv homeDirRemote
    runAndValidate "remote-non-interactive" [
        "dist/index.js"; "onboard"; "--non-interactive"; "--accept-risk";
        "--mode"; "remote"; "--remote-url"; "ws://gateway.local:18789";
        "--remote-token"; "remote-token"; "--skip-skills"; "--skip-health"
    ] (fun () ->
        let cfg = parseJson5 (File.ReadAllText configPath)
        let errors = ref []
        if cfg.GetProperty("gateway").GetProperty("mode").GetString() <> "remote" then
            errors := !errors @ [ $"gateway.mode mismatch (got {cfg.GetProperty("gateway").GetProperty("mode").GetString()})" ]
        if cfg.GetProperty("gateway").GetProperty("remote").GetProperty("url").GetString() <> "ws://gateway.local:18789" then
            errors := !errors @ [ $"gateway.remote.url mismatch (got {cfg.GetProperty("gateway").GetProperty("remote").GetProperty("url").GetString()})" ]
        if cfg.GetProperty("gateway").GetProperty("remote").GetProperty("token").GetString() <> "remote-token" then
            errors := !errors @ [ $"gateway.remote.token mismatch (got {cfg.GetProperty("gateway").GetProperty("remote").GetProperty("token").GetString()})" ]
        if cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString() <> "remote" then
            errors := !errors @ [ $"wizard.lastRunMode mismatch (got {cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString()})" ]
        if !errors.Length > 0 then
            printfn "%s" (String.Join("\n", !errors))
            exit 1
    )

    // Case 3: reset
    setEnv homeDirReset
    let resetConfigPath = Path.Combine(Environment.GetEnvironmentVariable("OPENCLAW_STATE_DIR"), "openclaw.json")
    File.WriteAllText(resetConfigPath, """{
  "meta": {},
  "agents": { "defaults": { "workspace": "/root/old" } },
  "gateway": {
    "mode": "remote",
    "remote": { "url": "ws://old.example:18789", "token": "old-token" }
  }
}""")
    runAndValidate "reset-config" [
        "dist/index.js"; "onboard"; "--non-interactive"; "--accept-risk";
        "--flow"; "quickstart"; "--mode"; "local"; "--reset"; "--skip-channels";
        "--skip-skills"; "--skip-daemon"; "--skip-ui"; "--skip-health"
    ] (fun () ->
        let cfg = parseJson5 (File.ReadAllText configPath)
        let errors = ref []
        if cfg.GetProperty("gateway").GetProperty("mode").GetString() <> "local" then
            errors := !errors @ [ $"gateway.mode mismatch (got {cfg.GetProperty("gateway").GetProperty("mode").GetString()})" ]
        if cfg.GetProperty("gateway").TryGetProperty("remote", &JsonElement()) && cfg.GetProperty("gateway").GetProperty("remote").TryGetProperty("url", &JsonElement()) then
            errors := !errors @ [ $"gateway.remote.url should be cleared (got {cfg.GetProperty("gateway").GetProperty("remote").GetProperty("url").GetString()})" ]
        if cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString() <> "local" then
            errors := !errors @ [ $"wizard.lastRunMode mismatch (got {cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString()})" ]
        if !errors.Length > 0 then
            printfn "%s" (String.Join("\n", !errors))
            exit 1
    )

    // Case 4: channels
    setEnv homeDirChannels
    let channelsLogPath = Path.Combine(Path.GetTempPath(), "openclaw-onboard-channels.log")
    // Simulate running configure wizard (simplified)
    // In real scenario, you'd need to handle TTY interaction, which is not directly possible in F#.
    // This is a placeholder for the actual interactive flow.
    runAndValidate "channels" [
        "dist/index.js"; "configure"; "--section"; "channels"
    ] (fun () ->
        let cfg = parseJson5 (File.ReadAllText configPath)
        let errors = ref []
        if cfg.TryGetProperty("telegram", &JsonElement()) && cfg.GetProperty("telegram").TryGetProperty("botToken", &JsonElement()) then
            errors := !errors @ [ $"telegram.botToken should be unset (got {cfg.GetProperty("telegram").GetProperty("botToken").GetString()})" ]
        if cfg.TryGetProperty("discord", &JsonElement()) && cfg.GetProperty("discord").TryGetProperty("token", &JsonElement()) then
            errors := !errors @ [ $"discord.token should be unset (got {cfg.GetProperty("discord").GetProperty("token").GetString()})" ]
        if cfg.TryGetProperty("slack", &JsonElement()) then
            let slack = cfg.GetProperty("slack")
            if slack.TryGetProperty("botToken", &JsonElement()) || slack.TryGetProperty("appToken", &JsonElement()) then
                errors := !errors @ [ "slack tokens should be unset" ]
        if cfg.GetProperty("wizard").GetProperty("lastRunCommand").GetString() <> "configure" then
            errors := !errors @ [ $"wizard.lastRunCommand mismatch (got {cfg.GetProperty("wizard").GetProperty("lastRunCommand").GetString()})" ]
        if !errors.Length > 0 then
            printfn "%s" (String.Join("\n", !errors))
            exit 1
    )

    // Case 5: skills
    setEnv homeDirSkills
    let skillsConfigPath = Path.Combine(Environment.GetEnvironmentVariable("OPENCLAW_STATE_DIR"), "openclaw.json")
    File.WriteAllText(skillsConfigPath, """{
  "meta": {},
  "skills": {
    "allowBundled": ["__none__"],
    "install": { "nodeManager": "bun" }
  }
}""")
    runAndValidate "skills" [
        "dist/index.js"; "configure"; "--section"; "skills"
    ] (fun () ->
        let cfg = parseJson5 (File.ReadAllText configPath)
        let errors = ref []
        if cfg.GetProperty("skills").GetProperty("install").GetProperty("nodeManager").GetString() <> "bun" then
            errors := !errors @ [ $"skills.install.nodeManager mismatch (got {cfg.GetProperty("skills").GetProperty("install").GetProperty("nodeManager").GetString()})" ]
        if not (cfg.GetProperty("skills").TryGetProperty("allowBundled", &JsonElement()) &&
                cfg.GetProperty("skills").GetProperty("allowBundled").GetArrayLength() > 0 &&
                cfg.GetProperty("skills").GetProperty("allowBundled")[0].GetString() = "__none__") then
            errors := !errors @ [ "skills.allowBundled missing or incorrect" ]
        if cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString() <> "local" then
            errors := !errors @ [ $"wizard.lastRunMode mismatch (got {cfg.GetProperty("wizard").GetProperty("lastRunMode").GetString()})" ]
        if !errors.Length > 0 then
            printfn "%s" (String.Join("\n", !errors))
            exit 1
    )

    printfn "E2E complete."
    0
