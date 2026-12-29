// abstraction-provenance: {"artifact_sha256": "dadae69656161ccc6b2f4d02f93607527f6314b0bbe18de317ca8ed802e0f366", "source_sha256": "047c165dbfdfa71d13cb6cf0b23d2b60439a2e0ec23e6951411b25fd91c6dcab", "target_language": "fsharp"}
// run-vitest-profile.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest-profile.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

module RunVitestProfile =
    type Arguments =
        { mode: string
          outputDir: string }

    type CommandPlan =
        { command: string
          args: string array }

    let parseArgs (argv: string array) =
        let configuredOutputDir =
            match Environment.GetEnvironmentVariable("OPENCLAW_VITEST_PROFILE_DIR") with
            | null -> ""
            | value -> value.Trim()

        let mutable mode = ""
        let mutable outputDir = configuredOutputDir
        let mutable index = 0

        while index < argv.Length do
            let arg = argv[index]

            if arg = "--output-dir" then
                outputDir <- if index + 1 < argv.Length then argv[index + 1] else ""
                index <- index + 2
            elif mode = "" then
                mode <- arg
                index <- index + 1
            else
                raise (Exception($"Unknown argument: {arg}"))

        if mode <> "main" && mode <> "runner" then
            raise (
                Exception(
                    "Usage: node scripts/run-vitest-profile.mjs <main|runner> [--output-dir <dir>]"
                )
            )

        { mode = mode
          outputDir = outputDir }

    let resolveVitestProfileDir (arguments: Arguments) =
        if arguments.outputDir <> "" && arguments.outputDir.Trim() <> "" then
            Path.GetFullPath(arguments.outputDir)
        else
            let prefix = $"openclaw-vitest-{arguments.mode}-profile-"
            let mutable directory = ""
            let mutable created = false

            while not created do
                directory <- Path.Combine(Path.GetTempPath(), prefix + Guid.NewGuid().ToString("N").Substring(0, 12))

                try
                    Directory.CreateDirectory(directory) |> ignore
                    created <- true
                with :? IOException ->
                    ()

            directory

    let buildVitestProfileCommand (arguments: Arguments) =
        if arguments.mode = "main" then
            { command =
                match Environment.GetEnvironmentVariable("NODE") with
                | null
                | "" -> "node"
                | value -> value
              args =
                [| "--cpu-prof"
                   $"--cpu-prof-dir={arguments.outputDir}"
                   "./node_modules/vitest/vitest.mjs"
                   "run"
                   "--config"
                   "test/vitest/vitest.unit.config.ts"
                   "--no-file-parallelism" |] }
        else
            { command = "pnpm"
              args =
                [| "vitest"
                   "run"
                   "--config"
                   "test/vitest/vitest.unit.config.ts"
                   "--no-file-parallelism"
                   "--execArgv=--cpu-prof"
                   $"--execArgv=--cpu-prof-dir={arguments.outputDir}"
                   "--execArgv=--heap-prof"
                   $"--execArgv=--heap-prof-dir={arguments.outputDir}" |] }

    let private startProcess (plan: CommandPlan) =
        let isWindows = OperatingSystem.IsWindows()

        let startInfo =
            if isWindows && plan.command = "pnpm" then
                let quoteArgument (argument: string) =
                    "\"" + argument.Replace("\"", "\\\"") + "\""

                let shellCommand =
                    String.concat " " (Array.append [| plan.command |] (Array.map quoteArgument plan.args))

                let info = ProcessStartInfo("cmd.exe")
                info.UseShellExecute <- false
                info.Arguments <- "/d /s /c \"" + shellCommand + "\""
                info
            else
                let info = ProcessStartInfo(plan.command)
                info.UseShellExecute <- false

                for argument in plan.args do
                    info.ArgumentList.Add(argument)

                info

        use process = new Process()
        process.StartInfo <- startInfo

        if not (process.Start()) then
            raise (Exception($"Failed to start process: {plan.command}"))

        process.WaitForExit()
        process.ExitCode

    let private formatErrorMessage (error: exn) =
        error.Message

    let private main (argv: string array) =
        let parsed = parseArgs argv
        let outputDir = resolveVitestProfileDir parsed
        Directory.CreateDirectory(outputDir) |> ignore

        let plan =
            buildVitestProfileCommand
                { mode = parsed.mode
                  outputDir = outputDir }

        printfn "[run-vitest-profile] writing %s profiles to %s" parsed.mode outputDir
        startProcess plan

    [<EntryPoint>]
    let entryPoint argv =
        try
            main argv
        with error ->
            eprintfn "%s" (formatErrorMessage error)
            1eriwa
