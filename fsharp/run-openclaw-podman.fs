// abstraction-provenance: {"artifact_sha256": "4aecf6099ba9228e222f83d38111ab6a110c01319a2549bf3e6bb953bcd8b690", "source_sha256": "9b573d1d5f5751c3fe5bb1eb243725ffb174987da9e458632a295c541458b2a0", "target_language": "fsharp"}
// run-openclaw-podman.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/run-openclaw-podman.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text
open System.Text.Json
open System.Text.Json.Nodes
open System.Diagnostics
open System.Security.Cryptography
open System.Collections.Generic

type CommandResult =
    { ExitCode: int
      Stdout: string
      Stderr: string }

let runCommand (command: string) (args: string list) (environment: (string * string) list) (capture: bool) =
    let psi = ProcessStartInfo()
    psi.FileName <- command
    psi.UseShellExecute <- false
    if capture then
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
    for arg in args do
        psi.ArgumentList.Add(arg)
    for key, value in environment do
        psi.Environment[key] <- value
    use proc = new Process()
    proc.StartInfo <- psi
    try
        if not (proc.Start()) then
            { ExitCode = 127; Stdout = ""; Stderr = "Unable to start " + command }
        elif capture then
            let stdoutTask = proc.StandardOutput.ReadToEndAsync()
            let stderrTask = proc.StandardError.ReadToEndAsync()
            proc.WaitForExit()
            { ExitCode = proc.ExitCode
              Stdout = stdoutTask.Result
              Stderr = stderrTask.Result }
        else
            proc.WaitForExit()
            { ExitCode = proc.ExitCode; Stdout = ""; Stderr = "" }
    with
    | :? System.ComponentModel.Win32Exception ->
        { ExitCode = 127; Stdout = ""; Stderr = "Command not found: " + command }

let commandExists (name: string) =
    let path = Environment.GetEnvironmentVariable("PATH")
    if String.IsNullOrEmpty(path) then false
    else
        path.Split(Path.PathSeparator)
        |> Array.exists (fun dir ->
            let candidate = Path.Combine(dir, name)
            File.Exists(candidate))

let fail (message: string) =
    Console.Error.WriteLine(message)
    Environment.Exit(1)
    raise (InvalidOperationException(message))

let failWithCode (message: string) (code: int) =
    Console.Error.WriteLine(message)
    Environment.Exit(code)
    raise (InvalidOperationException(message))

let envOrDefault (key: string) (fallback: string) =
    let value = Environment.GetEnvironmentVariable(key)
    if String.IsNullOrEmpty(value) then fallback else value

let dirname (path: string) =
    let result = Path.GetDirectoryName(path)
    if String.IsNullOrEmpty(result) then "/" else result

let validateSingleLineValue (label: string) (value: string) =
    if value.Contains("\n") || value.Contains("\r") then
        fail ("Invalid " + label + ": control characters are not allowed.")

let validateAbsolutePath (label: string) (value: string) =
    validateSingleLineValue label value
    if not (value.StartsWith("/", StringComparison.Ordinal)) then
        fail ("Invalid " + label + ": expected an absolute path.")
    if value.Contains("//") then
        fail ("Invalid " + label + ": repeated slashes are not allowed.")
    let segments = value.Split('/')
    if segments |> Array.exists (fun segment -> segment = "." || segment = "..") then
        fail ("Invalid " + label + ": dot path segments are not allowed.")

let validateMountSourcePath (label: string) (value: string) =
    validateAbsolutePath label value
    if value.Contains(":") then
        fail ("Invalid " + label + ": ':' is not allowed in Podman bind-mount source paths.")

let isSymlink (path: string) =
    try
        (File.GetAttributes(path) &&& FileAttributes.ReparsePoint) <> enum<FileAttributes> 0
    with _ -> false

