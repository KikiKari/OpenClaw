// abstraction-provenance: {"artifact_sha256": "e865f463461777b3b64b6ca3011999b3d9ac4891525f44a1d5d50e9c3eb957bb", "source_sha256": "92e4e42c094acdc50020eef437d7e6411d917a345927787d9c87ff5e7e69ae45", "target_language": "fsharp"}
// install.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/install.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Diagnostics
open System.Text.RegularExpressions
open System.Security.Cryptography

let env name fallback =
    match Environment.GetEnvironmentVariable name with
    | null -> fallback
    | value -> value

let mutable pathValue = env "PATH" ""
let mutable gum = ""
let mutable gumStatus = "skipped"
let mutable gumReason = ""
let mutable stageCurrent = 0
let stageTotal = 3
let mutable npmLogLevel = env "OPENCLAW_NPM_LOGLEVEL" "error"
let mutable npmSilent = true
let mutable verbose = env "OPENCLAW_VERBOSE" "0" = "1"
let mutable noOnboard = env "OPENCLAW_NO_ONBOARD" "0" = "1"
let mutable noPrompt = env "OPENCLAW_NO_PROMPT" "0" = "1"
let mutable dryRun = env "OPENCLAW_DRY_RUN" "0" = "1"
let mutable verifyInstall = env "OPENCLAW_VERIFY_INSTALL" "0" = "1"
let mutable installMethod = env "OPENCLAW_INSTALL_METHOD" ""
let mutable openClawVersion = env "OPENCLAW_VERSION" "latest"
let mutable useBeta = env "OPENCLAW_BETA" "0" = "1"
let mutable gitDir = env "OPENCLAW_GIT_DIR" (Path.Combine(env "HOME" "", "openclaw"))
let mutable gitUpdate = env "OPENCLAW_GIT_UPDATE" "1" = "1"
let mutable osName = "unknown"
let mutable openClawBin = ""
let mutable lastNpmInstallCommand = ""
let mutable exitCode = 0

let color code text =
    if Environment.GetEnvironmentVariable("NO_COLOR") <> null then text
    else sprintf "\u001b[%sm%s\u001b[0m" code text

let runWithEnv (extraEnv: (string * string) list) (file: string) (args: string list) =
    try
        let psi = ProcessStartInfo()
        psi.FileName <- file
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        for arg in args do psi.ArgumentList.Add arg
        for key, value in extraEnv do psi.Environment[key] <- value
        use p = new Process()
        p.StartInfo <- psi
        if not (p.Start()) then 127, "", "Could not start " + file
        else
            let stdout = p.StandardOutput.ReadToEnd()
            let stderr = p.StandardError.ReadToEnd()
            p.WaitForExit()
            p.ExitCode, stdout, stderr
    with ex -> 127, "", ex.Message

let run file args = runWithEnv [] file args

let commandExists name =
    let finder = if OperatingSystem.IsWindows() then "where" else "which"
    let code, output, _ = run finder [ name ]
    code = 0 && not (String.IsNullOrWhiteSpace output)

let firstExisting names = names |> List.tryFind commandExists

let uiInfo text =
    if gum <> "" then
        let _ = run gum [ "log"; "--level"; "info"; text ]
        ()
    else printfn "%s %s" (color "38;2;90;100;128" "·") text

let uiWarn text =
    if gum <> "" then
        let _ = run gum [ "log"; "--level"; "warn"; text ]
        ()
    else printfn "%s %s" (color "38;2;255;176;32" "!") text

let uiSuccess text =
    if gum <> "" then
        let _, mark, _ = run gum [ "style"; "--foreground"; "#00e5cc"; "--bold"; "✓" ]
        printfn "%s %s" (mark.Trim()) text
    else printfn "%s %s" (color "38;2;0;229;204" "✓") text

let uiError text =
    if gum <> "" then
        let _ = run gum [ "log"; "--level"; "error"; text ]
        ()
    else eprintfn "%s %s" (color "38;2;230;57;70" "✗") text

