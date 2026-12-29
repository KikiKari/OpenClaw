// abstraction-provenance: {"artifact_sha256": "c49db36cf43e66415a14c11b40098af9aaaef0854d478617299bf3b00814c044", "source_sha256": "2ca708f3e5a694b78eb83d1e37cf5eefe3e601ebec3e31d771a7ebd4246aa33c", "target_language": "fsharp"}
// ios-beta-prepare.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-prepare.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text.RegularExpressions

[<EntryPoint>]
let main argv =
    let usage () =
        printfn """Usage:
  OPENCLAW_PUSH_RELAY_BASE_URL=https://relay.example.com \\
    scripts/ios-beta-prepare.sh --build-number 7 [--team-id TEAMID]

Prepares local beta-release inputs without touching local signing overrides:
- reads apps/ios/version.json and writes apps/ios/build/Version.xcconfig
- writes apps/ios/build/BetaRelease.xcconfig with canonical bundle IDs
- configures the beta build for relay-backed APNs registration
- regenerates apps/ios/OpenClaw.xcodeproj via xcodegen"""

    let parseArgs (args: string[]) =
        let mutable buildNumber = ""
        let mutable teamId = ""
        let mutable help = false

        let rec loop i =
            if i < args.Length then
                match args.[i] with
                | "--build-number" when i + 1 < args.Length ->
                    buildNumber <- args.[i + 1]
                    loop (i + 2)
                | "--team-id" when i + 1 < args.Length ->
                    teamId <- args.[i + 1]
                    loop (i + 2)
                | "-h" | "--help" ->
                    help <- true
                    loop (i + 1)
                | "--" ->
                    loop (i + 1)
                | arg ->
                    fprintfn stderr "Unknown argument: %s" arg
                    usage()
                    exit 1
            else
                ()

        loop 0
        (buildNumber, teamId, help)

    let validatePushRelayBaseUrl (value: string) =
        if value |> Seq.exists Char.IsWhiteSpace then
            fprintfn stderr "Invalid OPENCLAW_PUSH_RELAY_BASE_URL: whitespace is not allowed."
            exit 1

        if value.Contains("$") || value.Contains("(") || value.Contains(")") || value.Contains("=") then
            fprintfn stderr "Invalid OPENCLAW_PUSH_RELAY_BASE_URL: contains forbidden xcconfig characters."
            exit 1

        let pattern = @"^https://[A-Za-z0-9.-]+(:([0-9]{1,5}))?(/[A-Za-z0-9._~!&*+,;:@%/-]*)?$"
        let m = Regex.Match(value, pattern)
        if not m.Success then
            fprintfn stderr "Invalid OPENCLAW_PUSH_RELAY_BASE_URL: expected https://host[:port][/path]."
            exit 1

        let portStr = m.Groups.[2].Value
        if not String.IsNullOrEmpty portStr then
            let port = Int32.Parse portStr
            if port > 65535 || port < 1 then
                fprintfn stderr "Invalid OPENCLAW_PUSH_RELAY_BASE_URL: port must be between 1 and 65535."
                exit 1

    let writeGeneratedFile (outputPath: string) (content: string) =
        if File.Exists outputPath && File.GetAttributes outputPath.HasFlag FileAttributes.ReparsePoint then
            fprintfn stderr "Refusing to overwrite symlinked file: %s" outputPath
            exit 1

        let tmpFile = Path.GetTempFileName()
        File.WriteAllText(tmpFile, content)
        File.Move(tmpFile, outputPath, overwrite = true)

    let rootDir =
        let scriptDir = Path.GetDirectoryName (Environment.GetCommandLineArgs().[0])
        let baseDir = if scriptDir = null then "." else scriptDir
        Directory.GetParent baseDir |> fun p -> p.FullName

    let iosDir = Path.Combine(rootDir, "apps", "ios")
    let buildDir = Path.Combine(iosDir, "build")
    let betaXconfigPath = Path.Combine(buildDir, "BetaRelease.xcconfig")
    let teamHelperPath = Path.Combine(rootDir, "scripts", "ios-team-id.sh")
    let versionHelperPath = Path.Combine(rootDir, "scripts", "ios-write-version-xcconfig.sh")
    let iosVersionHelperPath = Path.Combine(rootDir, "scripts", "ios-version.ts")
    let versionSyncHelperPath = Path.Combine(rootDir, "scripts", "ios-sync-versioning.ts")

    let buildNumber, teamId, help = parseArgs argv

    if help then
        usage()
        exit 0

    if String.IsNullOrEmpty buildNumber then
        fprintfn stderr "Missing required --build-number."
        usage()
        exit 1

    let teamId =
        if String.IsNullOrEmpty teamId then
            let envTeamId = Environment.GetEnvironmentVariable "IOS_DEVELOPMENT_TEAM"
            if String.IsNullOrEmpty envTeamId then
                let output =
                    Process.Start(
                        ProcessStartInfo(
                            FileName = "bash",
                            Arguments = teamHelperPath,
                            RedirectStandardOutput = true,
                            UseShellExecute = false,
                            Environment =
                                [("IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK", "1") |> KeyValuePair<string,string>]
                        )
                    )
                    output.StandardOutput.ReadToEnd().Trim()
                output
            else
                envTeamId
        else
            teamId

    if String.IsNullOrEmpty teamId then
        fprintfn stderr "Could not resolve Apple Team ID. Set IOS_DEVELOPMENT_TEAM or sign into Xcode."
        exit 1

    let pushRelayBaseUrl =
        Environment.GetEnvironmentVariable "OPENCLAW_PUSH_RELAY_BASE_URL"
        |> fun v -> if String.IsNullOrEmpty v then Environment.GetEnvironmentVariable "IOS_PUSH_RELAY_BASE_URL" else v

    if String.IsNullOrEmpty pushRelayBaseUrl then
        fprintfn stderr "Missing OPENCLAW_PUSH_RELAY_BASE_URL (or IOS_PUSH_RELAY_BASE_URL) for beta relay registration."
        exit 1

    validatePushRelayBaseUrl pushRelayBaseUrl

    let pushRelayBaseUrlXconfig =
        pushRelayBaseUrl.Replace("//", "$(OPENCLAW_URL_SLASH)$(OPENCLAW_URL_SLASH)")

    // Prepare build directory
    if Directory.Exists buildDir && File.GetAttributes buildDir.HasFlag FileAttributes.ReparsePoint then
        fprintfn stderr "Refusing to use symlinked build directory: %s" buildDir
        exit 1

    Directory.CreateDirectory buildDir |> ignore

    // Run version sync check
    let syncProcess =
        Process.Start(
            ProcessStartInfo(
                FileName = "node",
                Arguments = $"--import tsx {versionSyncHelperPath} --check",
                WorkingDirectory = rootDir,
                RedirectStandardOutput = true,
                UseShellExecute = false
            )
        )
    syncProcess.WaitForExit()
    if syncProcess.ExitCode <> 0 then
        fprintfn stderr "Version sync check failed."
        exit 1

    // Get iOS version
    let versionProcess =
        Process.Start(
            ProcessStartInfo(
                FileName = "node",
                Arguments = $"--import tsx {iosVersionHelperPath} --field canonicalVersion",
                WorkingDirectory = rootDir,
                RedirectStandardOutput = true,
                UseShellExecute = false
            )
        )
    let iosVersion = versionProcess.StandardOutput.ReadToEnd().Trim()
    versionProcess.WaitForExit()

    if String.IsNullOrEmpty iosVersion then
        fprintfn stderr $"Unable to resolve iOS version from {Path.Combine(rootDir, "apps", "ios", "version.json")}."
        exit 1

    // Run version helper
    let versionHelperProcess =
        Process.Start(
            ProcessStartInfo(
                FileName = "bash",
                Arguments = $"\"{versionHelperPath}\" --build-number \"{buildNumber}\"",
                WorkingDirectory = rootDir,
                RedirectStandardOutput = true,
                UseShellExecute = false
            )
        )
    versionHelperProcess.WaitForExit()
    if versionHelperProcess.ExitCode <> 0 then
        fprintfn stderr "Version helper script failed."
        exit 1

    // Write BetaRelease.xcconfig
    let betaXconfigContent = $"""// Auto-generated by scripts/ios-beta-prepare.sh.
// Local beta-release override; do not commit.
OPENCLAW_CODE_SIGN_STYLE = Automatic
OPENCLAW_DEVELOPMENT_TEAM = {teamId}
OPENCLAW_IOS_SELECTED_TEAM = {teamId}
OPENCLAW_APP_BUNDLE_ID = ai.openclaw.client
OPENCLAW_SHARE_BUNDLE_ID = ai.openclaw.client.share
OPENCLAW_ACTIVITY_WIDGET_BUNDLE_ID = ai.openclaw.client.activitywidget
OPENCLAW_WATCH_APP_BUNDLE_ID = ai.openclaw.client.watchkitapp
OPENCLAW_WATCH_EXTENSION_BUNDLE_ID = ai.openclaw.client.watchkitapp.extension
OPENCLAW_APP_PROFILE =
OPENCLAW_SHARE_PROFILE =
OPENCLAW_PUSH_TRANSPORT = relay
OPENCLAW_PUSH_DISTRIBUTION = official
OPENCLAW_URL_SLASH = /
OPENCLAW_PUSH_RELAY_BASE_URL = {pushRelayBaseUrlXconfig}
OPENCLAW_PUSH_APNS_ENVIRONMENT = production
"""
    writeGeneratedFile betaXconfigPath betaXconfigContent

    // Run xcodegen
    let xcodegenProcess =
        Process.Start(
            ProcessStartInfo(
                FileName = "xcodegen",
                Arguments = "generate",
                WorkingDirectory = iosDir,
                RedirectStandardOutput = true,
                UseShellExecute = false
            )
        )
    xcodegenProcess.WaitForExit()
    if xcodegenProcess.ExitCode <> 0 then
        fprintfn stderr "xcodegen failed."
        exit 1

    printfn "Prepared iOS beta release: version=%s build=%s team=%s" iosVersion buildNumber teamId
    printfn "XCODE_XCCONFIG_FILE=%s" betaXconfigPath

    0
