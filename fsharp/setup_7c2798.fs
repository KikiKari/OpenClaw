// abstraction-provenance: {"artifact_sha256": "e3f8dfd2d0cac0fc3c0f237f6a8f2ef1b7905084c24ea8c25e245cd873912cb7", "source_sha256": "7c279836c2c2bf7bf1f0cd8868a320423a0e69387a65cec698db01e1d888a57a", "target_language": "fsharp"}
// setup.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/setup.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Text.Json
open System.Text.RegularExpressions

exception SetupFailure of int

let fail (message: string) =
    eprintfn "ERROR: %s" message
    raise (SetupFailure 1)

let getEnv (name: string) (fallback: string) =
    match Environment.GetEnvironmentVariable(name) with
    | null -> fallback
    | value -> value

let isSet (name: string) =
    not (String.IsNullOrEmpty(Environment.GetEnvironmentVariable(name)))

let setEnv (name: string) (value: string) =
    Environment.SetEnvironmentVariable(name, value)

let runProcess
    (executable: string)
    (arguments: string list)
    (captureOutput: bool)
    (suppressStderr: bool)
    (environment: (string * string) list) =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- executable
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- captureOutput
    startInfo.RedirectStandardError <- suppressStderr
    for argument in arguments do
        startInfo.ArgumentList.Add(argument)
    for key, value in environment do
        startInfo.Environment[key] <- value

    use process = new Process()
    process.StartInfo <- startInfo

    try
        if not (process.Start()) then
            (1, "")
        else
            let output =
                if captureOutput then process.StandardOutput.ReadToEnd()
                else ""
            if suppressStderr then
                process.StandardError.ReadToEnd() |> ignore
            process.WaitForExit()
            (process.ExitCode, output.TrimEnd([| '\n' |]))
    with
    | :? System.ComponentModel.Win32Exception -> (127, "")

let commandExists (command: string) =
    let path = getEnv "PATH" ""
    let extensions =
        if OperatingSystem.IsWindows() then
            let ext = getEnv "PATHEXT" ".EXE;.CMD;.BAT"
            ext.Split(';', StringSplitOptions.RemoveEmptyEntries)
        else
            [| "" |]

    path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
    |> Array.exists (fun directory ->
        extensions
        |> Array.exists (fun extension ->
            let candidate =
                if Path.HasExtension(command) || extension = "" then command
                else command + extension
            File.Exists(Path.Combine(directory, candidate))))

let requireCmd (command: string) =
    if not (commandExists command) then
        eprintfn "Missing dependency: %s" command
        raise (SetupFailure 1)

let runChecked executable arguments =
    let code, _ = runProcess executable arguments false false []
    if code <> 0 then raise (SetupFailure code)

let runDockerBuild arguments =
    // Dockerfile uses BuildKit-only syntax (RUN --mount=type=cache). Force
    // BuildKit so hosts defaulting to the legacy builder do not fail.
    let code, _ = runProcess "docker" ("build" :: arguments) false false [ "DOCKER_BUILDKIT", "1" ]
    if code <> 0 then raise (SetupFailure code)

let isTruthyValue (raw: string) =
    match raw.ToLowerInvariant() with
    | "1" | "true" | "yes" | "on" -> true
    | _ -> false

let readConfigGatewayToken (configDirectory: string) =
    let configPath = Path.Combine(configDirectory, "openclaw.json")
    if not (File.Exists(configPath)) then
        ""
    else
        try
            use document = JsonDocument.Parse(File.ReadAllText(configPath))
            let mutable gateway = Unchecked.defaultof<JsonElement>
            let mutable auth = Unchecked.defaultof<JsonElement>
            let mutable token = Unchecked.defaultof<JsonElement>
            if document.RootElement.ValueKind = JsonValueKind.Object
               && document.RootElement.TryGetProperty("gateway", &gateway)
               && gateway.ValueKind = JsonValueKind.Object
               && gateway.TryGetProperty("auth", &auth)
               && auth.ValueKind = JsonValueKind.Object
               && auth.TryGetProperty("token", &token)
               && token.ValueKind = JsonValueKind.String then
                token.GetString().Trim()
            else
                ""
        with _ ->
            ""

