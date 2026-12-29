// abstraction-provenance: {"artifact_sha256": "98d83f7513812ffb0e1b3a3786484c45eea0136993ff25ef91ef5162c1cbbda5", "source_sha256": "fa300518691fe435e5af3c7132475aafa3ea6ccee9a15846e86acb72ab3fecb8", "target_language": "fsharp"}
// plugin-npm-publish.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/plugin-npm-publish.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text

exception ProcessFailure of int

let startProcess executable arguments workingDirectory environment redirectOutput =
    let info = ProcessStartInfo()
    info.FileName <- executable
    info.UseShellExecute <- false
    info.WorkingDirectory <- workingDirectory
    info.RedirectStandardOutput <- redirectOutput
    info.RedirectStandardError <- redirectOutput

    for argument in arguments do
        info.ArgumentList.Add(argument)

    for key, value in environment do
        info.Environment[key] <- value

    let process = new Process()
    process.StartInfo <- info
    process

let runCaptured executable arguments workingDirectory environment =
    use process = startProcess executable arguments workingDirectory environment true
    process.Start() |> ignore

    let outputTask = process.StandardOutput.ReadToEndAsync()
    let errorTask = process.StandardError.ReadToEndAsync()

    process.WaitForExit()

    outputTask.Result, errorTask.Result, process.ExitCode

let runCheckedCaptured executable arguments workingDirectory environment =
    let output, error, exitCode =
        runCaptured executable arguments workingDirectory environment

    if exitCode <> 0 then
        Console.Error.Write(error)
        raise (ProcessFailure exitCode)

    output

let runInherited executable arguments workingDirectory environment =
    use process = startProcess executable arguments workingDirectory environment false
    process.Start() |> ignore
    process.WaitForExit()
    process.ExitCode

let shellQuote (value: string) =
    if value.Length > 0
       && value
          |> Seq.forall (fun character ->
              Char.IsAsciiLetterOrDigit(character)
              || "_@%+=:,./-".Contains(character)) then
        value
    elif value.Length = 0 then
        "''"
    else
        "'" + value.Replace("'", "'\\''") + "'"

let getPlanFields output =
    let normalized = output.Replace("\r\n", "\n").TrimEnd('\n')
    normalized.Split('\n')