let ensureSafeExistingRegularFile (label: string) (file: string) =
    validateAbsolutePath label file
    if not (File.Exists(file) || Directory.Exists(file)) then
        fail ("Missing " + label + ": " + file)
    if isSymlink file then
        fail ("Unsafe " + label + ": symlinks are not allowed (" + file + ")")
    if not (File.Exists(file)) || Directory.Exists(file) then
        fail ("Unsafe " + label + ": expected a regular file (" + file + ")")

let ensureSafeExistingDir (label: string) (dir: string) =
    validateAbsolutePath label dir
    if not (Directory.Exists(dir)) then
        fail ("Missing " + label + ": " + dir)
    if isSymlink dir then
        fail ("Unsafe " + label + ": symlinks are not allowed (" + dir + ")")

let statValue (formatMac: string) (formatLinux: string) (path: string) =
    let first = runCommand "stat" [ "-f"; formatMac; path ] [] true
    if first.ExitCode = 0 then first.Stdout.Trim()
    else
        let second = runCommand "stat" [ "-Lc"; formatLinux; path ] [] true
        if second.ExitCode <> 0 then fail ("Unable to stat " + path)
        second.Stdout.Trim()

let currentUid () =
    let result = runCommand "id" [ "-u" ] [] true
    if result.ExitCode <> 0 then fail "Unable to determine current user ID."
    result.Stdout.Trim()

let ensurePrivateExistingDirOwnedByUser (label: string) (dir: string) =
    ensureSafeExistingDir label dir
    let uid = statValue "%u" "%u" dir
    if uid <> currentUid() then
        fail ("Unsafe " + label + ": not owned by current user (" + dir + ")")
    let modeText = statValue "%Lp" "%a" dir
    let mutable mode = 0
    if not (Int32.TryParse(modeText, &mode)) || (mode &&& 0o022) <> 0 then
        fail ("Unsafe " + label + ": group/other writable (" + dir + ")")

let ensurePrivateExistingRegularFileOwnedByUser (label: string) (file: string) =
    ensureSafeExistingRegularFile label file
    let uid = statValue "%u" "%u" file
    if uid <> currentUid() then
        fail ("Unsafe " + label + ": not owned by current user (" + file + ")")
    let modeText = statValue "%Lp" "%a" file
    let mutable mode = 0
    if not (Int32.TryParse(modeText, &mode)) || (mode &&& 0o077) <> 0 then
        fail ("Unsafe " + label + ": expected owner-only permissions (" + file + ")")

let ensureSafeWriteFilePath (label: string) (file: string) =
    validateAbsolutePath label file
    if File.Exists(file) || Directory.Exists(file) then
        if isSymlink file then
            fail ("Unsafe " + label + ": symlinks are not allowed (" + file + ")")
        if not (File.Exists(file)) || Directory.Exists(file) then
            fail ("Unsafe " + label + ": expected a regular file (" + file + ")")
    ensureSafeExistingDir (label + " parent directory") (dirname file)

let setMode (path: string) (mode: int) =
    try File.SetUnixFileMode(path, enum<UnixFileMode> mode)
    with _ -> ()

let createTempFile (dir: string) (prefix: string) =
    let mutable created = ""
    let mutable doneCreating = false
    while not doneCreating do
        let name = prefix + Guid.NewGuid().ToString("N").Substring(0, 6)
        let candidate = Path.Combine(dir, name)
        try
            use _stream = new FileStream(candidate, FileMode.CreateNew, FileAccess.Write, FileShare.None)
            created <- candidate
            doneCreating <- true
        with :? IOException -> ()
    created

let writeFileAtomically (file: string) (mode: int) (content: string) =
    ensureSafeWriteFilePath "output file" file
    let dir = dirname file
    let temp = createTempFile dir ".tmp."
    try
        File.WriteAllText(temp, content, UTF8Encoding(false))
        setMode temp mode
        if File.Exists(file) then File.Delete(file)
        File.Move(temp, file)
    finally
        if File.Exists(temp) then File.Delete(temp)