let readEnvGatewayToken (envPath: string) =
    if not (File.Exists(envPath)) then
        ""
    else
        let mutable token = ""
        for line in File.ReadAllLines(envPath) do
            let line = line.TrimEnd('\r')
            if line.StartsWith("OPENCLAW_GATEWAY_TOKEN=", StringComparison.Ordinal) then
                token <- line.Substring("OPENCLAW_GATEWAY_TOKEN=".Length)
        token

let containsDisallowedChars (value: string) =
    value.IndexOfAny([| '\n'; '\r'; '\t' |]) >= 0

let isValidTimezone (value: string) =
    let path = Path.Combine("/usr/share/zoneinfo", value)
    File.Exists(path) || (Directory.Exists(path) && not (File.GetAttributes(path).HasFlag(FileAttributes.Directory) |> not))

let validateMountPathValue (label: string) (value: string) =
    if String.IsNullOrEmpty(value) then
        fail (label + " cannot be empty.")
    if containsDisallowedChars value then
        fail (label + " contains unsupported control characters.")
    if value |> Seq.exists Char.IsWhiteSpace then
        fail (label + " cannot contain whitespace.")

let validateNamedVolume (value: string) =
    if not (Regex.IsMatch(value, "^[A-Za-z0-9][A-Za-z0-9_.-]*$")) then
        fail "OPENCLAW_HOME_VOLUME must match [A-Za-z0-9][A-Za-z0-9_.-]* when using a named volume."

let validateMountSpec (mount: string) =
    if containsDisallowedChars mount then
        fail "OPENCLAW_EXTRA_MOUNTS entries cannot contain control characters."
    // Keep mount specs strict to avoid YAML structure injection.
    // Expected format: source:target[:options]
    if not (Regex.IsMatch(mount, "^[^\\s,:]+:[^\\s,:]+(:[^\\s,:]+)?$")) then
        fail (sprintf "Invalid mount format '%s'. Expected source:target[:options] without spaces." mount)

let isUnixSocket (path: string) =
    if not (File.Exists(path) || Directory.Exists(path)) then
        false
    else
        let code, output =
            runProcess "stat" [ "-c"; "%F"; path ] true true []
        if code = 0 && output.Contains("socket", StringComparison.OrdinalIgnoreCase) then
            true
        else
            let code, output = runProcess "stat" [ "-f"; "%HT"; path ] true true []
            code = 0 && output.Contains("socket", StringComparison.OrdinalIgnoreCase)

let getSocketGid (path: string) =
    let code, output = runProcess "stat" [ "-c"; "%g"; path ] true true []
    if code = 0 then output
    else
        let code, output = runProcess "stat" [ "-f"; "%g"; path ] true true []
        if code = 0 then output else ""

let jsonString (value: string) =
    JsonSerializer.Serialize(value)

