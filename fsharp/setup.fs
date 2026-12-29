// abstraction-provenance: {"artifact_sha256": "fb7db89db838f2f24141b0b5e1ea1a5df6dcde1d41d95aa27d047261a14c5997", "source_sha256": "53a6908a18055c2a46b63b5da3ddbf4ea5f6b1867c1482c1dcc8903c3ab7b89a", "target_language": "fsharp"}
// setup.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/podman/setup.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text
open System.Text.Json
open System.Text.Json.Nodes
open System.Diagnostics
open System.Security.Cryptography
open System.Text.RegularExpressions

let fail (message: string) : 'T =
    Console.Error.WriteLine(message)
    Environment.Exit(1)
    Unchecked.defaultof<'T>

let runCapture (command: string) (arguments: string list) =
    let startInfo = ProcessStartInfo(command)
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo
    try
        if not (process.Start()) then fail ("Unable to start command: " + command)
        let stdout = process.StandardOutput.ReadToEndAsync()
        let stderr = process.StandardError.ReadToEndAsync()
        process.WaitForExit()
        process.ExitCode, stdout.Result, stderr.Result
    with ex ->
        fail (sprintf "Unable to run command %s: %s" command ex.Message)

let findCommand (name: string) =
    let path = Environment.GetEnvironmentVariable("PATH") |> Option.ofObj |> Option.defaultValue ""
    path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
    |> Array.exists (fun directory ->
        let candidate = Path.Combine(directory, name)
        File.Exists(candidate))

let requireCommand (name: string) =
    if not (findCommand name) then
        fail ("Missing dependency: " + name)

let runInherited (command: string) (arguments: string list) =
    let startInfo = ProcessStartInfo(command)
    startInfo.UseShellExecute <- false
    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo
    try
        if not (process.Start()) then fail ("Unable to start command: " + command)
        process.WaitForExit()
        if process.ExitCode <> 0 then Environment.Exit(process.ExitCode)
    with ex ->
        fail (sprintf "Unable to run command %s: %s" command ex.Message)

let getEnv name fallback =
    Environment.GetEnvironmentVariable(name) |> Option.ofObj |> Option.defaultValue fallback

let isRoot =
    let code, output, _ = runCapture "id" [ "-u" ]
    code = 0 && output.Trim() = "0"

let validateSingleLineValue label value =
    if value.Contains('\n') || value.Contains('\r') then
        fail (sprintf "Invalid %s: control characters are not allowed." label)

let validateAbsolutePath label value =
    validateSingleLineValue label value
    if not (value.StartsWith("/", StringComparison.Ordinal)) then
        fail (sprintf "Invalid %s: expected an absolute path." label)
    if value.Contains("//", StringComparison.Ordinal) then
        fail (sprintf "Invalid %s: repeated slashes are not allowed." label)
    let segments = value.Split('/')
    if segments |> Array.exists (fun segment -> segment = "." || segment = "..") then
        fail (sprintf "Invalid %s: dot path segments are not allowed." label)

let validateMountSourcePath label value =
    validateAbsolutePath label value
    if value.Contains(':') then
        fail (sprintf "Invalid %s: ':' is not allowed in Podman bind-mount source paths." label)

let validateContainerName value =
    validateSingleLineValue "container name" value
    if not (Regex.IsMatch(value, "^[A-Za-z0-9][A-Za-z0-9_.-]*$", RegexOptions.CultureInvariant)) then
        fail ("Invalid container name: " + value)

let validateImageName value =
    validateSingleLineValue "image name" value
    let transportPrefixes =
        [ "oci-archive:"; "docker-archive:"; "dir:"; "oci:"
          "containers-storage:"; "docker-daemon:"; "archive:" ]
    if transportPrefixes |> List.exists value.StartsWith then
        fail ("Invalid image name: transport prefixes are not allowed: " + value)
    if not (Regex.IsMatch(value, "^[A-Za-z0-9][A-Za-z0-9._/:@-]*$", RegexOptions.CultureInvariant)) then
        fail ("Invalid image name: " + value)

let isSymlink path =
    try
        (File.GetAttributes(path) &&& FileAttributes.ReparsePoint) <> enum<FileAttributes> 0
    with _ -> false

let ensureSafeExistingDir label directory =
    validateAbsolutePath label directory
    if not (Directory.Exists(directory)) then
        fail (sprintf "Missing %s: %s" label directory)
    if isSymlink directory then
        fail (sprintf "Unsafe %s: symlinks are not allowed (%s)" label directory)

