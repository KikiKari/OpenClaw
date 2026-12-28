// abstraction-provenance: {"artifact_sha256": "ced9c3ab18b1f8f91f7f0a609df4ed29f26d50a6e18474e4a626b619554a44ac", "source_sha256": "74168ccc75bdca2481fb7bf1298fad30cea4e5fdd917205e7f1815e86948ca0c", "target_language": "fsharp"}
// ios-beta-release.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-release.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module IOSBetaRelease

open System
open System.Diagnostics
open System.IO

let usage () =
    printfn """Usage:
  scripts/ios-beta-release.sh [--build-number 7]

Archives and uploads a beta-release IPA to TestFlight locally."""

type private ParseResult =
    | Run of buildNumber: string
    | Help
    | UnknownArgument of string
    | MissingBuildNumberValue

let private parseArgs (args: string list) (defaultBuildNumber: string) =
    let rec loop args buildNumber =
        match args with
        | [] -> Run buildNumber
        | "--" :: rest -> loop rest buildNumber
        | "--build-number" :: value :: rest -> loop rest value
        | "--build-number" :: [] -> MissingBuildNumberValue
        | "-h" :: _ | "--help" :: _ -> Help
        | unknown :: _ -> UnknownArgument unknown
    loop args defaultBuildNumber

let private runFastlane (rootDir: string) (buildNumber: string) =
    let startInfo =
        ProcessStartInfo(
            FileName = "fastlane",
            Arguments = "ios beta",
            WorkingDirectory = Path.Combine(rootDir, "apps", "ios"),
            UseShellExecute = false
        )
    startInfo.EnvironmentVariables["IOS_BETA_BUILD_NUMBER"] <- buildNumber
    try
        use proc = Process.Start(startInfo)
        proc.WaitForExit()
        proc.ExitCode
    with
    | :? Exception when true -> 127

[<EntryPoint>]
let main (args: string[]) =
    let buildNumber =
        match Environment.GetEnvironmentVariable "IOS_BETA_BUILD_NUMBER" with
        | null -> ""
        | value -> value

    let rootDir = Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))

    match parseArgs (List.ofArray args) buildNumber with
    | Help ->
        usage ()
        0
    | UnknownArgument arg ->
        eprintfn "Unknown argument: %s" arg
        usage ()
        1
    | MissingBuildNumberValue -> 1
    | Run finalBuildNumber -> runFastlane rootDir finalBuildNumber
