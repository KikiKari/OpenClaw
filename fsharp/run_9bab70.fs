// abstraction-provenance: {"artifact_sha256": "238577f430097026d27d88342ef212051cb8da16de2ba54ebb95166db5a9ea3b", "source_sha256": "9bab70cc20775da1defcfadbbbef9ceb0f983a51d1a3988a76a20843d64c8471", "target_language": "fsharp"}
// run.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-nonroot/run.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Threading.Tasks

let valueOrDefault name fallback =
    match Environment.GetEnvironmentVariable(name) with
    | null
    | "" -> fallback
    | value -> value

let createStartInfo executable arguments =
    let info = ProcessStartInfo()
    info.FileName <- executable
    info.UseShellExecute <- false
    for argument in arguments do
        info.ArgumentList.Add(argument)
    info

let runInherited executable arguments =
    use process = new Process()
    process.StartInfo <- createStartInfo executable arguments
    if not (process.Start()) then
        failwithf "Could not start %s" executable
    process.WaitForExit()
    process.ExitCode

let runCapture executable arguments =
    use process = new Process()
    process.StartInfo <- createStartInfo executable arguments
    process.StartInfo.RedirectStandardOutput <- true
    if not (process.Start()) then
        failwithf "Could not start %s" executable
    let output = process.StandardOutput.ReadToEnd()
    process.WaitForExit()
    process.ExitCode, output

let isExecutable path =
    if not (File.Exists(path)) then
        false
    elif OperatingSystem.IsWindows() then
        true
    else
        try
            let mode = File.GetUnixFileMode(path)
            let executableBits =
                UnixFileMode.UserExecute
                ||| UnixFileMode.GroupExecute
                ||| UnixFileMode.OtherExecute
            (mode &&& executableBits) <> enum<UnixFileMode> 0
        with _ ->
            false

let commandExists command =
    let path = Environment.GetEnvironmentVariable("PATH") |> Option.ofObj |> Option.defaultValue ""
    let extensions =
        if OperatingSystem.IsWindows() then
            let pathExt =
                Environment.GetEnvironmentVariable("PATHEXT")
                |> Option.ofObj
                |> Option.defaultValue ".COM;.EXE;.BAT;.CMD"
            pathExt.Split(';', StringSplitOptions.RemoveEmptyEntries)
        else
            [| "" |]

    path.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries)
    |> Array.exists (fun directory ->
        extensions
        |> Array.exists (fun extension ->
            let candidate =
                if OperatingSystem.IsWindows() && Path.GetExtension(command) <> "" then
                    Path.Combine(directory, command)
                else
                    Path.Combine(directory, command + extension)
            isExecutable candidate))

let runInstallerPipeline url =
    use curl = new Process()
    curl.StartInfo <- createStartInfo "curl" [ "-fsSL"; url ]
    curl.StartInfo.RedirectStandardOutput <- true

    use bash = new Process()
    bash.StartInfo <- createStartInfo "bash" []
    bash.StartInfo.RedirectStandardInput <- true

    if not (curl.Start()) then
        failwith "Could not start curl"
    if not (bash.Start()) then
        curl.Kill(true)
        failwith "Could not start bash"

    let copyTask =
        curl.StandardOutput.BaseStream.CopyToAsync(bash.StandardInput.BaseStream)

    try
        copyTask.GetAwaiter().GetResult()
    with _ ->
        ()

    try
        bash.StandardInput.Close()
    with _ ->
        ()

    curl.WaitForExit()
    bash.WaitForExit()

    if bash.ExitCode <> 0 then bash.ExitCode
    else curl.ExitCode

let runSourcedFunction helperPath functionName arguments captureOutput =
    let command = sprintf "source \"$1\"; shift; %s \"$@\"" functionName
    let processArguments =
        [| "-c"; command; "_"; helperPath |] |> Array.append (Array.append [||] arguments)

    if captureOutput then
        runCapture "bash" processArguments
    else
        runInherited "bash" processArguments, ""

[<EntryPoint>]
let main _ =
    try
        let installUrl = valueOrDefault "OPENCLAW_INSTALL_URL" "https://openclaw.bot/install.sh"
        let packageName = valueOrDefault "OPENCLAW_INSTALL_PACKAGE" "openclaw"

        let argv0 = Environment.GetCommandLineArgs()[0]
        let scriptDirectory = Path.GetDirectoryName(Path.GetFullPath(argv0))
        let helperPath =
            Path.GetFullPath(
                Path.Combine(scriptDirectory, "..", "install-sh-common", "cli-verify.sh")
            )

        printfn "==> Pre-flight: ensure git absent"
        if commandExists "git" then
            eprintfn "git is present unexpectedly"
            1
        else
            printfn "==> Pre-flight: ensure supported Node is already present"

            let nodeCheck =
                "const version = process.versions.node.split(\".\").map(Number);\n" +
                "const ok =\n" +
                "  version.length >= 2 &&\n" +
                "  (version[0] > 22 || (version[0] === 22 && version[1] >= 16));\n" +
                "if (!ok) {\n" +
                "  process.stderr.write(`unsupported node ${process.versions.node}\\n`);\n" +
                "  process.exit(1);\n" +
                "}\n"

            let nodeExitCode = runInherited "node" [| "-e"; nodeCheck |]
            if nodeExitCode <> 0 then
                nodeExitCode
            elif not (commandExists "npm") then
                1
            else
                printfn "==> Run installer (non-root user)"
                let installerExitCode = runInstallerPipeline installUrl

                if installerExitCode <> 0 then
                    installerExitCode
                else
                    let home =
                        match Environment.GetEnvironmentVariable("HOME") with
                        | null -> failwith "HOME is not set"
                        | value -> value

                    let oldPath =
                        Environment.GetEnvironmentVariable("PATH")
                        |> Option.ofObj
                        |> Option.defaultValue ""
                    Environment.SetEnvironmentVariable(
                        "PATH",
                        Path.Combine(home, ".npm-global", "bin") + Path.PathSeparator.ToString() + oldPath
                    )

                    printfn "==> Verify git installed"
                    if not (commandExists "git") then
                        1
                    else
                        let expectedVersion = valueOrDefault "OPENCLAW_INSTALL_EXPECT_VERSION" ""

                        let latestVersion =
                            if expectedVersion <> "" then
                                Some expectedVersion
                            else
                                let exitCode, output =
                                    runSourcedFunction helperPath "quiet_npm" [| "view"; packageName; "version" |] true
                                if exitCode = 0 then
                                    Some(output.TrimEnd([| '\r'; '\n' |]))
                                else
                                    None

                        match latestVersion with
                        | None -> 1
                        | Some version ->
                            printfn "==> Verify CLI installed"
                            let exitCode, _ =
                                runSourcedFunction helperPath "verify_installed_cli" [| packageName; version |] false
                            if exitCode <> 0 then
                                exitCode
                            else
                                printfn "OK"
                                0
    with error ->
        eprintfn "%s" error.Message
        1