let getStatValue format path =
    let code, output, _ = runCapture "stat" [ "-f"; format; path ]
    if code = 0 then output.Trim()
    else
        let fallbackFormat = if format = "%u" then "%u" else "%a"
        let fallbackCode, fallbackOutput, _ = runCapture "stat" [ "-Lc"; fallbackFormat; path ]
        if fallbackCode <> 0 then fail ("Unable to inspect path: " + path)
        fallbackOutput.Trim()

let ensurePrivateExistingDirOwnedByUser label directory currentUid =
    ensureSafeExistingDir label directory
    let uid = getStatValue "%u" directory
    if uid <> currentUid then
        fail (sprintf "Unsafe %s: not owned by current user (%s)" label directory)
    let mode = getStatValue "%Lp" directory
    let permissions =
        try Convert.ToInt32(mode, 8)
        with _ -> fail (sprintf "Unable to inspect permissions for %s" directory)
    if (permissions &&& 18) <> 0 then
        fail (sprintf "Unsafe %s: group/other writable (%s)" label directory)

let ensureSafeWriteFilePath label file =
    validateAbsolutePath label file
    if File.Exists(file) || Directory.Exists(file) then
        if isSymlink file then
            fail (sprintf "Unsafe %s: symlinks are not allowed (%s)" label file)
        if not (File.Exists(file)) then
            fail (sprintf "Unsafe %s: expected a regular file (%s)" label file)
    let parent = Path.GetDirectoryName(file)
    ensureSafeExistingDir (label + " parent directory") parent

let setUnixMode path mode =
    try File.SetUnixFileMode(path, mode)
    with _ -> ()

let createTempFile directory prefix =
    let rec create () =
        let path = Path.Combine(directory, prefix + Guid.NewGuid().ToString("N"))
        try
            use _stream = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None)
            path
        with :? IOException ->
            create ()
    create ()

let writeFileAtomically file mode (contents: string) =
    ensureSafeWriteFilePath "output file" file
    let directory = Path.GetDirectoryName(file)
    let temporary = createTempFile directory ".tmp."
    try
        File.WriteAllText(temporary, contents, UTF8Encoding(false))
        setUnixMode temporary mode
        File.Move(temporary, file, true)
    finally
        if File.Exists(temporary) then File.Delete(temporary)

let validatePort label value =
    if not (Regex.IsMatch(value, "^[0-9]{1,5}$", RegexOptions.CultureInvariant)) then
        fail (sprintf "Invalid %s: must be numeric." label)
    let number = Int32.Parse(value, Globalization.CultureInfo.InvariantCulture)
    if number < 1 || number > 65535 then
        fail (sprintf "Invalid %s: out of range." label)

let resolveUserHome user =
    let mutable home = ""
    if findCommand "getent" then
        let code, output, _ = runCapture "getent" [ "passwd"; user ]
        if code = 0 then
            let fields = output.TrimEnd('\n').Split(':')
            if fields.Length > 5 then home <- fields.[5]

    if String.IsNullOrEmpty(home) && File.Exists("/etc/passwd") then
        try
            home <-
                File.ReadLines("/etc/passwd")
                |> Seq.tryPick (fun line ->
                    let fields = line.Split(':')
                    if fields.Length > 5 && fields.[0] = user then Some fields.[5] else None)
                |> Option.defaultValue ""
        with _ -> ()

    if String.IsNullOrEmpty(home) then "/home/" + user else home

let generateTokenHex32 () =
    RandomNumberGenerator.GetBytes(32)
    |> Convert.ToHexString
    |> fun value -> value.ToLowerInvariant()

