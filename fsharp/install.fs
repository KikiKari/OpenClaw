// abstraction-provenance: {"artifact_sha256": "88eb6fdc603b9b2c9a98faeb77b389c4ff83c28d661b07fdf0220176427142df", "source_sha256": "4a2907e2ea521dc1e81ebd6e57ee9ab2269d633101a5fe398c3b55dfc0d99040", "target_language": "fsharp"}
// install.ps1 — portiert nach fsharp
// Quelle: powershell, workspace@local:skills/github-clones/openclaw/scripts/install.ps1
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

// OpenClaw Installer for Windows (F#)
// Usage: dotnet fsi install.fsx

#r "System.Management"

open System
open System.Diagnostics
open System.IO
open System.Security.Principal
open Microsoft.Win32

// Colors
let ACCENT = "\u001b[38;2;255;77;77m"    // coral-bright
let SUCCESS = "\u001b[38;2;0;229;204m"   // cyan-bright
let WARN = "\u001b[38;2;255;176;32m"     // amber
let ERROR = "\u001b[38;2;230;57;70m"     // coral-mid
let MUTED = "\u001b[38;2;90;100;128m"    // text-muted
let NC = "\u001b[0m"                     // No Color

let writeHost (message: string) ?level =
    let level = defaultArg level "info"
    let msg =
        match level with
        | "success" -> $"{SUCCESS}✓{NC} {message}"
        | "warn" -> $"{WARN}!{NC} {message}"
        | "error" -> $"{ERROR}✗{NC} {message}"
        | _ -> $"{MUTED}·{NC} {message}"
    Console.WriteLine(msg)

let writeBanner () =
    writeHost ""
    writeHost $"{ACCENT}  🦞 OpenClaw Installer{NC}" level = "info"
    writeHost $"{MUTED}  All your chats, one OpenClaw.{NC}" level = "info"
    writeHost ""

let getExecutionPolicyStatus () =
    let policy = 
        try
            let psi = ProcessStartInfo("powershell.exe", "-NoProfile -Command \"Get-ExecutionPolicy\"")
                        .WithRedirectStandardOutput(true)
                        .WithUseShellExecute(false)
                        .WithCreateNoWindow(true)
            use proc = Process.Start(psi)
            proc.WaitForExit()
            proc.StandardOutput.ReadToEnd().Trim()
        with _ -> "Unknown"
    if policy = "Restricted" || policy = "AllSigned" then
        { Blocked = true; Policy = policy }
    else
        { Blocked = false; Policy = policy }

type ExecutionPolicyStatus = { Blocked: bool; Policy: string }

let testAdmin () =
    let currentUser = WindowsIdentity.GetCurrent()
    let principal = WindowsPrincipal(currentUser)
    principal.IsInRole(WindowsBuiltInRole.Administrator)

let ensureExecutionPolicy () =
    let status = getExecutionPolicyStatus()
    if status.Blocked then
        writeHost $"PowerShell execution policy is set to: {status.Policy}" level = "warn"
        writeHost "This prevents scripts like npm.ps1 from running." level = "warn"
        writeHost ""
        
        try
            let psi = ProcessStartInfo("powershell.exe", "-NoProfile -Command \"Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process -ErrorAction Stop\"")
                        .WithRedirectStandardOutput(true)
                        .WithRedirectStandardError(true)
                        .WithUseShellExecute(false)
                        .WithCreateNoWindow(true)
            use proc = Process.Start(psi)
            proc.WaitForExit()
            if proc.ExitCode = 0 then
                writeHost "Set execution policy to RemoteSigned for current process" level = "success"
                true
            else
                writeHost "Could not automatically set execution policy" level = "error"
                writeHost ""
                writeHost "To fix this, run:" level = "info"
                writeHost "  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process" level = "info"
                writeHost ""
                writeHost "Or run PowerShell as Administrator and execute:" level = "info"
                writeHost "  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine" level = "info"
                false
        with _ ->
            writeHost "Could not automatically set execution policy" level = "error"
            writeHost ""
            writeHost "To fix this, run:" level = "info"
            writeHost "  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process" level = "info"
            writeHost ""
            writeHost "Or run PowerShell as Administrator and execute:" level = "info"
            writeHost "  Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine" level = "info"
            false
    else
        true

