// abstraction-provenance: {"artifact_sha256": "0b5bdcafd1ac9a8ed681c1f8674cea6dc5908aa26c580969576b4aa3501303c6", "source_sha256": "2cdcdc862375b173b06398d139b611f6f002e0435191f56d26d3e48a3cef02cf", "target_language": "fsharp"}
// ios-beta-archive.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-archive.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.ComponentModel
open System.Diagnostics
open System.IO

let usage () =
    printfn "Usage:"
    printfn "  scripts/ios-beta-archive.sh [--build-number 7]"
    printfn ""
    printfn "Archives and exports a beta-release IPA locally without uploading."

[<EntryPoint>]
let main argv =
    let mutable buildNumber =
        match Environment.GetEnvironmentVariable("IOS_BETA_BUILD_NUMBER") with
        | null -> ""
        | value -> value

    let rootDir =
        Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, ".."))

    let mutable i = 0
    let mutable exitCode = 0
    let mutable shouldExit = false

    while i < argv.Length && not shouldExit do
        match argv.[i] with
        | "--" ->
            i <- i + 1
        | "--build-number" ->
            if i + 1 < argv.Length then
                buildNumber <- argv.[i + 1]
                i <- i + 2
            else
                buildNumber <- ""
                eprintfn "shift: 2: shift count out of range"
                shouldExit <- true
                exitCode <- 1
        | "-h"
        | "--help" ->
            usage ()
            shouldExit <- true
            exitCode <- 0
        | unknown ->
            eprintfn "Unknown argument: %s" unknown
            usage ()
            shouldExit <- true
            exitCode <- 1

    if not shouldExit then
        let iosDir = Path.Combine(rootDir, "apps", "ios")
        if not (Directory.Exists iosDir) then
            eprintfn "cd: %s: No such file or directory" iosDir
            exitCode <- 1
        else
            let psi = ProcessStartInfo()
            psi.FileName <- "fastlane"
            psi.Arguments <- "ios beta_archive"
            psi.WorkingDirectory <- iosDir
            psi.UseShellExecute <- false
            psi.EnvironmentVariables.["IOS_BETA_BUILD_NUMBER"] <- buildNumber

            try
                use proc = Process.Start(psi)
                proc.WaitForExit()
                exitCode <- proc.ExitCode
            with
            | :? Win32Exception as ex ->
                eprintfn "%s" ex.Message
                exitCode <- 127
            | ex ->
                eprintfn "%s" ex.Message
                exitCode <- 1

    exitCode