let seedLocalControlUiOrigins file port =
    ensureSafeWriteFilePath "config file" file
    if not (findCommand "python3") then
        Console.Error.WriteLine(sprintf "Warning: python3 not found; unable to seed gateway.controlUi.allowedOrigins in %s." file)
    else
        let directory = Path.GetDirectoryName(file)
        let temporary = createTempFile directory ".config.tmp."
        try
            let mutable shouldWrite = false
            try
                let text = File.ReadAllText(file, Encoding.UTF8)
                let root = JsonNode.Parse(text)
                if isNull root then
                    fail (sprintf "%s: expected top-level object" file)

                let rootObject =
                    match root with
                    | :? JsonObject as value -> value
                    | _ -> fail (sprintf "%s: expected top-level object" file)

                let gateway =
                    if rootObject.ContainsKey("gateway") then
                        match rootObject.["gateway"] with
                        | :? JsonObject as value -> value
                        | _ -> fail (sprintf "%s: expected gateway object" file)
                    else
                        let value = JsonObject()
                        rootObject.["gateway"] <- value
                        value

                if not (gateway.ContainsKey("mode")) then
                    gateway.["mode"] <- JsonValue.Create("local")

                let controlUi =
                    if gateway.ContainsKey("controlUi") then
                        match gateway.["controlUi"] with
                        | :? JsonObject as value -> value
                        | _ -> fail (sprintf "%s: expected gateway.controlUi object" file)
                    else
                        let value = JsonObject()
                        gateway.["controlUi"] <- value
                        value

                let allowed =
                    if controlUi.ContainsKey("allowedOrigins") then
                        match controlUi.["allowedOrigins"] with
                        | :? JsonArray as value -> value
                        | _ -> JsonArray()
                    else
                        JsonArray()

                let cleaned = JsonArray()
                for origin in allowed do
                    match origin with
                    | :? JsonValue as value ->
                        match value.TryGetValue<string>() with
                        | true, originText ->
                            let normalized = originText.Trim()
                            if normalized <> "" then
                                let isManagedLocalhost =
                                    if normalized.StartsWith("http://", StringComparison.Ordinal) then
                                        let hostPort = normalized.Substring("http://".Length)
                                        let host = hostPort.Split(':').[0]
                                        host = "127.0.0.1" || host = "localhost"
                                    else false
                                if not isManagedLocalhost then
                                    cleaned.Add(JsonValue.Create(normalized))
                        | _ -> ()
                    | _ -> ()

                cleaned.Add(JsonValue.Create(sprintf "http://127.0.0.1:%s" port))
                cleaned.Add(JsonValue.Create(sprintf "http://localhost:%s" port))
                controlUi.["allowedOrigins"] <- cleaned

                let options = JsonSerializerOptions(WriteIndented = true)
                let serialized = rootObject.ToJsonString(options) + "\n"
                File.WriteAllText(temporary, serialized, UTF8Encoding(false))
                shouldWrite <- true
            with
            | :? JsonException as ex ->
                Console.Error.WriteLine(
                    sprintf "Warning: unable to seed gateway.controlUi.allowedOrigins in %s: existing config is not strict JSON (%s). Leaving file unchanged."
                        file ex.Message)
            if shouldWrite then
                setUnixMode temporary (UnixFileMode.UserRead ||| UnixFileMode.UserWrite)
                File.Move(temporary, file, true)
        finally
            if File.Exists(temporary) then File.Delete(temporary)

let upsertEnvVar file key value =
    ensureSafeWriteFilePath "env file" file
    let directory = Path.GetDirectoryName(file)
    let temporary = createTempFile directory ".env.tmp."
    try
        let lines =
            if File.Exists(file) then
                File.ReadAllLines(file, Encoding.UTF8) |> Array.toList
            else []
        let prefix = key + "="
        let mutable found = false
        let output =
            [ for line in lines do
                  if line.StartsWith(prefix, StringComparison.Ordinal) then
                      found <- true
                      yield prefix + value
                  else
                      yield line
              if not found then yield prefix + value ]
        File.WriteAllText(temporary, String.Join("\n", output) + "\n", UTF8Encoding(false))
        File.Move(temporary, file, true)
        setUnixMode file (UnixFileMode.UserRead ||| UnixFileMode.UserWrite)
    finally
        if File.Exists(temporary) then File.Delete(temporary)

let repoPath =
    match Environment.GetEnvironmentVariable("OPENCLAW_REPO_PATH") with
    | null | "" ->
        Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, "..", ".."))
    | value -> value

let runScriptSource = Path.Combine(repoPath, "scripts", "run-openclaw-podman.sh")
let quadletTemplate = Path.Combine(repoPath, "scripts", "podman", "openclaw.container.in")

let currentUser =
    let code, output, _ = runCapture "id" [ "-un" ]
    if code <> 0 then fail "Unable to determine current user."
    output.Trim()

let currentUid =
    let code, output, _ = runCapture "id" [ "-u" ]
    if code <> 0 then fail "Unable to determine current user ID."
    output.Trim()

