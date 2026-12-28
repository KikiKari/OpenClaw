// abstraction-provenance: {"artifact_sha256": "0d28b6d63791ef78ff7dd90e90096b75b19cee105190d10cc6308ed74c6c5ab2", "source_sha256": "7434e7c15cfe10e1fe7ca6ae3d5c90b97676c2406bffe4c136681d81534dc3f1", "target_language": "fsharp"}
// ios-configure-signing.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-configure-signing.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text.RegularExpressions

module Program =

    let sanitizeIdentifierSegment (raw: string) =
        let lower = raw.ToLowerInvariant()
        let normalized = 
            Regex.Replace(lower, @"[^a-z0-9]+", "-")
            |> fun s -> Regex.Replace(s, @"^-+", "")
            |> fun s -> Regex.Replace(s, @"-+$", "")
            |> fun s -> Regex.Replace(s, @"-+", "-")
        if String.IsNullOrEmpty(normalized) then "local" else normalized

    let normalizeBundleId (raw: string) =
        let lower = raw.ToLowerInvariant()
        let normalized = 
            Regex.Replace(lower, @"[^a-z0-9.-]+", "-")
            |> fun s -> Regex.Replace(s, @"\.\.+", ".")
            |> fun s -> Regex.Replace(s, @"^-+", "")
            |> fun s -> Regex.Replace(s, @"[.-]+$", "")
        if String.IsNullOrEmpty(normalized) then "ai.openclaw.ios.test.local" else normalized

    [<EntryPoint>]
    let main _ =
        let rootDir = 
            let scriptDir = Path.GetDirectoryName(Environment.GetCommandLineArgs().[0])
            let parent = Directory.GetParent(scriptDir).FullName
            Path.GetFullPath(Path.Combine(parent, ".."))

        let iosDir = Path.Combine(rootDir, "apps", "ios")
        let teamIdScript = Path.Combine(rootDir, "scripts", "ios-team-id.sh")
        let localSigningFile = Path.Combine(iosDir, ".local-signing.xcconfig")

        if not (File.Exists(teamIdScript)) then
            fprintfn stderr "ERROR: Missing team detection helper: %s" teamIdScript
            exit 1

        let mutable teamId = ""
        let teamIdScriptOutput = 
            try
                let processInfo = new System.Diagnostics.ProcessStartInfo()
                processInfo.FileName <- teamIdScript
                processInfo.RedirectStandardOutput <- true
                processInfo.UseShellExecute <- false
                let process = System.Diagnostics.Process.Start(processInfo)
                process.WaitForExit()
                process.StandardOutput.ReadToEnd().Trim()
            with _ -> ""

        if String.IsNullOrEmpty(teamIdScriptOutput) then
            let signingRequired = 
                match Environment.GetEnvironmentVariable("IOS_SIGNING_REQUIRED") with
                | null -> "0"
                | v -> v
            if signingRequired = "1" then
                fprintfn stderr "ERROR: Unable to detect an Apple Team ID."
                exit 1
            else
                fprintfn stderr "WARN: Unable to detect an Apple Team ID; keeping existing iOS signing override (if any)."
                exit 0
        else
            teamId <- teamIdScriptOutput

        let mutable identitySource = 
            match Environment.GetEnvironmentVariable("OPENCLAW_IOS_BUNDLE_SUFFIX") with
            | null -> 
                let user = Environment.GetEnvironmentVariable("USER")
                if String.IsNullOrEmpty(user) then
                    try
                        let processInfo = new System.Diagnostics.ProcessStartInfo()
                        processInfo.FileName <- "id"
                        processInfo.Arguments <- "-un"
                        processInfo.RedirectStandardOutput <- true
                        processInfo.UseShellExecute <- false
                        let process = System.Diagnostics.Process.Start(processInfo)
                        process.WaitForExit()
                        process.StandardOutput.ReadToEnd().Trim()
                    with _ -> ""
                else user
            | suffix -> suffix

        let teamSegment = sanitizeIdentifierSegment teamId
        if String.IsNullOrEmpty(Environment.GetEnvironmentVariable("OPENCLAW_IOS_BUNDLE_SUFFIX")) then
            identitySource <- identitySource + "-" + teamSegment

        let bundleSuffix = sanitizeIdentifierSegment identitySource

        let mutable bundleBase = 
            match Environment.GetEnvironmentVariable("OPENCLAW_IOS_APP_BUNDLE_ID") with
            | null -> 
                match Environment.GetEnvironmentVariable("OPENCLAW_IOS_BUNDLE_ID_BASE") with
                | null -> null
                | v -> v
            | v -> v

        if String.IsNullOrEmpty(bundleBase) then
            bundleBase <- "ai.openclaw.ios.test." + bundleSuffix

        bundleBase <- normalizeBundleId bundleBase

        let shareBundleId = 
            match Environment.GetEnvironmentVariable("OPENCLAW_IOS_SHARE_BUNDLE_ID") with
            | null -> bundleBase + ".share"
            | v -> v

        let activityWidgetBundleId = 
            match Environment.GetEnvironmentVariable("OPENCLAW_IOS_ACTIVITY_WIDGET_BUNDLE_ID") with
            | null -> bundleBase + ".activitywidget"
            | v -> v

        let watchAppBundleId = 
            match Environment.GetEnvironmentVariable("OPENCLAW_IOS_WATCH_APP_BUNDLE_ID") with
            | null -> bundleBase + ".watchkitapp"
            | v -> v

        let watchExtensionBundleId = 
            match Environment.GetEnvironmentVariable("OPENCLAW_IOS_WATCH_EXTENSION_BUNDLE_ID") with
            | null -> watchAppBundleId + ".extension"
            | v -> v

        let codeSignStyle = 
            match Environment.GetEnvironmentVariable("OPENCLAW_IOS_CODE_SIGN_STYLE") with
            | null -> "Automatic"
            | v -> v

        let appProfile = Environment.GetEnvironmentVariable("OPENCLAW_IOS_APP_PROFILE") ?? ""
        let shareProfile = Environment.GetEnvironmentVariable("OPENCLAW_IOS_SHARE_PROFILE") ?? ""
        let watchAppProfile = Environment.GetEnvironmentVariable("OPENCLAW_IOS_WATCH_APP_PROFILE") ?? ""
        let watchExtensionProfile = Environment.GetEnvironmentVariable("OPENCLAW_IOS_WATCH_EXTENSION_PROFILE") ?? ""

        let tmpFile = Path.GetTempFileName()
        try
            let content = 
                """// Auto-generated by scripts/ios-configure-signing.sh.
// This file is local-only and should not be committed.
// Override values with env vars if needed:
// OPENCLAW_IOS_APP_BUNDLE_ID / OPENCLAW_IOS_BUNDLE_ID_BASE
// OPENCLAW_IOS_SHARE_BUNDLE_ID / OPENCLAW_IOS_ACTIVITY_WIDGET_BUNDLE_ID
// OPENCLAW_IOS_WATCH_APP_BUNDLE_ID / OPENCLAW_IOS_WATCH_EXTENSION_BUNDLE_ID
// OPENCLAW_IOS_CODE_SIGN_STYLE / OPENCLAW_IOS_APP_PROFILE / OPENCLAW_IOS_SHARE_PROFILE
// OPENCLAW_IOS_WATCH_APP_PROFILE / OPENCLAW_IOS_WATCH_EXTENSION_PROFILE
OPENCLAW_CODE_SIGN_STYLE = """ + codeSignStyle + """
OPENCLAW_DEVELOPMENT_TEAM = """ + teamId + """
// Keep legacy key for compatibility with older signing config paths.
OPENCLAW_IOS_SELECTED_TEAM = """ + teamId + """
OPENCLAW_APP_BUNDLE_ID = """ + bundleBase + """
OPENCLAW_SHARE_BUNDLE_ID = """ + shareBundleId + """
OPENCLAW_ACTIVITY_WIDGET_BUNDLE_ID = """ + activityWidgetBundleId + """
OPENCLAW_WATCH_APP_BUNDLE_ID = """ + watchAppBundleId + """
OPENCLAW_WATCH_EXTENSION_BUNDLE_ID = """ + watchExtensionBundleId + """
OPENCLAW_APP_PROFILE = """ + appProfile + """
OPENCLAW_SHARE_PROFILE = """ + shareProfile + """
OPENCLAW_WATCH_APP_PROFILE = """ + watchAppProfile + """
OPENCLAW_WATCH_EXTENSION_PROFILE = """ + watchExtensionProfile

            File.WriteAllText(tmpFile, content + Environment.NewLine)

            if File.Exists(localSigningFile) && File.ReadAllText(localSigningFile) = content then
                File.Delete(tmpFile)
                printfn "iOS signing config already up to date: team=%s app=%s" teamId bundleBase
                exit 0

            File.Move(tmpFile, localSigningFile, true)
            printfn "Configured iOS signing: team=%s app=%s" teamId bundleBase
        finally
            if File.Exists(tmpFile) then
                File.Delete(tmpFile)

        0