let uiSection text =
    if gum <> "" then
        let _, output, _ = run gum [ "style"; "--bold"; "--foreground"; "#ff4d4d"; "--padding"; "1 0"; text ]
        printfn "%s" (output.TrimEnd())
    else
        printfn ""
        printfn "%s" (color "1;38;2;255;77;77" text)

let uiStage text =
    stageCurrent <- stageCurrent + 1
    uiSection (sprintf "[%d/%d] %s" stageCurrent stageTotal text)

let uiKv key value =
    if gum <> "" then
        printfn "%s  %s" key value
    else printfn "%s %s" (color "38;2;90;100;128" (key + ":")) value

let uiPanel text = printfn "%s" text

let tempFiles = ResizeArray<string>()
let makeTempFile () =
    let file = Path.GetTempFileName()
    tempFiles.Add file
    file

let cleanup () =
    for file in tempFiles do
        try
            if Directory.Exists file then Directory.Delete(file, true)
            elif File.Exists file then File.Delete file
        with _ -> ()

let isRoot () =
    try
        let code, output, _ = run "id" [ "-u" ]
        code = 0 && output.Trim() = "0"
    with _ -> false

let isNonInteractive () =
    noPrompt || env "NO_PROMPT" "0" = "1" ||
    Console.IsInputRedirected || Console.IsOutputRedirected

let gumIsTty () =
    Environment.GetEnvironmentVariable("NO_COLOR") = null &&
    env "TERM" "dumb" <> "dumb" &&
    (not Console.IsOutputRedirected || not Console.IsErrorRedirected)

let downloadFile url output =
    match firstExisting [ "curl"; "wget" ] with
    | Some "curl" ->
        let code, _, err =
            run "curl" [ "-fsSL"; "--proto"; "=https"; "--tlsv1.2"; "--retry"; "3"; "--retry-delay"; "1"; "--retry-connrefused"; "-o"; output; url ]
        if code <> 0 then failwith (if err = "" then "Download failed: " + url else err)
    | Some "wget" ->
        let code, _, err =
            run "wget" [ "-q"; "--https-only"; "--secure-protocol=TLSv1_2"; "--tries=3"; "--timeout=20"; "-O"; output; url ]
        if code <> 0 then failwith (if err = "" then "Download failed: " + url else err)
    | _ -> failwith "Missing downloader (curl or wget required)"

let runQuiet title file args =
    let code, output, err = run file args
    if code <> 0 then
        uiError (title + " failed — re-run with --verbose for details")
        if verbose then
            if output <> "" then eprintf "%s" output
            if err <> "" then eprintf "%s" err
    code = 0

let requireSudo () =
    if osName = "linux" && not (isRoot ()) && not (commandExists "sudo") then
        uiError "sudo is required for system installs on Linux"
        printfn "  Install sudo or re-run as root."
        exit 1
    elif osName = "linux" && not (isRoot ()) then
        let code, _, _ = run "sudo" [ "-n"; "true" ]
        if code <> 0 then
            uiInfo "Administrator privileges required; enter your password"
            let c, _, _ = run "sudo" [ "-v" ]
            if c <> 0 then failwith "sudo authentication failed"

let packageCommand packages =
    let sudoPrefix = if isRoot () then [] else [ "sudo" ]
    match firstExisting [ "apt-get"; "pacman"; "dnf"; "yum"; "apk" ] with
    | Some "apt-get" ->
        let _ = runQuiet "Updating package index" (if isRoot () then "apt-get" else "sudo") (if isRoot () then [ "update"; "-qq" ] else [ "apt-get"; "update"; "-qq" ])
        runQuiet "Installing packages" (if isRoot () then "apt-get" else "sudo") ((if isRoot () then [] else [ "apt-get" ]) @ [ "install"; "-y"; "-qq" ] @ packages)
    | Some "pacman" ->
        runQuiet "Installing packages" (if isRoot () then "pacman" else "sudo") ((if isRoot () then [] else [ "pacman" ]) @ [ "-Sy"; "--noconfirm" ] @ packages)
    | Some "dnf" ->
        runQuiet "Installing packages" (if isRoot () then "dnf" else "sudo") ((if isRoot () then [] else [ "dnf" ]) @ [ "install"; "-y"; "-q" ] @ packages)
    | Some "yum" ->
        runQuiet "Installing packages" (if isRoot () then "yum" else "sudo") ((if isRoot () then [] else [ "yum" ]) @ [ "install"; "-y"; "-q" ] @ packages)
    | Some "apk" ->
        runQuiet "Installing packages" (if isRoot () then "apk" else "sudo") ((if isRoot () then [] else [ "apk" ]) @ [ "add"; "--no-cache" ] @ packages)
    | _ ->
        uiWarn "Could not detect package manager for auto-installing build tools"
        false