let allowedEnvKeys =
    set [ "OPENCLAW_GATEWAY_TOKEN"
          "OPENCLAW_PODMAN_CONTAINER"
          "OPENCLAW_PODMAN_IMAGE"
          "OPENCLAW_IMAGE"
          "OPENCLAW_PODMAN_PULL"
          "OPENCLAW_PODMAN_GATEWAY_HOST_PORT"
          "OPENCLAW_GATEWAY_PORT"
          "OPENCLAW_PODMAN_BRIDGE_HOST_PORT"
          "OPENCLAW_BRIDGE_PORT"
          "OPENCLAW_GATEWAY_BIND"
          "OPENCLAW_PODMAN_USERNS"
          "OPENCLAW_BIND_MOUNT_OPTIONS"
          "OPENCLAW_PODMAN_PUBLISH_HOST" ]

let loadPodmanEnvFile (file: string) =
    ensurePrivateExistingRegularFileOwnedByUser "Podman env file" file
    let dir = dirname file
    ensurePrivateExistingDirOwnedByUser "Podman env directory" dir
    for line in File.ReadAllLines(file) do
        let trimmed = line.TrimStart()
        if trimmed <> "" && not (trimmed.StartsWith("#", StringComparison.Ordinal)) then
            let eq = line.IndexOf('=')
            if eq >= 0 then
                let key = line.Substring(0, eq).Trim()
                let mutable value = line.Substring(eq + 1)
                let validKey =
                    key.Length > 0
                    && (Char.IsLetter(key[0]) || key[0] = '_')
                    && key |> Seq.forall (fun c -> Char.IsLetterOrDigit(c) || c = '_')
                if validKey && allowedEnvKeys.Contains(key) then
                    if value.Length >= 2
                       && ((value[0] = '"' && value[value.Length - 1] = '"')
                           || (value[0] = '\'' && value[value.Length - 1] = '\'')) then
                        value <- value.Substring(1, value.Length - 2)
                    Environment.SetEnvironmentVariable(key, value)

let validatePort (label: string) (value: string) =
    if value.Length < 1 || value.Length > 5 || value |> Seq.exists (fun c -> c < '0' || c > '9') then
        fail ("Invalid " + label + ": must be numeric.")
    let mutable numeric = 0
    if not (Int32.TryParse(value, &numeric)) || numeric < 1 || numeric > 65535 then
        fail ("Invalid " + label + ": out of range.")

let resolveUserHome (user: string) =
    let mutable home = ""
    if commandExists "getent" then
        let result = runCommand "getent" [ "passwd"; user ] [] true
        if result.ExitCode = 0 then
            let fields = result.Stdout.TrimEnd('\n').Split(':')
            if fields.Length > 5 then home <- fields[5]
    if String.IsNullOrEmpty(home) && File.Exists("/etc/passwd") then
        for line in File.ReadAllLines("/etc/passwd") do
            let fields = line.Split(':')
            if fields.Length > 5 && fields[0] = user then home <- fields[5]
    if String.IsNullOrEmpty(home) then "/home/" + user else home

let tryOpenclawConfigGet (configDir: string) (key: string) (json: bool) =
    if not (commandExists "openclaw") then ""
    else
        let args =
            [ "config"; "get"; key ]
            @ (if json then [ "--json" ] else [])
        let result =
            runCommand "openclaw" args
                [ "OPENCLAW_CONTAINER", ""; "OPENCLAW_CONFIG_DIR", configDir ]
                true
        if result.ExitCode = 0 then result.Stdout.TrimEnd('\n') else ""

let runOpenclawConfigSet (configDir: string) (key: string) (value: string) =
    let result =
        runCommand "openclaw" [ "config"; "set"; key; value; "--strict-json" ]
            [ "OPENCLAW_CONTAINER", ""; "OPENCLAW_CONFIG_DIR", configDir ]
            true
    if result.ExitCode <> 0 then
        if result.Stderr <> "" then Console.Error.Write(result.Stderr)
        failWithCode "Unable to update OpenClaw configuration." result.ExitCode

let desiredOrigins (port: string) =
    [ "http://127.0.0.1:" + port
      "http://localhost:" + port ]