let runMain (arguments: string array) =
    let mode = if arguments.Length > 0 then arguments[0] else ""
    let packageDir = if arguments.Length > 1 then arguments[1] else ""

    if mode <> "--dry-run" && mode <> "--publish" then
        Console.Error.WriteLine(
            "usage: bash scripts/plugin-npm-publish.sh [--dry-run|--publish] <package-dir>"
        )
        2
    elif String.IsNullOrEmpty(packageDir) then
        Console.Error.WriteLine("missing package dir")
        2
    else
        let packageName =
            runCheckedCaptured
                "node"
                [ "-e"
                  "const pkg = require(require(\"node:path\").resolve(process.argv[1], \"package.json\")); console.log(pkg.name)"
                  packageDir ]
                Environment.CurrentDirectory
                []
            |> fun output -> output.TrimEnd('\r', '\n')

        let packageVersion =
            runCheckedCaptured
                "node"
                [ "-e"
                  "const pkg = require(require(\"node:path\").resolve(process.argv[1], \"package.json\")); console.log(pkg.version)"
                  packageDir ]
                Environment.CurrentDirectory
                []
            |> fun output -> output.TrimEnd('\r', '\n')

        let currentBetaVersion =
            try
                let output, _, _ =
                    runCaptured
                        "npm"
                        [ "view"; packageName; "dist-tags.beta" ]
                        Environment.CurrentDirectory
                        []

                output.TrimEnd('\r', '\n')
            with _ ->
                ""

        let planScript =
            """import {
  resolveNpmDistTagMirrorAuth,
  resolveNpmPublishPlan,
  shouldRequireNpmDistTagMirrorAuth,
} from "./scripts/lib/npm-publish-plan.mjs";

const plan = resolveNpmPublishPlan(
  process.env.PACKAGE_VERSION ?? "",
  process.env.CURRENT_BETA_VERSION,
);
const auth = resolveNpmDistTagMirrorAuth({
  nodeAuthToken: process.env.NODE_AUTH_TOKEN,
  npmToken: process.env.NPM_TOKEN,
});
const shouldRequireMirrorAuth = shouldRequireNpmDistTagMirrorAuth({
  mode: process.env.PUBLISH_MODE === "--publish" ? "--publish" : "--dry-run",
  mirrorDistTags: plan.mirrorDistTags,
  hasAuth: auth.hasAuth,
});
console.log(plan.channel);
console.log(plan.publishTag);
console.log(plan.mirrorDistTags.join(","));
console.log(auth.source);
console.log(shouldRequireMirrorAuth ? "required" : "optional");"""

        let planOutput =
            runCheckedCaptured
                "node"
                [ "--input-type=module"; "-e"; planScript ]
                Environment.CurrentDirectory
                [ "PACKAGE_VERSION", packageVersion
                  "CURRENT_BETA_VERSION", currentBetaVersion
                  "PUBLISH_MODE", mode ]

        let fields = getPlanFields planOutput
        let field index = if index < fields.Length then fields[index] else ""
        let releaseChannel = field 0
        let publishTag = field 1
        let mirrorDistTagsCsv = field 2
        let mirrorAuthSource =
            let value = field 3
            if String.IsNullOrEmpty(value) then "none" else value
        let mirrorAuthRequirement =
            let value = field 4
            if String.IsNullOrEmpty(value) then "optional" else value

        let publishCommand =
            [ "npm"; "publish"; "--access"; "public"; "--tag"; publishTag; "--provenance" ]

        Console.WriteLine($"Resolved package dir: {packageDir}")
        Console.WriteLine($"Resolved package name: {packageName}")
        Console.WriteLine($"Resolved package version: {packageVersion}")
        Console.WriteLine(
            $"Current beta dist-tag: {if String.IsNullOrEmpty(currentBetaVersion) then "<missing>" else currentBetaVersion}"
        )
        Console.WriteLine($"Resolved release channel: {releaseChannel}")
        Console.WriteLine($"Resolved publish tag: {publishTag}")
        Console.WriteLine(
            $"Resolved mirror dist-tags: {if String.IsNullOrEmpty(mirrorDistTagsCsv) then "<none>" else mirrorDistTagsCsv}"
        )
        Console.WriteLine("Publish auth: GitHub OIDC trusted publishing")
        Console.WriteLine($"Mirror dist-tag auth source: {mirrorAuthSource}")
        Console.WriteLine($"Mirror dist-tag auth requirement: {mirrorAuthRequirement}")

        let mirrorAuthToken =
            match mirrorAuthSource with
            | "node-auth-token" -> Environment.GetEnvironmentVariable("NODE_AUTH_TOKEN") |> Option.ofObj |> Option.defaultValue ""
            | "npm-token" -> Environment.GetEnvironmentVariable("NPM_TOKEN") |> Option.ofObj |> Option.defaultValue ""
            | _ -> ""

        if mirrorAuthRequirement = "required" && String.IsNullOrEmpty(mirrorAuthToken) then
            Console.Error.WriteLine(
                "npm dist-tag mirroring requires explicit npm auth via NODE_AUTH_TOKEN or NPM_TOKEN."
            )
            Console.Error.WriteLine(
                "Refusing publish before npm latest/beta promotion can diverge."
            )
            1
        else
            Console.Write("Publish command:")
            for argument in publishCommand do
                Console.Write(" " + shellQuote argument)
            Console.WriteLine()

            if mode = "--dry-run" then
                0
            else
                let publishExitCode =
                    runInherited
                        "npm"
                        [ "publish"; "--access"; "public"; "--tag"; publishTag; "--provenance" ]
                        packageDir
                        []

                if publishExitCode <> 0 then
                    publishExitCode
                elif String.IsNullOrEmpty(mirrorDistTagsCsv) then
                    0
                else
                    let userConfigPath = Path.GetTempFileName()

                    try
                        if not (OperatingSystem.IsWindows()) then
                            File.SetUnixFileMode(
                                userConfigPath,
                                UnixFileMode.UserRead ||| UnixFileMode.UserWrite
                            )

                        File.WriteAllText(
                            userConfigPath,
                            $"//registry.npmjs.org/:_authToken={mirrorAuthToken}{Environment.NewLine}",
                            UTF8Encoding(false)
                        )

                        let distTags = mirrorDistTagsCsv.Split(',')
                        let mutable exitCode = 0

                        for distTag in distTags do
                            if exitCode = 0 && not (String.IsNullOrEmpty(distTag)) then
                                Console.WriteLine(
                                    $"Mirroring {packageName}@{packageVersion} onto dist-tag {distTag}"
                                )

                                exitCode <-
                                    runInherited
                                        "npm"
                                        [ "dist-tag"
                                          "add"
                                          $"{packageName}@{packageVersion}"
                                          distTag ]
                                        packageDir
                                        [ "NPM_CONFIG_USERCONFIG", userConfigPath ]

                        exitCode
                    finally
                        try
                            File.Delete(userConfigPath)
                        with _ ->
                            ()

[<EntryPoint>]
let main arguments =
    try
        runMain arguments
    with
    | ProcessFailure exitCode -> exitCode
    | _ -> 1
