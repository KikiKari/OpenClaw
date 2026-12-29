// abstraction-provenance: {"artifact_sha256": "11bc8015413d04c3b954c9d29f30e970177b95fd334fb776f24813d6e7dc5d61", "source_sha256": "2516612af0a0435eb92af19fa6d322dbf03b3c95168e1f623ea14087f9e79413", "target_language": "fsharp"}
// run-vitest.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module RunVitest

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Runtime.InteropServices
open System.Text
open System.Threading.Tasks

[<DllImport("libc", SetLastError = true)>]
extern int private kill(int pid, int signal)

[<DllImport("libc")>]
extern int private getpid()

type VitestSpawnParams =
    {
        Env: IReadOnlyDictionary<string, string>
        Detached: bool
        Stdio: string list
    }

let private truthyEnvValues = Set.ofList [ "1"; "true"; "yes"; "on" ]
let private suppressedVitestStderrPatterns = [ "[PLUGIN_TIMINGS] Warning:" ]

let private processEnvironment () =
    let values = Dictionary<string, string>(StringComparer.Ordinal)
    for entry in Environment.GetEnvironmentVariables().Keys do
        let key = string entry
        let value = Environment.GetEnvironmentVariable(key)
        if not (isNull value) then
            values[key] <- value
    values :> IReadOnlyDictionary<string, string>

let private isTruthyEnvValue (value: string) =
    if isNull value then
        false
    else
        truthyEnvValues.Contains(value.Trim().ToLowerInvariant())

let resolveVitestNodeArgs (env: IReadOnlyDictionary<string, string>) =
    match env.TryGetValue("OPENCLAW_VITEST_ENABLE_MAGLEV") with
    | true, value when isTruthyEnvValue value -> []
    | _ -> [ "--no-maglev" ]

let resolveVitestCliEntry () =
    let startInfo = ProcessStartInfo("node")
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.ArgumentList.Add("-p")
    startInfo.ArgumentList.Add("require.resolve('vitest/package.json')")

    use process = new Process(StartInfo = startInfo)
    if not (process.Start()) then
        failwith "Unable to start node to resolve the Vitest CLI entry."

    let output = process.StandardOutput.ReadToEnd()
    let error = process.StandardError.ReadToEnd()
    process.WaitForExit()

    if process.ExitCode <> 0 then
        failwith (if String.IsNullOrWhiteSpace(error) then "Unable to resolve vitest/package.json." else error.Trim())

    Path.Combine(Path.GetDirectoryName(output.Trim()), "vitest.mjs")

let shouldUseDetachedVitestProcessGroup (platform: string) =
    not (String.Equals(platform, "win32", StringComparison.OrdinalIgnoreCase))

let resolveVitestSpawnParams
    (env: IReadOnlyDictionary<string, string>)
    (platform: string)
    =
    {
        Env = env
        Detached = shouldUseDetachedVitestProcessGroup platform
        Stdio = [ "inherit"; "pipe"; "pipe" ]
    }

let shouldSuppressVitestStderrLine (line: string) =
    suppressedVitestStderrPatterns
    |> List.exists (fun pattern -> line.Contains(pattern, StringComparison.Ordinal))

let private forwardVitestOutput
    (stream: Stream)
    (target: TextWriter)
    (shouldSuppressLine: string -> bool)
    =
    task {
        use reader = new StreamReader(stream, UTF8Encoding(false), true, 4096, true)
        let buffer = Array.zeroCreate<char> 4096
        let mutable pending = ""
        let mutable reading = true

        while reading do
            let! count = reader.ReadAsync(buffer.AsMemory(0, buffer.Length))
            if count = 0 then
                reading <- false
            else
                pending <- pending + String(buffer, 0, count)
                let mutable newlineIndex = pending.IndexOf('\n')
                while newlineIndex >= 0 do
                    let line = pending.Substring(0, newlineIndex + 1)
                    pending <- pending.Substring(newlineIndex + 1)
                    if not (shouldSuppressLine line) then
                        do! target.WriteAsync(line)
                    newlineIndex <- pending.IndexOf('\n')

        if pending.Length > 0 && not (shouldSuppressLine pending) then
            do! target.WriteAsync(pending)

        do! target.FlushAsync()
    }

