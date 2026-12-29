// abstraction-provenance: {"artifact_sha256": "e7a13924f89443b009f5e62ba5ddbcf8764e57bb6c786df651fa93550af75547", "source_sha256": "01aedba805640a8da46f95ff34358de36f3261c9fc8fe1b630ded2ce600458c7", "target_language": "fsharp"}
// prepush-ci.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/prepush-ci.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

module Shell =
    let runCommand (command: string) (args: string list) =
        let psi = ProcessStartInfo(
            FileName = command,
            Arguments = String.Join(" ", args),
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            UseShellExecute = false,
            CreateNoWindow = true
        )
        use p = Process.Start psi
        let stdout = p.StandardOutput.ReadToEnd()
        let stderr = p.StandardError.ReadToEnd()
        p.WaitForExit()
        (stdout, stderr, p.ExitCode)

    let runCommandWithLogging (command: string) (args: string list) =
        printfn "\n==> %s" (String.Join(" ", command :: args))
        let stdout, stderr, exitCode = runCommand command args
        if exitCode <> 0 then
            eprintfn "%s" stderr
            raise (Exception(sprintf "Command '%s %s' failed with exit code %d" command (String.Join(" ", args)) exitCode))
        stdout

    let runCommandQuietly (command: string) (args: string list) =
        let _, _, exitCode = runCommand command args
        exitCode = 0

    let getGitRoot () =
        let stdout, _, exitCode = runCommand "git" ["rev-parse"; "--show-toplevel"]
        if exitCode = 0 && not (String.IsNullOrWhiteSpace stdout) then
            stdout.Trim()
        else
            Directory.GetCurrentDirectory()

    let getGitDiff (files: string list) =
        let args = ["diff"; "--no-ext-diff"; "--"] @ files
        let stdout, _, exitCode = runCommand "git" args
        if exitCode = 0 then stdout.Trim() else ""

    let getGitDiffNameOnly (range: string) (paths: string list) =
        let args = ["diff"; "--name-only"; "--relative"; range; "--"] @ paths
        let stdout, _, exitCode = runCommand "git" args
        if exitCode = 0 then stdout.Trim() else ""

    let getGitShowNameOnly (paths: string list) =
        let args = ["show"; "--name-only"; "--relative"; "--pretty=''";
                    "HEAD"; "--"] @ paths
        let stdout, _, exitCode = runCommand "git" args
        if exitCode = 0 then stdout.Trim() else ""

    let getGitBranch () =
        let stdout, _, exitCode = runCommand "git" ["rev-parse"; "--abbrev-ref"; "HEAD"]
        if exitCode = 0 then stdout.Trim() else "HEAD"

    let hasGitRef (refName: string) =
        runCommandQuietly "git" ["rev-parse"; "--verify"; "--quiet"; refName]

    let getGitDiffNameOnlyBetweenBranches (baseBranch: string) (headBranch: string) (paths: string list) =
        let args = ["diff"; "--name-only"; "--relative"; baseBranch + ".." + headBranch; "--"] @ paths
        let stdout, _, exitCode = runCommand "git" args
        if exitCode = 0 then stdout.Trim() else ""

    let getGitDiffNameOnlyBetweenCommits (range: string) (paths: string list) =
        let args = ["diff"; "--name-only"; "--relative"; range; "--"] @ paths
        let stdout, _, exitCode = runCommand "git" args
        if exitCode = 0 then stdout.Trim() else ""

    let getGitDiffNameOnlyForCommit (commit: string) (paths: string list) =
        let args = ["show"; "--name-only"; "--relative"; "--pretty=''";
                    commit; "--"] @ paths
        let stdout, _, exitCode = runCommand "git" args
        if exitCode = 0 then stdout.Trim() else ""

module Protocol =
    let runProtocolGen () =
        Shell.runCommandWithLogging "pnpm" ["protocol:gen"]

    let runProtocolGenSwift () =
        Shell.runCommandWithLogging "pnpm" ["protocol:gen:swift"]

    let checkProtocolChanges () =
        let targets = [
            "dist/protocol.schema.json"
            "apps/macos/Sources/OpenClawProtocol/GatewayModels.swift"
            "apps/shared/OpenClawKit/Sources/OpenClawProtocol/GatewayModels.swift"
        ]

        let before = Shell.getGitDiff targets
        runProtocolGen ()
        runProtocolGenSwift ()
        let after = Shell.getGitDiff targets

        if before <> after then
            eprintfn "Protocol generation changed tracked outputs beyond the pre-run worktree."
            eprintfn "Refresh generated protocol files and include the updated outputs before pushing."
            let args = ["--no-pager"; "diff"; "--"] @ targets
            let stdout, _, _ = Shell.runCommand "git" args
            printfn "%s" stdout
            raise (Exception("Protocol generation changed tracked outputs beyond the pre-run worktree."))