let detectOs () =
    if OperatingSystem.IsMacOS() then osName <- "macos"
    elif OperatingSystem.IsLinux() || env "WSL_DISTRO_NAME" "" <> "" then osName <- "linux"
    else osName <- "unknown"
    if osName = "unknown" then
        uiError "Unsupported operating system"
        printfn "This installer supports macOS and Linux (including WSL)."
        printfn "For Windows, use: iwr -useb https://openclaw.ai/install.ps1 | iex"
        exit 1
    uiSuccess ("Detected: " + osName)

let getNodeVersion () =
    if not (commandExists "node") then None
    else
        let code, output, _ = run "node" [ "-v" ]
        if code <> 0 then None
        else
            let m = Regex.Match(output.Trim(), @"^v?(\d+)\.(\d+)")
            if m.Success then
                try Some(Int32.Parse m.Groups[1].Value, Int32.Parse m.Groups[2].Value)
                with _ -> None
            else None

let nodeIsSufficient () =
    match getNodeVersion () with
    | Some(major, minor) -> major > 22 || (major = 22 && minor >= 14)
    | None -> false

let nodeVersionText () =
    let code, output, _ = run "node" [ "-v" ]
    if code = 0 then output.Trim() else "missing"

let installBuildTools () =
    requireSudo ()
    packageCommand [ "build-essential"; "python3"; "make"; "g++"; "cmake" ]

let installNode () =
    if osName = "macos" then
        if not (commandExists "brew") then failwith "Homebrew is required to install Node.js"
        uiInfo "Installing Node.js via Homebrew"
        if not (runQuiet "Installing node@24" "brew" [ "install"; "node@24" ]) then failwith "Node.js installation failed"
        let _ = run "brew" [ "link"; "node@24"; "--overwrite"; "--force" ]
        ()
    else
        let _ = installBuildTools ()
        match firstExisting [ "pacman"; "apt-get"; "dnf"; "yum" ] with
        | Some "pacman" ->
            if not (runQuiet "Installing Node.js" (if isRoot () then "pacman" else "sudo")
                        ((if isRoot () then [] else [ "pacman" ]) @ [ "-Sy"; "--noconfirm"; "nodejs"; "npm" ])) then failwith "Node.js installation failed"
        | Some "apt-get" ->
            let script = makeTempFile()
            downloadFile "https://deb.nodesource.com/setup_24.x" script
            let _ = runQuiet "Configuring NodeSource repository" (if isRoot () then "bash" else "sudo") ((if isRoot () then [] else [ "-E"; "bash" ]) @ [ script ])
            if not (runQuiet "Installing Node.js" (if isRoot () then "apt-get" else "sudo") ((if isRoot () then [] else [ "apt-get" ]) @ [ "install"; "-y"; "-qq"; "nodejs" ])) then failwith "Node.js installation failed"
        | Some manager when manager = "dnf" || manager = "yum" ->
            let script = makeTempFile()
            downloadFile "https://rpm.nodesource.com/setup_24.x" script
            let _ = runQuiet "Configuring NodeSource repository" (if isRoot () then "bash" else "sudo") ((if isRoot () then [] else [ "bash" ]) @ [ script ])
            if not (runQuiet "Installing Node.js" (if isRoot () then manager else "sudo") ((if isRoot () then [] else [ manager ]) @ [ "install"; "-y"; "-q"; "nodejs" ])) then failwith "Node.js installation failed"
        | _ -> failwith "Could not detect package manager; install Node.js 24 manually"
    if not (nodeIsSufficient ()) then failwith ("Active Node.js must be v22.14+; found " + nodeVersionText())
    uiSuccess "Node.js installed"