let parseOrigins (raw: string) =
    try
        let node = JsonNode.Parse(raw)
        match node with
        | :? JsonArray as array ->
            array
            |> Seq.choose (fun item ->
                try
                    if isNull item then None
                    else Some(item.GetValue<string>())
                with _ -> None)
            |> Seq.toList
        | _ -> []
    with _ -> []

let cleanOrigins (origins: string list) =
    let seen = HashSet<string>(StringComparer.Ordinal)
    origins
    |> List.choose (fun origin ->
        let normalized = origin.Trim()
        if normalized = "" || not (seen.Add(normalized)) then None
        else Some normalized)

let syncLocalControlUiOriginsViaCli (file: string) (port: string) =
    let configDir = dirname file
    if not (commandExists "openclaw") then
        Console.Error.WriteLine("Warning: openclaw not found; unable to sync gateway.controlUi.allowedOrigins in " + file + ".")
    elif not (commandExists "python3") then
        let json = JsonSerializer.Serialize(desiredOrigins port)
        runOpenclawConfigSet configDir "gateway.controlUi.allowedOrigins" json
    else
        let raw = tryOpenclawConfigGet configDir "gateway.controlUi.allowedOrigins" true
        let merged = cleanOrigins (parseOrigins raw @ desiredOrigins port)
        runOpenclawConfigSet configDir "gateway.controlUi.allowedOrigins" (JsonSerializer.Serialize(merged))

let syncLocalControlUiOrigins (file: string) (port: string) =
    ensureSafeWriteFilePath "config file" file
    if not (commandExists "python3") then
        Console.Error.WriteLine("Warning: python3 not found; unable to sync gateway.controlUi.allowedOrigins in " + file + ".")
    else
        let dir = dirname file
        ensurePrivateExistingDirOwnedByUser "config file directory" dir
        let temp = createTempFile dir ".config.tmp."
        try
            let data =
                try
                    JsonNode.Parse(File.ReadAllText(file))
                with ex ->
                    Console.Error.WriteLine(
                        "Warning: unable to sync gateway.controlUi.allowedOrigins in " + file
                        + ": existing config is not strict JSON (" + ex.Message + "). Leaving file unchanged."
                    )
                    null
            let mutable success = false
            if not (isNull data) then
                try
                    let root = data.AsObject()
                    let mutable gateway = root["gateway"] :?> JsonObject
                    if isNull gateway then
                        gateway <- JsonObject()
                        root["gateway"] <- gateway
                    if isNull gateway["mode"] then gateway["mode"] <- JsonValue.Create("local")
                    let mutable controlUi = gateway["controlUi"] :?> JsonObject
                    if isNull controlUi then
                        controlUi <- JsonObject()
                        gateway["controlUi"] <- controlUi
                    let existing =
                        match controlUi["allowedOrigins"] with
                        | :? JsonArray as array ->
                            array
                            |> Seq.choose (fun item ->
                                try
                                    if isNull item then None
                                    else Some(item.GetValue<string>())
                                with _ -> None)
                            |> Seq.toList
                        | _ -> []
                    let origins = cleanOrigins (existing @ desiredOrigins port)
                    let resultArray = JsonArray()
                    for origin in origins do resultArray.Add(JsonValue.Create(origin))
                    controlUi["allowedOrigins"] <- resultArray
                    let options = JsonSerializerOptions(WriteIndented = true)
                    File.WriteAllText(temp, root.ToJsonString(options) + "\n", UTF8Encoding(false))
                    success <- true
                with ex ->
                    Console.Error.WriteLine(file + ": " + ex.Message)
            if not success then
                if File.Exists(temp) then File.Delete(temp)
                syncLocalControlUiOriginsViaCli file port
            elif File.Exists(temp) && FileInfo(temp).Length > 0L then
                setMode temp 0o600
                if File.Exists(file) then File.Delete(file)
                File.Move(temp, file)
        finally
            if File.Exists(temp) then File.Delete(temp)

