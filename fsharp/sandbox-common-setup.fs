// abstraction-provenance: {"artifact_sha256": "36476b50322483484a5ee68958c48205a1077563cd8db05b83be8264f8a814fc", "source_sha256": "b31f1bce542d41c8328b88079d7d58fa9d018f246f3f05fa532df8fe4ef6e153", "target_language": "fsharp"}
// sandbox-common-setup.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-common-setup.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics

let getEnvOrDefault name defaultValue =
    match Environment.GetEnvironmentVariable(name) with
    | null
    | "" -> defaultValue
    | value -> value

let baseImage = getEnvOrDefault "BASE_IMAGE" "openclaw-sandbox:bookworm-slim"
let targetImage = getEnvOrDefault "TARGET_IMAGE" "openclaw-sandbox-common:bookworm-slim"
let packages =
    getEnvOrDefault
        "PACKAGES"
        "curl wget jq coreutils grep nodejs npm python3 git ca-certificates golang-go rustc cargo unzip pkg-config libasound2-dev build-essential file"
let installPnpm = getEnvOrDefault "INSTALL_PNPM" "1"
let installBun = getEnvOrDefault "INSTALL_BUN" "1"
let bunInstallDir = getEnvOrDefault "BUN_INSTALL_DIR" "/opt/bun"
let installBrew = getEnvOrDefault "INSTALL_BREW" "1"
let brewInstallDir = getEnvOrDefault "BREW_INSTALL_DIR" "/home/linuxbrew/.linuxbrew"
let finalUser = getEnvOrDefault "FINAL_USER" "sandbox"
let useBuildx = getEnvOrDefault "OPENCLAW_DOCKER_BUILD_USE_BUILDX" "0"
let cacheFrom = getEnvOrDefault "OPENCLAW_DOCKER_BUILD_CACHE_FROM" ""
let cacheTo = getEnvOrDefault "OPENCLAW_DOCKER_BUILD_CACHE_TO" ""

let runProcess executable arguments redirectOutput =
    let startInfo = ProcessStartInfo(executable)
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- redirectOutput
    startInfo.RedirectStandardError <- redirectOutput

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        failwithf "Failed to start process: %s" executable

    if redirectOutput then
        let stdout = process.StandardOutput.ReadToEndAsync()
        let stderr = process.StandardError.ReadToEndAsync()
        process.WaitForExit()
        stdout.GetAwaiter().GetResult() |> ignore
        stderr.GetAwaiter().GetResult() |> ignore
    else
        process.WaitForExit()

    process.ExitCode

let inspectExitCode = runProcess "docker" [ "image"; "inspect"; baseImage ] true

if inspectExitCode <> 0 then
    printfn "Base image missing: %s" baseImage
    printfn "Building base image via scripts/sandbox-setup.sh..."
    let setupExitCode = runProcess "scripts/sandbox-setup.sh" [] false
    if setupExitCode <> 0 then
        Environment.Exit(setupExitCode)

printfn "Building %s with: %s" targetImage packages

let buildArguments = ResizeArray<string>()

if useBuildx = "1" then
    buildArguments.AddRange([| "buildx"; "build"; "--load" |])
    if cacheFrom <> "" then
        buildArguments.AddRange([| "--cache-from"; cacheFrom |])
    if cacheTo <> "" then
        buildArguments.AddRange([| "--cache-to"; cacheTo |])
else
    buildArguments.Add("build")

buildArguments.AddRange(
    [|
        "-t"; targetImage
        "-f"; "Dockerfile.sandbox-common"
        "--build-arg"; "BASE_IMAGE=" + baseImage
        "--build-arg"; "PACKAGES=" + packages
        "--build-arg"; "INSTALL_PNPM=" + installPnpm
        "--build-arg"; "INSTALL_BUN=" + installBun
        "--build-arg"; "BUN_INSTALL_DIR=" + bunInstallDir
        "--build-arg"; "INSTALL_BREW=" + installBrew
        "--build-arg"; "BREW_INSTALL_DIR=" + brewInstallDir
        "--build-arg"; "FINAL_USER=" + finalUser
        "."
    |]
)

let buildExitCode = runProcess "docker" (buildArguments |> Seq.toList) false

if buildExitCode <> 0 then
    Environment.Exit(buildExitCode)

printfn
    "Built %s.\nTo use it, set agents.defaults.sandbox.docker.image to \"%s\" and restart.\nIf you want a clean re-create, remove old sandbox containers:\n  docker rm -f $(docker ps -aq --filter label=openclaw.sandbox=1)"
    targetImage
    targetImage