module Swift =
    let hasNativeSwiftChanges () =
        let paths = [
            "apps/macos"
            "apps/ios"
            "apps/shared/OpenClawKit"
        ]

        // Check against origin/main if available
        if Shell.hasGitRef "origin/main" then
            let diff = Shell.getGitDiffNameOnlyBetweenBranches "origin/main" "HEAD" paths
            if not (String.IsNullOrWhiteSpace diff) then
                return true

        // Check against HEAD^ if available
        if Shell.hasGitRef "HEAD^" then
            let diff = Shell.getGitDiffNameOnlyBetweenCommits "HEAD^..HEAD" paths
            if not (String.IsNullOrWhiteSpace diff) then
                return true

        // Fallback to current commit
        let diff = Shell.getGitShowNameOnly paths
        not (String.IsNullOrWhiteSpace diff)

module LinuxCI =
    let runCheck () =
        Shell.runCommandWithLogging "pnpm" ["check"]

    let runBuildStrictSmoke () =
        Shell.runCommandWithLogging "pnpm" ["build:strict-smoke"]

    let runLintUiNoRawWindowOpen () =
        Shell.runCommandWithLogging "pnpm" ["lint:ui:no-raw-window-open"]

    let runCanvasA2uiBundle () =
        Shell.runCommandWithLogging "pnpm" ["canvas:a2ui:bundle"]

    let runVitestExtensions () =
        Shell.runCommandWithLogging "pnpm" ["exec"; "vitest"; "run"; "--config"; "test/vitest/vitest.extensions.config.ts"; "--maxWorkers=1"]

    let runVitestUnit () =
        Shell.runCommandWithLogging "pnpm" ["exec"; "env"; "CI=true"; "pnpm"; "exec"; "vitest"; "run"; "--config"; "test/vitest/vitest.unit.config.ts"; "--maxWorkers=1"]

    let runTest () =
        let maxWorkers = Environment.GetEnvironmentVariable "OPENCLAW_VITEST_MAX_WORKERS" |> fun v -> if String.IsNullOrEmpty v then "1" else v
        let nodeOptions = Environment.GetEnvironmentVariable "NODE_OPTIONS" |> fun v -> if String.IsNullOrEmpty v then "--max-old-space-size=6144" else v
        printfn "OPENCLAW_VITEST_MAX_WORKERS=%s NODE_OPTIONS=%s pnpm test" maxWorkers nodeOptions
        Shell.runCommandWithLogging "pnpm" ["test"]

module macOSCI =
    let runSwiftLint () =
        Shell.runCommandWithLogging "swiftlint" ["--config"; ".swiftlint.yml"]

    let runSwiftFormat () =
        Shell.runCommandWithLogging "swiftformat" ["--lint"; "apps/macos/Sources"; "--config"; ".swiftformat"]

    let runSwiftBuild () =
        Shell.runCommandWithLogging "swift" ["build"; "--package-path"; "apps/macos"; "--configuration"; "release"]

    let runSwiftTest () =
        Shell.runCommandWithLogging "swift" ["test"; "--package-path"; "apps/macos"; "--parallel"]

[<EntryPoint>]
let main _ =
    try
        // Ensure we're in the git root
        let rootDir = Shell.getGitRoot ()
        Directory.SetCurrentDirectory rootDir

        // Run Linux CI
        LinuxCI.runCheck ()
        LinuxCI.runBuildStrictSmoke ()
        LinuxCI.runLintUiNoRawWindowOpen ()
        Protocol.checkProtocolChanges ()
        LinuxCI.runCanvasA2uiBundle ()
        LinuxCI.runVitestExtensions ()
        LinuxCI.runVitestUnit ()
        LinuxCI.runTest ()

        // Run macOS CI
        let skipMacOS = Environment.GetEnvironmentVariable "OPENCLAW_PREPUSH_SKIP_MACOS"
        if skipMacOS = "1" then
            printfn "Skipping macOS mirror because OPENCLAW_PREPUSH_SKIP_MACOS=1"
        elif Environment.OSVersion.Platform <> PlatformID.Unix || not (Environment.OSVersion.Platform.ToString().Contains("Darwin")) then
            printfn "Skipping macOS mirror on non-Darwin host"
        elif not (Swift.hasNativeSwiftChanges ()) then
            printfn "Skipping macOS mirror because no native Swift paths changed"
        else
            macOSCI.runSwiftLint ()
            macOSCI.runSwiftFormat ()
            macOSCI.runSwiftBuild ()
            macOSCI.runSwiftTest ()

        0
    with ex ->
        eprintfn "Error: %s" ex.Message
        1