let upsertEnvVar (file: string) (key: string) (value: string) =
    ensureSafeWriteFilePath "env file" file
    let dir = dirname file
    let temp = createTempFile dir ".env.tmp."
    try
        let lines =
            if File.Exists(file) then File.ReadAllLines(file) |> Array.toList
            else []
        let mutable found = false
        let output =
            lines
            |> List.map (fun line ->
                if line.StartsWith(key + "=", StringComparison.Ordinal) then
                    found <- true
                    key + "=" + value
                else line)
            |> fun existing ->
                if found then existing else existing @ [ key + "=" + value ]
        File.WriteAllText(temp, String.concat "\n" output + "\n", UTF8Encoding(false))
        if File.Exists(file) then File.Delete(file)
        File.Move(temp, file)
        setMode file 0o600
    finally
        if File.Exists(temp) then File.Delete(temp)

let createTokenEnvFile (file: string) (token: string) =
    let dir = dirname file
    ensurePrivateExistingDirOwnedByUser "token env directory" dir
    let temp = createTempFile dir ".token.env."
    setMode temp 0o600
    File.WriteAllText(temp, "OPENCLAW_GATEWAY_TOKEN=" + token + "\n", UTF8Encoding(false))
    temp

let generateToken () =
    let bytes = RandomNumberGenerator.GetBytes(32)
    Convert.ToHexString(bytes).ToLowerInvariant()

let syncGatewayBind (configDir: string) =
    if commandExists "openclaw" then
        let result =
            runCommand "openclaw" [ "config"; "get"; "gateway.bind" ]
                [ "OPENCLAW_CONTAINER", ""; "OPENCLAW_CONFIG_DIR", configDir ]
                true
        if result.ExitCode = 0 then result.Stdout.TrimEnd('\n') else ""
    else ""

