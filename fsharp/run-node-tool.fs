// abstraction-provenance: {"artifact_sha256": "27d20a589a2ba95fee420455201c66d408f35f1a10eca8a0a94400c70bee3827", "source_sha256": "2e30e37c8dd05323768a506ca310c757e28b7cd03f08b931e92e71c5224d7e9a", "target_language": "fsharp"}
// run-node-tool.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pre-commit/run-node-tool.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

let findCommand (command: string) =
    let pathValue = Environment.GetEnvironmentVariable("PATH")
    if String.IsNullOrEmpty(pathValue) then
        None
    else
        let extensions =
            if OperatingSystem.IsWindows() then
                let pathExt = Environment.GetEnvironmentVariable("PATHEXT")
                if String.IsNullOrEmpty(pathExt) then [| ".EXE"; ".BAT"; ".CMD"; ".COM" |]
                else pathExt.Split(';', StringSplitOptions.RemoveEmptyEntries)
            else
                [| "" |]

        pathValue.Split(Path.PathSeparator, StringSplitOptions.None)
        |> Array.tryPick (fun directory ->
            let directory = if String.IsNullOrEmpty(directory) then Directory.GetCurrentDirectory() else directory
            extensions
            |> Array.tryPick (fun extension ->
                let candidate =
                    if OperatingSystem.IsWindows() && String.IsNullOrEmpty(Path.GetExtension(command)) then
                        Path.Combine(directory, command + extension)
                    else
                        Path.Combine(directory, command)

                if File.Exists(candidate) then Some candidate else None))

let run (command: string) (arguments: string array) =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- command
    startInfo.UseShellExecute <- false
    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    use process = new Process()
    process.StartInfo <- startInfo
    if process.Start() then
        process.WaitForExit()
        process.ExitCode
    else
        1

let main () =
    let arguments = Environment.GetCommandLineArgs() |> Array.skip 1

    if arguments.Length < 1 then
        Console.Error.WriteLine("usage: run-node-tool.sh <tool> [args...]")
        2
    else
        let tool = arguments.[0]
        let toolArguments = arguments.[1..]
        let rootDir = Path.GetFullPath(Path.Combine(__SOURCE_DIRECTORY__, "..", ".."))

        let hasPnpmLock = File.Exists(Path.Combine(rootDir, "pnpm-lock.yaml"))
        let hasBunLock =
            File.Exists(Path.Combine(rootDir, "bun.lockb"))
            || File.Exists(Path.Combine(rootDir, "bun.lock"))

        let selected =
            if hasPnpmLock && findCommand "pnpm" |> Option.isSome then
                Some("pnpm", Array.concat [ [| "exec"; tool |]; toolArguments ])
            elif hasBunLock && findCommand "bun" |> Option.isSome then
                Some("bunx", Array.concat [ [| "--bun"; tool |]; toolArguments ])
            elif findCommand "npm" |> Option.isSome then
                Some("npm", Array.concat [ [| "exec"; "--"; tool |]; toolArguments ])
            elif findCommand "npx" |> Option.isSome then
                Some("npx", Array.append [| tool |] toolArguments)
            else
                None

        match selected with
        | Some(command, commandArguments) -> run command commandArguments
        | None ->
            Console.Error.WriteLine("Missing package manager: pnpm, bun, or npm required.")
            1

main () |> Environment.Exit
