// abstraction-provenance: {"artifact_sha256": "b5d8e809c6dbbe906a61037596d0182f71d6264aad4a4674791f7375e2794dac", "source_sha256": "38da5924a9f9749591170b68af59fb04f152712cfd3d7dea2f58232345850b44", "target_language": "fsharp"}
// openclaw-npm-publish.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/openclaw-npm-publish.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

let startProcess (fileName: string) (arguments: string list) (environment: (string * string) list) redirectOutput =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- fileName
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- redirectOutput
    for argument in arguments do
        startInfo.ArgumentList.Add(argument)
    for key, value in environment do
        startInfo.Environment[key] <- value

    let process = new Process()
    process.StartInfo <- startInfo
    process

let runCaptured fileName arguments environment =
    use process = startProcess fileName arguments environment true
    process.Start() |> ignore
    let output = process.StandardOutput.ReadToEnd()
    process.WaitForExit()
    output, process.ExitCode

let runInherited fileName arguments =
    use process = startProcess fileName arguments [] false
    process.Start() |> ignore
    process.WaitForExit()
    process.ExitCode

let bashQuoteArguments (arguments: string list) =
    let output, _ =
        runCaptured
            "bash"
            ([ "-c"; "printf ' %q' \"$@\""; "bash" ] @ arguments)
            []
    output

[<EntryPoint>]
let main args =
    let mode = if args.Length > 0 then args[0] else ""
    let requestedTarget = if args.Length > 1 then args[1] else ""

    if mode <> "--publish" then
        Console.Error.WriteLine("usage: bash scripts/openclaw-npm-publish.sh --publish [package.tgz]")
        2
    else
        let publishTarget =
            if requestedTarget <> "" && File.Exists(requestedTarget) then
                if requestedTarget.StartsWith("/", StringComparison.Ordinal)
                   || requestedTarget.StartsWith("./", StringComparison.Ordinal)
                   || requestedTarget.StartsWith("../", StringComparison.Ordinal) then
                    requestedTarget
                else
                    "./" + requestedTarget
            else
                requestedTarget

        let packageOutput, packageExitCode =
            runCaptured "node" [ "-p"; "require('./package.json').version" ] []

        if packageExitCode <> 0 then
            packageExitCode
        else
            let packageVersion = packageOutput.TrimEnd('\n')
            let requestedPublishTag =
                match Environment.GetEnvironmentVariable("OPENCLAW_NPM_PUBLISH_TAG") with
                | null -> ""
                | value -> value

            let planScript =
                """import { resolveNpmPublishPlan } from "./scripts/openclaw-npm-release-check.ts";

const requestedPublishTag =
  process.env.REQUESTED_PUBLISH_TAG === "latest" ? "latest" : "beta";
const plan = resolveNpmPublishPlan(process.env.PACKAGE_VERSION ?? "", undefined, requestedPublishTag);
console.log(plan.channel);
console.log(plan.publishTag);"""

            let planOutput, planExitCode =
                runCaptured
                    "node"
                    [ "--import"; "tsx"; "--input-type=module"; "-e"; planScript ]
                    [ ("PACKAGE_VERSION", packageVersion)
                      ("REQUESTED_PUBLISH_TAG", requestedPublishTag) ]

            if planExitCode <> 0 then
                planExitCode
            else
                let planLines =
                    planOutput.Split('\n', StringSplitOptions.None)

                let releaseChannel = if planLines.Length > 0 then planLines[0].TrimEnd('\r') else ""
                let publishTag = if planLines.Length > 1 then planLines[1].TrimEnd('\r') else ""

                let publishCommand =
                    [ "npm"; "publish" ]
                    @ (if publishTarget <> "" then [ publishTarget ] else [])
                    @ [ "--access"; "public"; "--tag"; publishTag; "--provenance" ]

                Console.WriteLine($"Resolved package version: {packageVersion}")
                Console.WriteLine($"Resolved release channel: {releaseChannel}")
                Console.WriteLine($"Resolved publish tag: {publishTag}")
                Console.WriteLine("Publish auth: GitHub OIDC trusted publishing")
                if publishTarget <> "" then
                    Console.WriteLine($"Resolved publish target: {publishTarget}")

                Console.Write("Publish command:")
                Console.Write(bashQuoteArguments publishCommand)
                Console.WriteLine()

                runInherited "npm" (publishCommand |> List.skip 1) |> ignore
                let exitCode = runInherited "npm" publishCommand
                exitCode