let getCommandOutput (command: string) (args: string) =
    try
        let psi = ProcessStartInfo(command, args)
                    .WithRedirectStandardOutput(true)
                    .WithRedirectStandardError(true)
                    .WithUseShellExecute(false)
                    .WithCreateNoWindow(true)
        use proc = Process.Start(psi)
        proc.WaitForExit()
        if proc.ExitCode = 0 then
            Some(proc.StandardOutput.ReadToEnd().Trim())
        else
            None
    with _ -> None

let getNodeVersion () =
    getCommandOutput "node" "--version"
    |> Option.map (fun v -> v.Replace("v", ""))

let getNpmVersion () =
    getCommandOutput "npm" "--version"

let installNode () =
    writeHost "Node.js not found" level = "info"
    writeHost "Installing Node.js..." level = "info"
    
    let installWithCommand (command: string) (args: string) (successMsg: string) =
        try
            let psi = ProcessStartInfo(command, args)
                        .WithRedirectStandardOutput(true)
                        .WithRedirectStandardError(true)
                        .WithUseShellExecute(false)
                        .WithCreateNoWindow(true)
            use proc = Process.Start(psi)
            proc.WaitForExit()
            if proc.ExitCode = 0 then
                Environment.SetEnvironmentVariable("Path", 
                    Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.Machine) + ";" +
                    Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.User),
                    EnvironmentVariableTarget.User)
                writeHost $"  {successMsg}" level = "success"
                true
            else
                writeHost $"  {command} install failed" level = "warn"
                false
        with _ ->
            writeHost $"  {command} install failed" level = "warn"
            false

    let wingetInstalled = 
        try
            not (String.IsNullOrEmpty(getCommandOutput "winget" "--version |> Out-Null; if ($?) { 'yes' } else { '' }" |> Option.defaultValue ""))
        with _ -> false

    if wingetInstalled then
        writeHost "  Using winget..." level = "info"
        installWithCommand "winget" "install OpenJS.NodeJS.LTS --accept-package-agreements --accept-source-agreements" "Node.js installed via winget"
    else
        let chocoInstalled = 
            try
                not (String.IsNullOrEmpty(getCommandOutput "choco" "--version" |> Option.defaultValue ""))
            with _ -> false

        if chocoInstalled then
            writeHost "  Using chocolatey..." level = "info"
            installWithCommand "choco" "install nodejs-lts -y" "Node.js installed via chocolatey"
        else
            let scoopInstalled = 
                try
                    not (String.IsNullOrEmpty(getCommandOutput "scoop" "--version" |> Option.defaultValue ""))
                with _ -> false

            if scoopInstalled then
                writeHost "  Using scoop..." level = "info"
                installWithCommand "scoop" "install nodejs-lts" "Node.js installed via scoop"
            else
                writeHost "Could not install Node.js automatically" level = "error"
                writeHost "Please install Node.js 22+ manually from: https://nodejs.org" level = "info"
                false

let ensureNode () =
    match getNodeVersion () with
    | Some version ->
        let major = 
            version.Split('.')
            |> Array.tryHead
            |> Option.map int
            |> Option.defaultValue 0
        if major >= 22 then
            writeHost $"Node.js v{version} found" level = "success"
            true
        else
            writeHost $"Node.js v{version} found, but need v22+" level = "warn"
            installNode ()
    | None -> installNode ()

let getGitVersion () =
    getCommandOutput "git" "--version"

let installGit () =
    writeHost "Git not found" level = "info"
    
    let wingetInstalled = 
        try
            not (String.IsNullOrEmpty(getCommandOutput "winget" "--version" |> Option.defaultValue ""))
        with _ -> false

    if wingetInstalled then
        writeHost "  Installing Git via winget..." level = "info"
        try
            let psi = ProcessStartInfo("winget", "install Git.Git --accept-package-agreements --accept-source-agreements")
                        .WithRedirectStandardOutput(true)
                        .WithRedirectStandardError(true)
                        .WithUseShellExecute(false)
                        .WithCreateNoWindow(true)
            use proc = Process.Start(psi)
            proc.WaitForExit()
            if proc.ExitCode = 0 then
                Environment.SetEnvironmentVariable("Path", 
                    Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.Machine) + ";" +
                    Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.User),
                    EnvironmentVariableTarget.User)
                writeHost "  Git installed" level = "success"
                true
            else
                writeHost "  Winget install failed" level = "warn"
                false
        with _ ->
            writeHost "  Winget install failed" level = "warn"
            false
    else
        writeHost "Please install Git for Windows from: https://git-scm.com" level = "error"
        false