let main (argv: string array) =
    let platformResult = runCommand "uname" [ "-s" ] [] true
    let platformName = if platformResult.ExitCode = 0 then platformResult.Stdout.Trim() else "unknown"
    let effectiveUserResult = runCommand "id" [ "-un" ] [] true
    let effectiveUser =
        if effectiveUserResult.ExitCode = 0 then effectiveUserResult.Stdout.Trim()
        else Environment.UserName
    let mutable effectiveHome = Environment.GetEnvironmentVariable("HOME")
    if String.IsNullOrEmpty(effectiveHome) then effectiveHome <- resolveUserHome effectiveUser
    let uid = currentUid()
    if uid = "0" then
        fail "Run run-openclaw-podman.sh as your normal user so Podman stays rootless."

    let mutable args = argv |> Array.toList
    let scriptPath =
        try Path.GetFullPath(Environment.GetCommandLineArgs()[0])
        with _ -> Path.GetFullPath("run-openclaw-podman.sh")
    let repoRoot = Path.GetFullPath(Path.Combine(dirname scriptPath, ".."))

    if args |> List.tryHead = Some "setup-host" then
        args <- List.tail args
        let setupCandidates =
            [ Path.Combine(repoRoot, "scripts", "podman", "setup.sh")
              Path.Combine(repoRoot, "setup-podman.sh") ]
        match setupCandidates |> List.tryFind File.Exists with
        | Some setupScript ->
            let result = runCommand setupScript args [] false
            Environment.Exit(result.ExitCode)
        | None ->
            Console.Error.WriteLine("Podman setup script not found. Run from repo root: ./scripts/podman/setup.sh")
            Environment.Exit(1)

    if args |> List.tryHead = Some "launch" then args <- List.tail args

    if String.IsNullOrEmpty(effectiveHome) then effectiveHome <- "/tmp"
    validateAbsolutePath "effective home" effectiveHome

    let initialConfigDir = envOrDefault "OPENCLAW_CONFIG_DIR" (Path.Combine(effectiveHome, ".openclaw"))
    let initialEnvFile = envOrDefault "OPENCLAW_PODMAN_ENV" (Path.Combine(initialConfigDir, ".env"))
    if File.Exists(initialEnvFile) then loadPodmanEnvFile initialEnvFile

    let configDir = envOrDefault "OPENCLAW_CONFIG_DIR" (Path.Combine(effectiveHome, ".openclaw"))
    let envFile = envOrDefault "OPENCLAW_PODMAN_ENV" (Path.Combine(configDir, ".env"))
    let workspaceDir = envOrDefault "OPENCLAW_WORKSPACE_DIR" (Path.Combine(configDir, "workspace"))
    let containerName = envOrDefault "OPENCLAW_PODMAN_CONTAINER" "openclaw"
    let image = envOrDefault "OPENCLAW_PODMAN_IMAGE" (envOrDefault "OPENCLAW_IMAGE" "openclaw:local")
    let pull = envOrDefault "OPENCLAW_PODMAN_PULL" "never"
    let gatewayPort = envOrDefault "OPENCLAW_PODMAN_GATEWAY_HOST_PORT" (envOrDefault "OPENCLAW_GATEWAY_PORT" "18789")
    let bridgePort = envOrDefault "OPENCLAW_PODMAN_BRIDGE_HOST_PORT" (envOrDefault "OPENCLAW_BRIDGE_PORT" "18790")
    let publishHost = envOrDefault "OPENCLAW_PODMAN_PUBLISH_HOST" "127.0.0.1"

    validateMountSourcePath "config directory" configDir
    validateMountSourcePath "workspace directory" workspaceDir
    validateAbsolutePath "env file path" envFile
    validateSingleLineValue "container name" containerName
    validateSingleLineValue "image name" image
    validateSingleLineValue "publish host" publishHost
    validatePort "gateway host port" gatewayPort
    validatePort "bridge host port" bridgePort

    try Directory.SetCurrentDirectory(effectiveHome)
    with _ ->
        try Directory.SetCurrentDirectory("/tmp") with _ -> ()

    let mutable runSetup = false
    if args |> List.tryHead = Some "setup" || args |> List.tryHead = Some "onboard" then
        runSetup <- true
        args <- List.tail args

    Directory.CreateDirectory(configDir) |> ignore
    Directory.CreateDirectory(workspaceDir) |> ignore
    Directory.CreateDirectory(Path.Combine(configDir, "canvas")) |> ignore
    Directory.CreateDirectory(Path.Combine(configDir, "cron")) |> ignore
    setMode configDir 0o700
    setMode workspaceDir 0o700
    ensurePrivateExistingDirOwnedByUser "config directory" configDir
    ensurePrivateExistingDirOwnedByUser "workspace directory" workspaceDir

    let configGatewayBind = syncGatewayBind configDir
    let gatewayBind = envOrDefault "OPENCLAW_GATEWAY_BIND" (if configGatewayBind = "" then "lan" else configGatewayBind)

    let mutable gatewayToken = Environment.GetEnvironmentVariable("OPENCLAW_GATEWAY_TOKEN")
    if String.IsNullOrEmpty(gatewayToken) then
        gatewayToken <- generateToken()
        Environment.SetEnvironmentVariable("OPENCLAW_GATEWAY_TOKEN", gatewayToken)
        Directory.CreateDirectory(dirname envFile) |> ignore
        ensureSafeExistingDir "env file directory" (dirname envFile)
        upsertEnvVar envFile "OPENCLAW_GATEWAY_TOKEN" gatewayToken
        Console.Error.WriteLine("Generated OPENCLAW_GATEWAY_TOKEN and wrote it to " + envFile + ".")

    let configJson = Path.Combine(configDir, "openclaw.json")
    if not (File.Exists(configJson)) then
        writeFileAtomically configJson 0o600 "{ \"gateway\": { \"mode\": \"local\" } }\n"
        Console.Error.WriteLine("Created " + configJson + " (minimal gateway.mode=local).")
    syncLocalControlUiOrigins configJson gatewayPort

    let podmanUserns = envOrDefault "OPENCLAW_PODMAN_USERNS" "keep-id"
    let usernsArgs =
        match podmanUserns with
        | ""
        | "auto" -> []
        | "keep-id" -> [ "--userns=keep-id" ]
        | "host" -> [ "--userns=host" ]
        | value ->
            failWithCode ("Unsupported OPENCLAW_PODMAN_USERNS=" + value + " (expected: keep-id, auto, host).") 2
            []
    let runUid = currentUid()
    let gidResult = runCommand "id" [ "-g" ] [] true
    if gidResult.ExitCode <> 0 then fail "Unable to determine current group ID."
    let runUserArgs =
        if podmanUserns = "keep-id" then [ "--user"; runUid + ":" + gidResult.Stdout.Trim() ]
        else
            Console.Error.WriteLine("Starting container without --user (OPENCLAW_PODMAN_USERNS=" + podmanUserns + "), mounts may require ownership fixes.")
            []

    let bindMountOptions = Environment.GetEnvironmentVariable("OPENCLAW_BIND_MOUNT_OPTIONS")
    let selinuxMountOptions =
        if String.IsNullOrEmpty(bindMountOptions) then
            if platformName = "Linux" && commandExists "getenforce" then
                let result = runCommand "getenforce" [] [] true
                if result.ExitCode = 0 && (result.Stdout.Trim() = "Enforcing" || result.Stdout.Trim() = "Permissive") then ",Z"
                else ""
            else ""
        else
            let value = bindMountOptions.TrimStart(':')
            if value = "" then "" else "," + value

    let mutable tokenEnvFile = ""
    try
        tokenEnvFile <- createTokenEnvFile envFile gatewayToken
        let baseArgs =
            [ "--pull=" + pull ]
            @ (if runSetup then [ "--rm"; "-it" ] else [ "-d"; "--replace"; "--name"; containerName ])
            @ [ "--init" ]
            @ usernsArgs
            @ runUserArgs
            @ [ "-e"; "HOME=/home/node"
                "-e"; "TERM=xterm-256color" ]
            @ (if runSetup then [ "-e"; "BROWSER=echo" ] else [])
            @ [ "-e"; "NPM_CONFIG_CACHE=/home/node/.openclaw/.npm"
                "-e"; "OPENCLAW_NO_RESPAWN=1"
                "--env-file"; tokenEnvFile
                "-v"; configDir + ":/home/node/.openclaw:rw" + selinuxMountOptions
                "-v"; workspaceDir + ":/home/node/.openclaw/workspace:rw" + selinuxMountOptions ]
        let finalArgs =
            if runSetup then
                [ "run" ] @ baseArgs @ [ image; "node"; "dist/index.js"; "onboard" ] @ args
            else
                [ "run" ] @ baseArgs
                @ [ "-p"; publishHost + ":" + gatewayPort + ":18789"
                    "-p"; publishHost + ":" + bridgePort + ":18790"
                    image; "node"; "dist/index.js"; "gateway"; "--bind"; gatewayBind; "--port"; "18789" ]
        let result =
            runCommand "podman" finalArgs [] (not runSetup)
        if result.ExitCode <> 0 then
            if runSetup && result.Stderr <> "" then Console.Error.Write(result.Stderr)
            Environment.Exit(result.ExitCode)
        if not runSetup then
            Console.WriteLine("Container " + containerName + " started: http://127.0.0.1:" + gatewayPort + "/")
            Console.WriteLine("podman exec -it " + containerName + " openclaw dashboard --no-open")
            Console.WriteLine("podman exec -it " + containerName + " openclaw devices approve --latest  # if pairing required")
            Console.WriteLine("podman logs -f " + containerName)
            if platformName = "Linux" then
                Console.WriteLine("For auto-start/restarts, use: ./scripts/podman/setup.sh --quadlet (Quadlet + systemd user service).")
    finally
        if tokenEnvFile <> "" && File.Exists(tokenEnvFile) then
            try File.Delete(tokenEnvFile) with _ -> ()

[<EntryPoint>]
let main argv =
    try
        main argv
        0
    with
    | :? System.Exception as ex ->
        Console.Error.WriteLine(ex.Message)
        1