let checkGit () =
    if commandExists "git" then
        uiSuccess "Git already installed"
        true
    else false

let installGit () =
    if osName = "macos" then
        if not (runQuiet "Installing Git" "brew" [ "install"; "git" ]) then failwith "Git installation failed"
    else
        requireSudo ()
        if not (packageCommand [ "git" ]) then failwith "Git installation failed"
    uiSuccess "Git installed"

let npmGlobalBin () =
    let code, prefix, _ = run "npm" [ "prefix"; "-g" ]
    let p = if code = 0 then prefix.Trim() else ""
    if p.StartsWith "/" then Path.Combine(p, "bin") else ""

let resolveOpenClawBin () =
    let bin = npmGlobalBin()
    let candidate = Path.Combine(bin, "openclaw")
    if File.Exists candidate then candidate
    elif File.Exists (candidate + ".cmd") then candidate + ".cmd"
    else ""

let npmInstall spec =
    let args = [ "--loglevel"; npmLogLevel ] @ (if npmSilent then [ "--silent" ] else []) @ [ "--no-fund"; "--no-audit"; "install"; "-g"; spec ]
    lastNpmInstallCommand <- "npm " + String.Join(" ", args)
    let code, output, err = runWithEnv [ "SHARP_IGNORE_GLOBAL_LIBVIPS", env "SHARP_IGNORE_GLOBAL_LIBVIPS" "1" ] "npm" args
    if code = 0 then
        uiSuccess "OpenClaw npm package installed"
        true
    else
        uiWarn ("npm install failed for " + spec)
        printfn "  Command: %s" lastNpmInstallCommand
        if output <> "" then eprintf "%s" output
        if err <> "" then eprintf "%s" err
        false

let installOpenClawNpm spec =
    if npmInstall spec then true
    else
        let log = output // placeholder
        false

let resolvePackageSpec value =
    if value.Equals("main", StringComparison.OrdinalIgnoreCase) then "github:openclaw/openclaw#main"
    elif value.Contains("://") || value.Contains("#") ||
         Regex.IsMatch(value, @"^(file|github|git\+ssh|git\+https|git\+http|git\+file|npm):") then value
    elif value = "latest" then "openclaw@latest"
    else "openclaw@" + value

let installOpenClaw () =
    if useBeta then
        let code, output, _ = run "npm" [ "view"; "openclaw"; "dist-tags.beta" ]
        if code = 0 && output.Trim() <> "" && output.Trim() <> "undefined" then
            openClawVersion <- output.Trim()
            uiInfo ("Beta tag detected (" + openClawVersion + ")")
        else
            openClawVersion <- "latest"
            uiInfo "No beta tag found; using latest"
    if String.IsNullOrWhiteSpace openClawVersion then openClawVersion <- "latest"
    let spec = resolvePackageSpec openClawVersion
    let mutable ok = npmInstall spec
    if not ok then
        uiWarn "npm install failed; retrying"
        ok <- npmInstall spec
    if not ok && openClawVersion = "latest" then
        uiWarn "npm install openclaw@latest failed; retrying openclaw@next"
        ok <- npmInstall "openclaw@next"
    if not ok then failwith "OpenClaw npm installation failed"
    uiSuccess "OpenClaw installed"

let ensureLocalBin () =
    let target = Path.Combine(env "HOME" "", ".local", "bin")
    Directory.CreateDirectory target |> ignore
    let parts = pathValue.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
    if not (parts |> Array.contains target) then pathValue <- target + string Path.PathSeparator + pathValue
    Environment.SetEnvironmentVariable("PATH", pathValue)