let ensureGit () =
    match getGitVersion () with
    | Some version ->
        writeHost $"{version} found" level = "success"
        true
    | None -> installGit ()

let resolvePackageInstallSpec (target: string) =
    let trimmed = target.Trim()
    if String.IsNullOrWhiteSpace(trimmed) then
        "openclaw@latest"
    elif trimmed.ToLowerInvariant() = "main" then
        "github:openclaw/openclaw#main"
    elif trimmed.Contains("://") || trimmed.Contains("#") || 
         trimmed.StartsWith("file:", StringComparison.OrdinalIgnoreCase) ||
         trimmed.StartsWith("github:", StringComparison.OrdinalIgnoreCase) ||
         trimmed.StartsWith("git+ssh:", StringComparison.OrdinalIgnoreCase) ||
         trimmed.StartsWith("git+https:", StringComparison.OrdinalIgnoreCase) ||
         trimmed.StartsWith("git+http:", StringComparison.OrdinalIgnoreCase) ||
         trimmed.StartsWith("git+file:", StringComparison.OrdinalIgnoreCase) ||
         trimmed.StartsWith("npm:", StringComparison.OrdinalIgnoreCase) then
        trimmed
    else
        $"openclaw@{trimmed}"

let installOpenClawNpm (target: string) =
    let installSpec = resolvePackageInstallSpec target
    writeHost $"Installing OpenClaw ({installSpec})..." level = "info"
    
    try
        let psi = ProcessStartInfo("npm", $"install -g {installSpec} --no-fund --no-audit")
                    .WithRedirectStandardOutput(true)
                    .WithRedirectStandardError(true)
                    .WithUseShellExecute(false)
                    .WithCreateNoWindow(true)
        use proc = Process.Start(psi)
        proc.WaitForExit()
        if proc.ExitCode = 0 then
            writeHost "OpenClaw installed" level = "success"
            true
        else
            writeHost $"npm install failed: {proc.StandardError.ReadToEnd()}" level = "error"
            false
    with ex ->
        writeHost $"npm install failed: {ex.Message}" level = "error"
        false

let installOpenClawGit (repoDir: string) (update: bool) =
    writeHost "Installing OpenClaw from git..." level = "info"
    
    if not (Directory.Exists(repoDir)) then
        writeHost "  Cloning repository..." level = "info"
        let psi = ProcessStartInfo("git", $"clone https://github.com/openclaw/openclaw.git {repoDir}")
                    .WithRedirectStandardOutput(true)
                    .WithRedirectStandardError(true)
                    .WithUseShellExecute(false)
                    .WithCreateNoWindow(true)
        use proc = Process.Start(psi)
        proc.WaitForExit()
    elif update then
        writeHost "  Updating repository..." level = "info"
        let psi = ProcessStartInfo("git", $"-C {repoDir} pull --rebase")
                    .WithRedirectStandardOutput(true)
                    .WithRedirectStandardError(true)
                    .WithUseShellExecute(false)
                    .WithCreateNoWindow(true)
        use proc = Process.Start(psi)
        proc.WaitForExit()
    
    // Install pnpm if not present
    if getCommandOutput "pnpm" "--version" |> Option.isNone then
        writeHost "  Installing pnpm..." level = "info"
        let psi = ProcessStartInfo("npm", "install -g pnpm")
                    .WithRedirectStandardOutput(true)
                    .WithRedirectStandardError(true)
                    .WithUseShellExecute(false)
                    .WithCreateNoWindow(true)
        use proc = Process.Start(psi)
        proc.WaitForExit()
    
    // Install dependencies
    writeHost "  Installing dependencies..." level = "info"
    let psi1 = ProcessStartInfo("pnpm", $"install --dir {repoDir}")
                .WithRedirectStandardOutput(true)
                .WithRedirectStandardError(true)
                .WithUseShellExecute(false)
                .WithCreateNoWindow(true)
    use proc1 = Process.Start(psi1)
    proc1.WaitForExit()
    
    // Build
    writeHost "  Building..." level = "info"
    let psi2 = ProcessStartInfo("pnpm", $"--dir {repoDir} build")
                .WithRedirectStandardOutput(true)
                .WithRedirectStandardError(true)
                .WithUseShellExecute(false)
                .WithCreateNoWindow(true)
    use proc2 = Process.Start(psi2)
    proc2.WaitForExit()
    
    // Create wrapper
    let wrapperDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".local", "bin")
    Directory.CreateDirectory(wrapperDir) |> ignore
    
    let wrapperContent = "@echo off\r\nnode \"%~dp0..\\openclaw\\dist\\entry.js\" %*"
    File.WriteAllText(Path.Combine(wrapperDir, "openclaw.cmd"), wrapperContent)
    
    writeHost "OpenClaw installed" level = "success"
    true

