// abstraction-provenance: {"artifact_sha256": "e91136172e10095131f99164fdba99192b88b936b306d98cb56c1c7ba59e58ab", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "fsharp"}
// abstractions-manager-cron.sh — portiert nach fsharp
// Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Text

let private loadEnvironment () =
    let tempPath = Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString("N"))
    Environment.SetEnvironmentVariable("PATH", "/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin")

    let startInfo = ProcessStartInfo("/usr/bin/bash")
    startInfo.UseShellExecute <- false
    startInfo.ArgumentList.Add("-c")
    startInfo.ArgumentList.Add(
        "set -eo pipefail; export PATH=\"/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin\"; set -a; . /home/openclaw/.openclaw/.env; set +a; /usr/bin/env -0 > \"$1\""
    )
    startInfo.ArgumentList.Add("_")
    startInfo.ArgumentList.Add(tempPath)

    try
        use process = new Process()
        process.StartInfo <- startInfo

        if not (process.Start()) then
            1, None
        else
            process.WaitForExit()
            let exitCode = process.ExitCode

            if exitCode <> 0 || not (File.Exists(tempPath)) then
                exitCode, None
            else
                let bytes = File.ReadAllBytes(tempPath)
                let entries = ResizeArray<string>()

                let mutable start = 0
                for index in 0 .. bytes.Length - 1 do
                    if bytes.[index] = 0uy then
                        if index > start then
                            entries.Add(Encoding.UTF8.GetString(bytes, start, index - start))
                        start <- index + 1

                if start < bytes.Length then
                    entries.Add(Encoding.UTF8.GetString(bytes, start, bytes.Length - start))

                Some(entries.ToArray()) |> fun environment -> 0, environment
    finally
        if File.Exists(tempPath) then
            File.Delete(tempPath)

let private applyEnvironment (entries: string array) =
    let existing = Environment.GetEnvironmentVariables()

    for key in existing.Keys do
        Environment.SetEnvironmentVariable(string key, null)

    for entry in entries do
        let separator = entry.IndexOf('=')
        if separator > 0 then
            let name = entry.Substring(0, separator)
            let value = entry.Substring(separator + 1)
            Environment.SetEnvironmentVariable(name, value)

let private run(args: string array) =
    let startInfo = ProcessStartInfo("/usr/bin/flock")
    startInfo.UseShellExecute <- false
    startInfo.ArgumentList.Add("--wait")
    startInfo.ArgumentList.Add("900")
    startInfo.ArgumentList.Add("/home/openclaw/.openclaw/locks/abstractions-manager.lock")
    startInfo.ArgumentList.Add("/usr/bin/python3")
    startInfo.ArgumentList.Add("/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py")

    for arg in args do
        startInfo.ArgumentList.Add(arg)

    use process = new Process()
    process.StartInfo <- startInfo

    if process.Start() then
        process.WaitForExit()
        process.ExitCode
    else
        1

[<EntryPoint>]
let main args =
    let sourceExitCode, environment = loadEnvironment ()

    match environment with
    | None -> sourceExitCode
    | Some entries ->
        applyEnvironment entries

        let apiKey = Environment.GetEnvironmentVariable("OPENROUTER_API_KEY")
        if String.IsNullOrEmpty(apiKey) then
            Console.Error.WriteLine("OPENROUTER_API_KEY fehlt")
            1
        else
            let githubToken =
                let first = Environment.GetEnvironmentVariable("GITHUB_TOKEN")
                let second = Environment.GetEnvironmentVariable("GH_TOKEN")
                let third = Environment.GetEnvironmentVariable("GH_ACCESS_TOKEN")

                if not (String.IsNullOrEmpty(first)) then first
                elif not (String.IsNullOrEmpty(second)) then second
                elif not (String.IsNullOrEmpty(third)) then third
                else ""

            Environment.SetEnvironmentVariable("GITHUB_TOKEN", githubToken)
            run args