let installOpenClawFromGit repoDir =
    let repoUrl = "https://github.com/openclaw/openclaw.git"
    if Directory.Exists(Path.Combine(repoDir, ".git")) then uiInfo ("Installing OpenClaw from git checkout: " + repoDir)
    else uiInfo ("Installing OpenClaw from GitHub (" + repoUrl + ")")
    if not (checkGit()) then installGit()

    let mutable pnpmArgs =
        if commandExists "pnpm" then [ "pnpm" ]
        elif commandExists "corepack" then [ "corepack"; "pnpm" ]
        else []
    if pnpmArgs.IsEmpty then
        if commandExists "corepack" then
            let _ = run "corepack" [ "enable" ]
            let _ = run "corepack" [ "prepare"; "pnpm@10"; "--activate" ]
            pnpmArgs <- [ "corepack"; "pnpm" ]
        else
            if not (runQuiet "Installing pnpm" "npm" [ "install"; "-g"; "pnpm@10" ]) then failwith "pnpm installation failed"
            pnpmArgs <- [ "pnpm" ]

    if not (Directory.Exists repoDir) then
        let parent = Path.GetDirectoryName(Path.GetFullPath repoDir)
        if parent <> "" then Directory.CreateDirectory parent |> ignore
        if not (runQuiet "Cloning OpenClaw" "git" [ "clone"; repoUrl; repoDir ]) then failwith "Git clone failed"

    if gitUpdate && Directory.Exists(Path.Combine(repoDir, ".git")) then
        let code, status, _ = run "git" [ "-C"; repoDir; "status"; "--porcelain" ]
        if code = 0 && status.Trim() = "" then
            let _ = runQuiet "Updating repository" "git" [ "-C"; repoDir; "pull"; "--rebase" ]
            ()
        else uiInfo "Repo has local changes; skipping git pull"

    let runPnpm title command =
        runQuiet title pnpmArgs.Head (pnpmArgs.Tail @ [ "-C"; repoDir; command ])
    let _ = runPnpm "Installing dependencies" "install"
    let uiBuilt = runPnpm "Building UI" "ui:build"
    if not uiBuilt then uiWarn "UI build failed; continuing (CLI may still work)"
    if not (runPnpm "Building OpenClaw" "build") then failwith "OpenClaw build failed"

    ensureLocalBin()
    let wrapper = Path.Combine(env "HOME" "", ".local", "bin", "openclaw")
    let entry = Path.Combine(repoDir, "dist", "entry.js")
    File.WriteAllText(wrapper, sprintf "#!/usr/bin/env bash\nset -euo pipefail\nexec node \"%s\" \"$@\"\n" entry)
    let _, _, _ = run "chmod" [ "+x"; wrapper ]
    uiSuccess ("OpenClaw wrapper installed to " + wrapper)
    uiInfo "This checkout uses pnpm — run pnpm install (or corepack pnpm install) for deps"

let helpText = """OpenClaw installer (macOS + Linux)

Usage:
  install [options]

Options:
  --install-method, --method npm|git   Install via npm (default) or from a git checkout
  --npm                               Shortcut for --install-method npm
  --git, --github                     Shortcut for --install-method git
  --version <version|dist-tag|spec>    npm install target (default: latest; use "main" for GitHub main)
  --beta                               Use beta if available, else latest
  --git-dir, --dir <path>             Checkout directory (default: ~/openclaw)
  --no-git-update                      Skip git pull for existing checkout
  --no-onboard                          Skip onboarding (non-interactive)
  --no-prompt                           Disable prompts (required in CI/automation)
  --verify                              Run a post-install smoke verify
  --dry-run                             Print what would happen (no changes)
  --verbose                             Print debug output (npm verbose)
  --help, -h                            Show this help
"""

let parseArgs (args: string array) =
    let mutable i = 0
    while i < args.Length do
        let arg = args[i]
        let next () =
            if i + 1 < args.Length then args[i + 1] else ""
        match arg with
        | "--no-onboard" -> noOnboard <- true
        | "--onboard" -> noOnboard <- false
        | "--dry-run" -> dryRun <- true
        | "--verbose" -> verbose <- true
        | "--verify" -> verifyInstall <- true
        | "--no-prompt" -> noPrompt <- true
        | "--install-method" | "--method" -> installMethod <- next(); i <- i + 1
        | "--version" -> openClawVersion <- next(); i <- i + 1
        | "--beta" -> useBeta <- true
        | "--npm" -> installMethod <- "npm"
        | "--git" | "--github" -> installMethod <- "git"
        | "--git-dir" | "--dir" -> gitDir <- next(); i <- i + 1
        | "--no-git-update" -> gitUpdate <- false
        | _ -> ()
        i <- i + 1