let addToPath (path: string) =
    let currentPath = Environment.GetEnvironmentVariable("Path", EnvironmentVariableTarget.User)
    if not (currentPath.Contains(path)) then
        let newPath = $"{currentPath};{path}"
        Environment.SetEnvironmentVariable("Path", newPath, EnvironmentVariableTarget.User)
        writeHost $"Added {path} to user PATH" level = "info"

[<EntryPoint>]
let main argv =
    let installMethod, tag, gitDir, noOnboard, noGitUpdate, dryRun =
        let args = argv |> Array.map (fun s -> s.Trim())
        let mutable installMethod = "npm"
        let mutable tag = "latest"
        let mutable gitDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "openclaw")
        let mutable noOnboard = false
        let mutable noGitUpdate = false
        let mutable dryRun = false
        
        for arg in args do
            match arg.Split('=') with
            | [| "-InstallMethod"; value |] -> installMethod <- value
            | [| "-Tag"; value |] -> tag <- value
            | [| "-GitDir"; value |] -> gitDir <- value
            | [| "-NoOnboard" |] -> noOnboard <- true
            | [| "-NoGitUpdate" |] -> noGitUpdate <- true
            | [| "-DryRun" |] -> dryRun <- true
            | _ -> ()
        
        installMethod, tag, gitDir, noOnboard, noGitUpdate, dryRun
    
    writeBanner()
    
    writeHost "Windows detected" level = "success"
    
    // Check and handle execution policy FIRST, before any npm calls
    if not (ensureExecutionPolicy ()) then
        writeHost ""
        writeHost "Installation cannot continue due to execution policy restrictions" level = "error"
        1
    elif not (ensureNode ()) then
        1
    elif installMethod = "git" then
        if not (ensureGit ()) then
            1
        elif dryRun then
            writeHost $"[DRY RUN] Would install OpenClaw from git to {gitDir}" level = "info"
            0
        else
            if not (installOpenClawGit gitDir (not noGitUpdate)) then
                1
            else
                0
    else
        // npm method
        if not (ensureGit ()) then
            writeHost "Git is required for npm installs. Please install Git and try again." level = "warn"
        
        if dryRun then
            writeHost $"[DRY RUN] Would install OpenClaw via npm ({resolvePackageInstallSpec tag})" level = "info"
        else
            if not (installOpenClawNpm tag) then
                1
            else
                0
        |> fun result ->
            // Try to add npm global bin to PATH
            try
                let npmPrefix = getCommandOutput "npm" "config get prefix" |> Option.defaultValue ""
                if not (String.IsNullOrEmpty(npmPrefix)) then
                    addToPath npmPrefix
            with _ -> ()
            
            if not noOnboard && not dryRun then
                writeHost ""
                writeHost "Run 'openclaw onboard' to complete setup" level = "info"
            
            writeHost ""
            writeHost "🦞 OpenClaw installed successfully!" level = "success"
            result