let mutable openclawHome = getEnv "HOME" ""
let mutable configDirectory = getEnv "OPENCLAW_CONFIG_DIR" ""
let mutable workspaceDirectory = getEnv "OPENCLAW_WORKSPACE_DIR" ""
let imageName = getEnv "OPENCLAW_PODMAN_IMAGE" (getEnv "OPENCLAW_IMAGE" "openclaw:local")
let containerName = getEnv "OPENCLAW_PODMAN_CONTAINER" "openclaw"
let platformCode, platformOutput, _ = runCapture "uname" [ "-s" ]
let platformName = if platformCode = 0 then platformOutput.Trim() else "unknown"
let hostGatewayPort = getEnv "OPENCLAW_PODMAN_GATEWAY_HOST_PORT" (getEnv "OPENCLAW_GATEWAY_PORT" "18789")
let quadletGatewayPort = "18789"

let mutable installQuadlet = false
for argument in fsi.CommandLineArgs |> Array.skip 1 do
    match argument with
    | "--quadlet" -> installQuadlet <- true
    | "--container" -> installQuadlet <- false
    | _ -> ()

match Environment.GetEnvironmentVariable("OPENCLAW_PODMAN_QUADLET") with
| null | "" -> ()
| value ->
    match value.ToLowerInvariant() with
    | "1" | "yes" | "true" -> installQuadlet <- true
    | "0" | "no" | "false" -> installQuadlet <- false
    | _ -> ()

if installQuadlet && platformName <> "Linux" then
    fail "--quadlet is only supported on Linux with systemd user services."

let seedGatewayPort = if installQuadlet then quadletGatewayPort else hostGatewayPort

requireCommand "podman"
if isRoot then
    Console.Error.WriteLine("Run scripts/podman/setup.sh as your normal user so Podman stays rootless.")
    Environment.Exit(1)

if imageName = "openclaw:local" && not (File.Exists(Path.Combine(repoPath, "Dockerfile"))) then
    fail (sprintf "Dockerfile not found at %s. Set OPENCLAW_REPO_PATH to the repo root." repoPath)
if not (File.Exists(runScriptSource)) then
    fail ("Launch script not found at " + runScriptSource)

if String.IsNullOrEmpty(openclawHome) then
    openclawHome <- resolveUserHome currentUser
if String.IsNullOrEmpty(openclawHome) then
    fail (sprintf "Unable to resolve HOME for user %s." currentUser)
if String.IsNullOrEmpty(configDirectory) then
    configDirectory <- Path.Combine(openclawHome, ".openclaw")
if String.IsNullOrEmpty(workspaceDirectory) then
    workspaceDirectory <- Path.Combine(configDirectory, "workspace")

validateAbsolutePath "home directory" openclawHome
validateMountSourcePath "config directory" configDirectory
validateMountSourcePath "workspace directory" workspaceDirectory
validateContainerName containerName
validateImageName imageName
validatePort "gateway host port" hostGatewayPort
validatePort "seed gateway port" seedGatewayPort

Directory.CreateDirectory(configDirectory) |> ignore
Directory.CreateDirectory(workspaceDirectory) |> ignore
setUnixMode configDirectory (UnixFileMode.UserRead ||| UnixFileMode.UserWrite ||| UnixFileMode.UserExecute)
setUnixMode workspaceDirectory (UnixFileMode.UserRead ||| UnixFileMode.UserWrite ||| UnixFileMode.UserExecute)
ensurePrivateExistingDirOwnedByUser "config directory" configDirectory currentUid
ensurePrivateExistingDirOwnedByUser "workspace directory" workspaceDirectory currentUid

let buildArguments = ResizeArray<string>()
buildArguments.Add("build")
buildArguments.Add("-t")
buildArguments.Add(imageName)
buildArguments.Add("-f")
buildArguments.Add(Path.Combine(repoPath, "Dockerfile"))

let aptPackages = getEnv "OPENCLAW_DOCKER_APT_PACKAGES" ""
if aptPackages <> "" then
    buildArguments.Add("--build-arg")
    buildArguments.Add("OPENCLAW_DOCKER_APT_PACKAGES=" + aptPackages)

let extensions = getEnv "OPENCLAW_EXTENSIONS" ""
if extensions <> "" then
    buildArguments.Add("--build-arg")
    buildArguments.Add("OPENCLAW_EXTENSIONS=" + extensions)