let showPlan () =
    uiSection "Install plan"
    uiKv "OS" osName
    uiKv "Install method" installMethod
    uiKv "Requested version" openClawVersion
    if useBeta then uiKv "Beta channel" "enabled"
    if installMethod = "git" then
        uiKv "Git directory" gitDir
        uiKv "Git update" (if gitUpdate then "1" else "0")
    if dryRun then uiKv "Dry run" "yes"
    if noOnboard then uiKv "Onboarding" "skipped"

let main args =
    parseArgs args
    if verbose then
        if npmLogLevel = "error" then npmLogLevel <- "notice"
        npmSilent <- false
    if args |> Array.exists (fun x -> x = "--help" || x = "-h") then
        printfn "%s" helpText
        0
    else
        try
            if not (isNonInteractive()) && gumIsTty() && commandExists "gum" then
                gum <- "gum"
                gumStatus <- "found"
                gumReason <- "already installed"
            elif not (isNonInteractive()) && gumIsTty() then
                gumReason <- "gum not installed"
            else gumReason <- "non-interactive shell (auto-disabled)"

            detectOs()
            if gumStatus = "found" then uiSuccess "gum available (already installed)"
            showPlan()

            if installMethod = "" then installMethod <- "npm"
            if installMethod <> "npm" && installMethod <> "git" then
                uiError ("invalid --install-method: " + installMethod)
                printfn "Use: --install-method npm|git"
                2
            elif dryRun then
                uiSuccess "Dry run complete (no changes made)"
                0
            else
                let upgrading = resolveOpenClawBin() <> ""
                uiStage "Preparing environment"

                if osName = "macos" && not (commandExists "brew") then
                    uiInfo "Homebrew not found, installing"
                    let temp = makeTempFile()
                    downloadFile "https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh" temp
                    let code, output, err = run "bash" [ temp ]
                    if code <> 0 then failwith (output + err)

                if not (nodeIsSufficient()) then
                    uiInfo ("Installing Node.js (active version: " + nodeVersionText() + ")")
                    installNode()
                if not (nodeIsSufficient()) then failwith "Active Node.js must be v22.14 or newer"

                uiStage "Installing OpenClaw"
                if installMethod = "git" then
                    let repoDir = if Directory.Exists(Path.Combine(Environment.CurrentDirectory, "package.json")) then Environment.CurrentDirectory else gitDir
                    installOpenClawFromGit repoDir
                else
                    if not (checkGit()) then installGit()
                    installOpenClaw()
                uiStage "Finalizing setup"

                openClawBin <- resolveOpenClawBin()
                if openClawBin = "" then uiWarn "Installed, but openclaw is not discoverable on PATH in this shell"

                if verifyInstall then
                    uiStage "Verifying installation"
                    if openClawBin = "" then failwith "Install verify failed: openclaw not on PATH yet"
                    let code, _, _ = run openClawBin [ "--version" ]
                    if code <> 0 then failwith "Install verify failed: could not run openclaw --version"
                    uiSuccess "Install verify complete"

                printfn ""
                if openClawBin <> "" then
                    let code, version, _ = run openClawBin [ "--version" ]
                    if code = 0 then uiSuccess ("🦞 OpenClaw installed successfully (" + version.Trim() + ")!")
                    else uiSuccess "🦞 OpenClaw installed successfully!"
                else uiSuccess "🦞 OpenClaw installed successfully!"
                if upgrading then uiInfo "Upgrade complete"

                if noOnboard then uiInfo "Skipping onboard (requested); run openclaw onboard later"
                elif openClawBin <> "" && not (Console.IsInputRedirected) then
                    let code, _, _ = run openClawBin [ "onboard" ]
                    if code <> 0 then uiError "Onboarding failed; run openclaw onboard to retry"
                else uiInfo "No TTY; run openclaw onboard to finish setup"

                printfn ""
                uiPanel "FAQ: https://docs.openclaw.ai/start/faq"
                0
        with ex ->
            uiError ex.Message
            1

[<EntryPoint>]
let entryPoint argv =
    try
        let result = main argv
        cleanup()
        result
    with _ ->
        cleanup()
        1