let private tryKillProcessGroup (process: Process) (detached: bool) =
    try
        if not process.HasExited then
            if detached && not (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) then
                let _ = kill(-process.Id, 9)
                ()
            else
                process.Kill(true)
    with _ ->
        ()

let private spawnPnpmRunner
    (pnpmArgs: string list)
    (spawnParams: VitestSpawnParams)
    =
    let startInfo = ProcessStartInfo("pnpm")
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true

    startInfo.Environment.Clear()
    for KeyValue(key, value) in spawnParams.Env do
        startInfo.Environment[key] <- value

    let actualArgs =
        if spawnParams.Detached && not (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) then
            [ "setsid" ] @ pnpmArgs
        else
            pnpmArgs

    for argument in actualArgs do
        startInfo.ArgumentList.Add(argument)

    let child = new Process(StartInfo = startInfo)
    if not (child.Start()) then
        child.Dispose()
        failwith "Unable to start the pnpm runner."
    child

let private signalNumberFromExitCode exitCode =
    match exitCode with
    | 129 -> Some 1
    | 130 -> Some 2
    | 131 -> Some 3
    | 137 -> Some 9
    | 143 -> Some 15
    | _ -> None

let private main (argv: string array) (env: IReadOnlyDictionary<string, string>) =
    task {
        if argv.Length = 0 then
            Console.Error.WriteLine("usage: node scripts/run-vitest.mjs <vitest args...>")
            return 1
        else
            let platform =
                if RuntimeInformation.IsOSPlatform(OSPlatform.Windows) then "win32"
                elif RuntimeInformation.IsOSPlatform(OSPlatform.OSX) then "darwin"
                else "linux"

            let spawnParams = resolveVitestSpawnParams env platform
            let pnpmArgs =
                [ "exec"; "node" ]
                @ resolveVitestNodeArgs env
                @ [ resolveVitestCliEntry() ]
                @ Array.toList argv

            use child = spawnPnpmRunner pnpmArgs spawnParams
            let cleanup () = tryKillProcessGroup child spawnParams.Detached

            let cancelHandler =
                ConsoleCancelEventHandler(fun _ eventArgs ->
                    cleanup ()
                    eventArgs.Cancel <- false)

            Console.CancelKeyPress.AddHandler(cancelHandler)

            let registrations = ResizeArray<IDisposable>()
            if not (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) then
                try
                    registrations.Add(
                        PosixSignalRegistration.Create(
                            PosixSignal.SIGINT,
                            fun context ->
                                cleanup ()
                                context.Cancel <- false
                        )
                    )
                    registrations.Add(
                        PosixSignalRegistration.Create(
                            PosixSignal.SIGTERM,
                            fun context ->
                                cleanup ()
                                context.Cancel <- false
                        )
                    )
                with _ ->
                    ()

            let stdoutTask = forwardVitestOutput child.StandardOutput.BaseStream Console.Out (fun _ -> false)
            let stderrTask =
                forwardVitestOutput
                    child.StandardError.BaseStream
                    Console.Error
                    shouldSuppressVitestStderrLine

            try
                do! child.WaitForExitAsync()
                do! Task.WhenAll(stdoutTask, stderrTask)

                Console.CancelKeyPress.RemoveHandler(cancelHandler)
                for registration in registrations do
                    registration.Dispose()

                match signalNumberFromExitCode child.ExitCode with
                | Some signal when not (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) ->
                    let _ = kill(getpid(), signal)
                    return child.ExitCode
                | _ ->
                    return child.ExitCode
            with error ->
                cleanup ()
                Console.CancelKeyPress.RemoveHandler(cancelHandler)
                for registration in registrations do
                    registration.Dispose()
                Console.Error.WriteLine(error)
                return 1
    }

[<EntryPoint>]
let mainEntry argv =
    let env = processEnvironment ()
    main argv env
        .GetAwaiter()
        .GetResult()