buildArguments.Add(repoPath)

if imageName = "openclaw:local" then
    Console.WriteLine(sprintf "Building image %s ..." imageName)
    runInherited "podman" (List.ofSeq buildArguments)
else
    let existsCode, _, _ = runCapture "podman" [ "image"; "exists"; imageName ]
    if existsCode = 0 then
        Console.WriteLine(sprintf "Using existing image %s" imageName)
    else
        Console.WriteLine(sprintf "Pulling image %s ..." imageName)
        runInherited "podman" [ "pull"; imageName ]

let envFile = Path.Combine(configDirectory, ".env")
if not (File.Exists(envFile)) then
    let token = generateTokenHex32 ()
    writeFileAtomically envFile (UnixFileMode.UserRead ||| UnixFileMode.UserWrite) ("OPENCLAW_GATEWAY_TOKEN=" + token + "\n")
    Console.WriteLine(sprintf "Generated OPENCLAW_GATEWAY_TOKEN and wrote it to %s" envFile)

upsertEnvVar envFile "OPENCLAW_PODMAN_CONTAINER" containerName
upsertEnvVar envFile "OPENCLAW_PODMAN_IMAGE" imageName

let configJson = Path.Combine(configDirectory, "openclaw.json")
if not (File.Exists(configJson)) then
    let initialConfig =
        sprintf """{
  "gateway": {
    "mode": "local",
        "controlUi": {
          "allowedOrigins": [
        "http://127.0.0.1:%s",
        "http://localhost:%s"
      ]
    }
  }
}
""" seedGatewayPort seedGatewayPort
    writeFileAtomically configJson (UnixFileMode.UserRead ||| UnixFileMode.UserWrite) initialConfig
    Console.WriteLine(sprintf "Wrote minimal config to %s" configJson)

seedLocalControlUiOrigins configJson seedGatewayPort

if installQuadlet then
    let quadletDirectory = Path.Combine(openclawHome, ".config", "containers", "systemd")
    let quadletDestination = Path.Combine(quadletDirectory, "openclaw.container")
    Console.WriteLine(sprintf "Installing Quadlet to %s ..." quadletDestination)
    Directory.CreateDirectory(quadletDirectory) |> ignore
    ensureSafeExistingDir "quadlet directory" quadletDirectory

    let template = File.ReadAllText(quadletTemplate, Encoding.UTF8)
    let rendered =
        template
            .Replace("{{OPENCLAW_HOME}}", openclawHome)
            .Replace("{{OPENCLAW_CONFIG_DIR}}", configDirectory)
            .Replace("{{OPENCLAW_WORKSPACE_DIR}}", workspaceDirectory)
            .Replace("{{IMAGE_NAME}}", imageName)
            .Replace("{{CONTAINER_NAME}}", containerName)
    writeFileAtomically quadletDestination (UnixFileMode.UserRead ||| UnixFileMode.UserWrite ||| UnixFileMode.GroupRead ||| UnixFileMode.OtherRead) rendered

    if findCommand "systemctl" then
        Console.WriteLine("Reloading and starting user service...")
        let reloadCode, _, _ = runCapture "systemctl" [ "--user"; "daemon-reload" ]
        let startCode, _, _ =
            if reloadCode = 0 then runCapture "systemctl" [ "--user"; "start"; "openclaw.service" ]
            else reloadCode, "", ""
        if reloadCode = 0 && startCode = 0 then
            Console.WriteLine("Quadlet installed and service started.")
        else
            Console.Error.WriteLine("Quadlet installed, but automatic start failed.")
            Console.Error.WriteLine("Try: systemctl --user daemon-reload && systemctl --user start openclaw.service")
            if findCommand "loginctl" then
                Console.Error.WriteLine(sprintf "For boot persistence on headless hosts, you may also need: sudo loginctl enable-linger %s" currentUser)
    else
        Console.Error.WriteLine("systemctl not found; Quadlet installed but not started.")
else
    Console.WriteLine("Container setup complete.")

Console.WriteLine()
Console.WriteLine("Next:")
Console.WriteLine("  ./scripts/run-openclaw-podman.sh launch")
Console.WriteLine("  ./scripts/run-openclaw-podman.sh launch setup")
Console.WriteLine(sprintf "  openclaw --container %s dashboard --no-open" containerName)