let main () =
    let rootDirectory =
        Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, "../.."))
    let composeFile = Path.Combine(rootDirectory, "docker-compose.yml")
    let extraComposeFile = Path.Combine(rootDirectory, "docker-compose.extra.yml")
    let imageName = getEnv "OPENCLAW_IMAGE" "openclaw:local"
    let extraMounts = getEnv "OPENCLAW_EXTRA_MOUNTS" ""
    let homeVolumeName = getEnv "OPENCLAW_HOME_VOLUME" ""
    let rawSandboxSetting = getEnv "OPENCLAW_SANDBOX" ""
    let mutable sandboxEnabled = ""
    let mutable dockerSocketPath = getEnv "OPENCLAW_DOCKER_SOCKET" ""
    let timezone = getEnv "OPENCLAW_TZ" ""

    requireCmd "docker"
    let composeVersionCode, _ =
        runProcess "docker" [ "compose"; "version" ] false true []
    if composeVersionCode <> 0 then
        eprintfn "Docker Compose not available (try: docker compose version)"
        raise (SetupFailure 1)

    if String.IsNullOrEmpty(dockerSocketPath) then
        let dockerHost = getEnv "DOCKER_HOST" ""
        if dockerHost.StartsWith("unix://", StringComparison.Ordinal) then
            dockerSocketPath <- dockerHost.Substring("unix://".Length)
    if String.IsNullOrEmpty(dockerSocketPath) then
        dockerSocketPath <- "/var/run/docker.sock"

    if isTruthyValue rawSandboxSetting then
        sandboxEnabled <- "1"

    let homeDirectory = getEnv "HOME" (Environment.GetFolderPath(Environment.SpecialFolder.UserProfile))
    let configDirectory = getEnv "OPENCLAW_CONFIG_DIR" (Path.Combine(homeDirectory, ".openclaw"))
    let workspaceDirectory = getEnv "OPENCLAW_WORKSPACE_DIR" (Path.Combine(configDirectory, "workspace"))

    validateMountPathValue "OPENCLAW_CONFIG_DIR" configDirectory
    validateMountPathValue "OPENCLAW_WORKSPACE_DIR" workspaceDirectory

    if not (String.IsNullOrEmpty(homeVolumeName)) then
        if homeVolumeName.Contains("/") then
            validateMountPathValue "OPENCLAW_HOME_VOLUME" homeVolumeName
        else
            validateNamedVolume homeVolumeName

    if containsDisallowedChars extraMounts then
        fail "OPENCLAW_EXTRA_MOUNTS cannot contain control characters."

    if not (String.IsNullOrEmpty(sandboxEnabled)) then
        validateMountPathValue "OPENCLAW_DOCKER_SOCKET" dockerSocketPath

    if not (String.IsNullOrEmpty(timezone)) then
        if containsDisallowedChars timezone then
            fail "OPENCLAW_TZ contains unsupported control characters."
        if not (Regex.IsMatch(timezone, "^[A-Za-z0-9/_+\\-]+$")) then
            fail "OPENCLAW_TZ must be a valid IANA timezone string (e.g. Asia/Shanghai)."
        if not (isValidTimezone timezone) then
            fail "OPENCLAW_TZ must match a timezone in /usr/share/zoneinfo (e.g. Asia/Shanghai)."

    Directory.CreateDirectory(configDirectory) |> ignore
    Directory.CreateDirectory(workspaceDirectory) |> ignore
    // Seed directory tree eagerly so bind mounts work even on Docker Desktop/Windows
    // where the container (even as root) cannot create new host subdirectories.
    Directory.CreateDirectory(Path.Combine(configDirectory, "identity")) |> ignore
    Directory.CreateDirectory(Path.Combine(configDirectory, "agents", "main", "agent")) |> ignore
    Directory.CreateDirectory(Path.Combine(configDirectory, "agents", "main", "sessions")) |> ignore

    setEnv "OPENCLAW_CONFIG_DIR" configDirectory
    setEnv "OPENCLAW_WORKSPACE_DIR" workspaceDirectory
    setEnv "OPENCLAW_GATEWAY_PORT" (getEnv "OPENCLAW_GATEWAY_PORT" "18789")
    setEnv "OPENCLAW_BRIDGE_PORT" (getEnv "OPENCLAW_BRIDGE_PORT" "18790")
    setEnv "OPENCLAW_GATEWAY_BIND" (getEnv "OPENCLAW_GATEWAY_BIND" "lan")
    setEnv "OPENCLAW_IMAGE" imageName
    setEnv "OPENCLAW_DOCKER_APT_PACKAGES" (getEnv "OPENCLAW_DOCKER_APT_PACKAGES" "")
    setEnv "OPENCLAW_EXTENSIONS" (getEnv "OPENCLAW_EXTENSIONS" "")
    setEnv "OPENCLAW_EXTRA_MOUNTS" extraMounts
    setEnv "OPENCLAW_HOME_VOLUME" homeVolumeName
    setEnv "OPENCLAW_ALLOW_INSECURE_PRIVATE_WS" (getEnv "OPENCLAW_ALLOW_INSECURE_PRIVATE_WS" "")
    setEnv "OPENCLAW_SANDBOX" sandboxEnabled
    setEnv "OPENCLAW_DOCKER_SOCKET" dockerSocketPath
    setEnv "OPENCLAW_TZ" timezone

    // Detect Docker socket GID for sandbox group_add.
    let dockerGid =
        if not (String.IsNullOrEmpty(sandboxEnabled)) && isUnixSocket dockerSocketPath then
            getSocketGid dockerSocketPath
        else
            ""
    setEnv "DOCKER_GID" dockerGid

    if String.IsNullOrEmpty(getEnv "OPENCLAW_GATEWAY_TOKEN" "") then
        let existingConfigToken = readConfigGatewayToken configDirectory
        if not (String.IsNullOrEmpty(existingConfigToken)) then
            setEnv "OPENCLAW_GATEWAY_TOKEN" existingConfigToken
            printfn "Reusing gateway token from %s" (Path.Combine(configDirectory, "openclaw.json"))
        else
            let dotenvPath = Path.Combine(rootDirectory, ".env")
            let dotenvToken = readEnvGatewayToken dotenvPath
            if not (String.IsNullOrEmpty(dotenvToken)) then
                setEnv "OPENCLAW_GATEWAY_TOKEN" dotenvToken
                printfn "Reusing gateway token from %s" dotenvPath
            elif commandExists "openssl" then
                let code, output = runProcess "openssl" [ "rand"; "-hex"; "32" ] true false []
                if code <> 0 then raise (SetupFailure code)
                setEnv "OPENCLAW_GATEWAY_TOKEN" output
            else
                let token = Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(32)).ToLowerInvariant()
                setEnv "OPENCLAW_GATEWAY_TOKEN" token

    let gatewayToken = getEnv "OPENCLAW_GATEWAY_TOKEN" ""

    let mutable composeFiles = [ composeFile ]
    let mutable composeArgs = [ "-f"; composeFile ]

    let validMounts =
        if String.IsNullOrEmpty(extraMounts) then
            []
        else
            extraMounts.Split(',')
            |> Array.map (fun mount -> mount.Trim())
            |> Array.filter (String.IsNullOrEmpty >> not)
            |> Array.toList

    let writeExtraCompose (homeVolume: string) (mounts: string list) =
        let lines = ResizeArray<string>()
        lines.Add("services:")
        lines.Add("  openclaw-gateway:")
        lines.Add("    volumes:")

        let mutable gatewayHomeMount = ""
        let mutable gatewayConfigMount = ""
        let mutable gatewayWorkspaceMount = ""

        if not (String.IsNullOrEmpty(homeVolume)) then
            gatewayHomeMount <- homeVolume + ":/home/node"
            gatewayConfigMount <- configDirectory + ":/home/node/.openclaw"
            gatewayWorkspaceMount <- workspaceDirectory + ":/home/node/.openclaw/workspace"
            validateMountSpec gatewayHomeMount
            validateMountSpec gatewayConfigMount
            validateMountSpec gatewayWorkspaceMount
            lines.Add("      - " + gatewayHomeMount)
            lines.Add("      - " + gatewayConfigMount)
            lines.Add("      - " + gatewayWorkspaceMount)

        for mount in mounts do
            validateMountSpec mount
            lines.Add("      - " + mount)

        lines.Add("  openclaw-cli:")
        lines.Add("    volumes:")

        if not (String.IsNullOrEmpty(homeVolume)) then
            lines.Add("      - " + gatewayHomeMount)
            lines.Add("      - " + gatewayConfigMount)
            lines.Add("      - " + gatewayWorkspaceMount)

        for mount in mounts do
            validateMountSpec mount
            lines.Add("      - " + mount)

        if not (String.IsNullOrEmpty(homeVolume)) && not (homeVolume.Contains("/")) then
            validateNamedVolume homeVolume
            lines.Add("volumes:")
            lines.Add("  " + homeVolume + ":")

        File.WriteAllText(extraComposeFile, String.Join("\n", lines) + "\n")

    // When sandbox is requested, ensure Docker CLI build arg is set for local builds.
    // Docker socket mount is deferred until sandbox prerequisites are verified.
    if not (String.IsNullOrEmpty(sandboxEnabled)) && String.IsNullOrEmpty(getEnv "OPENCLAW_INSTALL_DOCKER_CLI" "") then
        setEnv "OPENCLAW_INSTALL_DOCKER_CLI" "1"

    if not (String.IsNullOrEmpty(homeVolumeName)) || validMounts.Length > 0 then
        writeExtraCompose homeVolumeName validMounts
        composeFiles <- composeFiles @ [ extraComposeFile ]
        composeArgs <- composeFiles |> List.collect (fun file -> [ "-f"; file ])

    // Keep a base compose arg set without sandbox overlay so rollback paths can
    // force a known-safe gateway service definition (no docker.sock mount).
    let baseComposeArgs = composeArgs
    let composeHint = "docker compose" + (composeFiles |> List.map (fun file -> " -f " + file) |> String.concat "")

    let envFile = Path.Combine(rootDirectory, ".env")
    let upsertEnv (file: string) (keys: string list) =
        let lines = ResizeArray<string>()
        let seen = System.Collections.Generic.HashSet<string>(StringComparer.Ordinal)

        if File.Exists(file) then
            for line in File.ReadAllLines(file) do
                let separator = line.IndexOf('=')
                let key = if separator < 0 then line else line.Substring(0, separator)
                if keys |> List.contains key then
                    let value = getEnv key ""
                    lines.Add(key + "=" + value)
                    seen.Add(key) |> ignore
                else
                    lines.Add(line)

        for key in keys do
            if not (seen.Contains(key)) then
                lines.Add(key + "=" + getEnv key "")

        let temporaryFile = Path.GetTempFileName()
        File.WriteAllText(temporaryFile, String.Join("\n", lines) + "\n")
        File.Move(temporaryFile, file, true)

    upsertEnv envFile
        [ "OPENCLAW_CONFIG_DIR"
          "OPENCLAW_WORKSPACE_DIR"
          "OPENCLAW_GATEWAY_PORT"
          "OPENCLAW_BRIDGE_PORT"
          "OPENCLAW_GATEWAY_BIND"
          "OPENCLAW_GATEWAY_TOKEN"
          "OPENCLAW_IMAGE"
          "OPENCLAW_EXTRA_MOUNTS"
          "OPENCLAW_HOME_VOLUME"
          "OPENCLAW_DOCKER_APT_PACKAGES"
          "OPENCLAW_EXTENSIONS"
          "OPENCLAW_SANDBOX"
          "OPENCLAW_DOCKER_SOCKET"
          "DOCKER_GID"
          "OPENCLAW_INSTALL_DOCKER_CLI"
          "OPENCLAW_ALLOW_INSECURE_PRIVATE_WS"
          "OPENCLAW_TZ" ]

    if imageName = "openclaw:local" then
        printfn "==> Building Docker image: %s" imageName
        runDockerBuild
            [ "--build-arg"; "OPENCLAW_DOCKER_APT_PACKAGES=" + getEnv "OPENCLAW_DOCKER_APT_PACKAGES" ""
              "--build-arg"; "OPENCLAW_EXTENSIONS=" + getEnv "OPENCLAW_EXTENSIONS" ""
              "--build-arg"; "OPENCLAW_INSTALL_DOCKER_CLI=" + getEnv "OPENCLAW_INSTALL_DOCKER_CLI" ""
              "-t"; imageName
              "-f"; Path.Combine(rootDirectory, "Dockerfile")
              rootDirectory ]
    else
        printfn "==> Pulling Docker image: %s" imageName
        let code, _ = runProcess "docker" [ "pull"; imageName ] false false []
        if code <> 0 then
            eprintfn "ERROR: Failed to pull image %s. Please check the image name and your access permissions." imageName
            raise (SetupFailure 1)

    // Ensure bind-mounted data directories are writable by the container's `node`
    // user (uid 1000). Host-created dirs inherit the host user's uid which may
    // differ, causing EACCES when the container tries to mkdir/write.
    // Running a brief root container to chown is the portable Docker idiom --
    // it works regardless of the host uid and doesn't require host-side root.
    printfn ""
    printfn "==> Fixing data-directory permissions"
    // Use -xdev to restrict chown to the config-dir mount only — without it,
    // the recursive chown would cross into the workspace bind mount and rewrite
    // ownership of all user project files on Linux hosts.
    // After fixing the config dir, only the OpenClaw metadata subdirectory
    // (.openclaw/) inside the workspace gets chowned, not the user's project files.
    let runPrestartGateway arguments =
        runChecked "docker" (["compose"] @ composeArgs @ ["run"; "--rm"; "--no-deps"] @ arguments)

    let runPrestartCli arguments =
        // During setup, avoid the shared-network openclaw-cli service because it
        // requires the gateway container's network namespace to already exist. That
        // creates a circular dependency for config writes that are needed before the
        // gateway can start cleanly.
        runPrestartGateway
            (["--entrypoint"; "node"; "openclaw-gateway"; "dist/index.js"] @ arguments)

    runPrestartGateway
        [ "--user"; "root"
          "--entrypoint"; "sh"
          "openclaw-gateway"
          "-c"
          "find /home/node/.openclaw -xdev -exec chown node:node {} +; \
   [ -d /home/node/.openclaw/workspace/.openclaw ] && chown -R node:node /home/node/.openclaw/workspace/.openclaw || true" ]

    printfn ""
    printfn "==> Onboarding (interactive)"
    printfn "Docker setup pins Gateway mode to local."
    printfn "Gateway runtime bind comes from OPENCLAW_GATEWAY_BIND (default: lan)."
    printfn "Current runtime bind: %s" (getEnv "OPENCLAW_GATEWAY_BIND" "")
    printfn "Gateway token: %s" gatewayToken
    printfn "Tailscale exposure: Off (use host-level tailnet/Tailscale setup separately)."
    printfn "Install Gateway daemon: No (managed by Docker Compose)"
    printfn ""
    runPrestartCli [ "onboard"; "--mode"; "local"; "--no-install-daemon" ]

    let runRuntimeCli (scope: string) (depsMode: string) (arguments: string list) =
        let selectedComposeArgs =
            match scope with
            | "current" -> composeArgs
            | "base" -> baseComposeArgs
            | _ -> fail ("Unknown runtime CLI compose scope: " + scope)

        let runArgs =
            match depsMode with
            | "with-deps" -> [ "run"; "--rm" ]
            | "no-deps" -> [ "run"; "--rm"; "--no-deps" ]
            | _ -> fail ("Unknown runtime CLI deps mode: " + depsMode)

        runChecked "docker" (["compose"] @ selectedComposeArgs @ runArgs @ ["openclaw-cli"] @ arguments)

    let runPrestartCliCapture arguments =
        let code, output =
            runProcess "docker"
                (["compose"] @ composeArgs @ ["run"; "--rm"; "--no-deps"; "--entrypoint"; "node"; "openclaw-gateway"; "dist/index.js"] @ arguments)
                true true []
        if code = 0 then output else ""

    let syncGatewayConfig () =
        let gatewayBind = getEnv "OPENCLAW_GATEWAY_BIND" ""
        let gatewayPort = getEnv "OPENCLAW_GATEWAY_PORT" ""
        let mutable allowedOriginJson = ""
        let mutable currentAllowedOrigins = ""

        if gatewayBind <> "loopback" then
            allowedOriginJson <-
                sprintf "[\"http://localhost:%s\",\"http://127.0.0.1:%s\"]" gatewayPort gatewayPort
            currentAllowedOrigins <-
                runPrestartCliCapture [ "config"; "get"; "gateway.controlUi.allowedOrigins" ]
                |> fun value -> value.Replace("\r", "")

        let mutable batchJson =
            sprintf "[{\"path\":\"gateway.mode\",\"value\":\"local\"},{\"path\":\"gateway.bind\",\"value\":%s}"
                (jsonString gatewayBind)

        if allowedOriginJson <> "" then
            if currentAllowedOrigins <> "" && currentAllowedOrigins <> "null" && currentAllowedOrigins <> "[]" then
                printfn "Control UI allowlist already configured; leaving gateway.controlUi.allowedOrigins unchanged."
            else
                batchJson <-
                    batchJson
                    + ",{\"path\":\"gateway.controlUi.allowedOrigins\",\"value\":"
                    + allowedOriginJson
                    + "}"

        batchJson <- batchJson + "]"
        runPrestartCli [ "config"; "set"; "--batch-json"; batchJson ]

        printfn "Pinned gateway.mode=local and gateway.bind=%s for Docker setup." gatewayBind
        if allowedOriginJson <> ""
           && (currentAllowedOrigins = "" || currentAllowedOrigins = "null" || currentAllowedOrigins = "[]") then
            printfn "Set gateway.controlUi.allowedOrigins to %s for non-loopback bind." allowedOriginJson

    printfn ""
    printfn "==> Docker gateway defaults"
    syncGatewayConfig ()

    printfn ""
    printfn "==> Provider setup (optional)"
    printfn "WhatsApp (QR):"
    printfn "  %s run --rm openclaw-cli channels login" composeHint
    printfn "Telegram (bot token):"
    printfn "  %s run --rm openclaw-cli channels add --channel telegram --token <token>" composeHint
    printfn "Discord (bot token):"
    printfn "  %s run --rm openclaw-cli channels add --channel discord --token <token>" composeHint
    printfn "Docs: https://docs.openclaw.ai/channels"

    printfn ""
    printfn "==> Starting gateway"
    runChecked "docker" (["compose"] @ composeArgs @ ["up"; "-d"; "openclaw-gateway"])

    // --- Sandbox setup (opt-in via OPENCLAW_SANDBOX=1) ---
    if not (String.IsNullOrEmpty(sandboxEnabled)) then
        printfn ""
        printfn "==> Sandbox setup"

        // Build sandbox image if Dockerfile.sandbox exists.
        let sandboxDockerfile = Path.Combine(rootDirectory, "Dockerfile.sandbox")
        if File.Exists(sandboxDockerfile) then
            printfn "Building sandbox image: openclaw-sandbox:bookworm-slim"
            runDockerBuild
                [ "-t"; "openclaw-sandbox:bookworm-slim"
                  "-f"; sandboxDockerfile
                  rootDirectory ]
        else
            eprintfn "WARNING: Dockerfile.sandbox not found in %s" rootDirectory
            eprintfn "  Sandbox config will be applied but no sandbox image will be built."
            eprintfn "  Agent exec may fail if the configured sandbox image does not exist."

        // Defense-in-depth: verify Docker CLI in the running image before enabling
        // sandbox. This avoids claiming sandbox is enabled when the image cannot
        // launch sandbox containers.
        let dockerCliCode, _ =
            runProcess "docker"
                (["compose"] @ composeArgs @ ["run"; "--rm"; "--entrypoint"; "docker"; "openclaw-gateway"; "--version"])
                false true []
        if dockerCliCode <> 0 then
            eprintfn "WARNING: Docker CLI not found inside the container image."
            eprintfn "  Sandbox requires Docker CLI. Rebuild with --build-arg OPENCLAW_INSTALL_DOCKER_CLI=1"
            eprintfn "  or use a local build (OPENCLAW_IMAGE=openclaw:local). Skipping sandbox setup."
            sandboxEnabled <- ""

    let mutable sandboxComposeFile = ""

    // Apply sandbox config only if prerequisites are met.
    if not (String.IsNullOrEmpty(sandboxEnabled)) then
        // Mount Docker socket via a dedicated compose overlay. This overlay is
        // created only after sandbox prerequisites pass, so the socket is never
        // exposed when sandbox cannot actually run.
        if isUnixSocket dockerSocketPath then
            sandboxComposeFile <- Path.Combine(rootDirectory, "docker-compose.sandbox.yml")
            let lines =
                ResizeArray<string>(
                    [ "services:"
                      "  openclaw-gateway:"
                      "    volumes:"
                      "      - " + dockerSocketPath + ":/var/run/docker.sock" ])
            if not (String.IsNullOrEmpty(dockerGid)) then
                lines.Add("    group_add:")
                lines.Add("      - \"" + dockerGid + "\"")
            File.WriteAllText(sandboxComposeFile, String.Join("\n", lines) + "\n")
            composeArgs <- composeArgs @ [ "-f"; sandboxComposeFile ]
            printfn "==> Sandbox: added Docker socket mount"
        else
            eprintfn "WARNING: OPENCLAW_SANDBOX enabled but Docker socket not found at %s." dockerSocketPath
            eprintfn "  Sandbox requires Docker socket access. Skipping sandbox setup."
            sandboxEnabled <- ""

    if not (String.IsNullOrEmpty(sandboxEnabled)) then
        let mutable sandboxConfigOk = true
        let sandboxSettings =
            [ "agents.defaults.sandbox.mode", "non-main"
              "agents.defaults.sandbox.scope", "agent"
              "agents.defaults.sandbox.workspaceAccess", "none" ]

        for path, value in sandboxSettings do
            try
                runRuntimeCli "current" "no-deps" [ "config"; "set"; path; value ]
            with _ ->
                eprintfn "WARNING: Failed to set %s" path
                sandboxConfigOk <- false

        if sandboxConfigOk then
            printfn "Sandbox enabled: mode=non-main, scope=agent, workspaceAccess=none"
            printfn "Docs: https://docs.openclaw.ai/gateway/sandboxing"
            // Restart gateway with sandbox compose overlay to pick up socket mount + config.
            runChecked "docker" (["compose"] @ composeArgs @ ["up"; "-d"; "openclaw-gateway"])
        else
            eprintfn "WARNING: Sandbox config was partially applied. Check errors above."
            eprintfn "  Skipping gateway restart to avoid exposing Docker socket without a full sandbox policy."
            try
                runRuntimeCli "base" "no-deps"
                    [ "config"; "set"; "agents.defaults.sandbox.mode"; "off" ]
                printfn "Sandbox mode rolled back to off due to partial sandbox config failure."
            with _ ->
                eprintfn "WARNING: Failed to roll back agents.defaults.sandbox.mode to off"
            if sandboxComposeFile <> "" && File.Exists(sandboxComposeFile) then
                File.Delete(sandboxComposeFile)
            // Ensure gateway service definition is reset without sandbox overlay mount.
            runChecked "docker"
                (["compose"] @ baseComposeArgs @ ["up"; "-d"; "--force-recreate"; "openclaw-gateway"])
    else
        // Keep reruns deterministic: if sandbox is not active for this run, reset
        // persisted sandbox mode so future execs do not require docker.sock by stale
        // config alone.
        try
            runRuntimeCli "current" "with-deps"
                [ "config"; "set"; "agents.defaults.sandbox.mode"; "off" ]
        with _ ->
            eprintfn "WARNING: Failed to reset agents.defaults.sandbox.mode to off"
        let existingSandboxCompose = Path.Combine(rootDirectory, "docker-compose.sandbox.yml")
        if File.Exists(existingSandboxCompose) then
            File.Delete(existingSandboxCompose)

    printfn ""
    printfn "Gateway running with host port mapping."
    printfn "Access from tailnet devices via the host's tailnet IP."
    printfn "Config: %s" configDirectory
    printfn "Workspace: %s" workspaceDirectory
    printfn "Token: %s" gatewayToken
    printfn ""
    printfn "Commands:"
    printfn "  %s logs -f openclaw-gateway" composeHint
    printfn "  %s exec openclaw-gateway node dist/index.js health --token \"%s\"" composeHint gatewayToken

try
    main ()
    0
with
| SetupFailure code -> code
| ex ->
    eprintfn "ERROR: %s" ex.Message
    1
|> Environment.Exit
