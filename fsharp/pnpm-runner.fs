// abstraction-provenance: {"artifact_sha256": "5688a652f3ffffd07b332289833461176bc54e188bfccb4a52859217b284bd17", "source_sha256": "fb6ed9879b8b20f3f0ab118add3b2694d84b495df99859368659cd9fedabf0d6", "target_language": "fsharp"}
// pnpm-runner.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/pnpm-runner.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

module WindowsCmdHelpers =
    // Placeholder for the missing function from windows-cmd-helpers.mjs
    // Assuming it builds a command line string for pnpm.cmd with arguments
    let buildCmdExeCommandLine (command: string) (args: string list) : string =
        let escapedArgs = 
            args 
            |> List.map (fun arg -> 
                if arg.Contains(" ") || arg.Contains("\"") || arg = String.Empty then
                    "\"" + arg.Replace("\"", "\"\"") + "\""
                else arg)
        String.Join(" ", command :: escapedArgs)

let isPnpmExecPath (value: string) : bool =
    let basename = Path.GetFileNameWithoutExtension(value).ToLowerInvariant()
    let extension = Path.GetExtension(value).ToLowerInvariant()
    let baseNameWithExt = basename + extension
    System.Text.RegularExpressions.Regex.IsMatch(baseNameWithExt, @"^pnpm(?:-cli)?(?:\.(?:c?js|cmd|exe))?$")

let resolvePnpmRunner ?(params: (string * obj) list) = 
    let paramsDict = 
        params 
        |> Option.defaultValue [] 
        |> Map.ofList

    let pnpmArgs = 
        paramsDict 
        |> Map.tryFind "pnpmArgs" 
        |> Option.defaultValue [] 
        |> unbox<string list>

    let nodeArgs = 
        paramsDict 
        |> Map.tryFind "nodeArgs" 
        |> Option.defaultValue [] 
        |> unbox<string list>

    let npmExecPath = 
        paramsDict 
        |> Map.tryFind "npmExecPath" 
        |> Option.defaultValue (Environment.GetEnvironmentVariable "npm_execpath")
        |> Option.defaultValue String.Empty

    let nodeExecPath = 
        paramsDict 
        |> Map.tryFind "nodeExecPath" 
        |> Option.defaultValue (Process.GetCurrentProcess().MainModule.FileName)

    let platform = 
        paramsDict 
        |> Map.tryFind "platform" 
        |> Option.defaultValue Environment.OSVersion.Platform.ToString().ToLower()

    let comSpec = 
        paramsDict 
        |> Map.tryFind "comSpec" 
        |> Option.defaultValue (Environment.GetEnvironmentVariable "ComSpec")
        |> Option.defaultValue "cmd.exe"

    if String.IsNullOrEmpty(npmExecPath) |> not && isPnpmExecPath npmExecPath then
        {|
            command = nodeExecPath
            args = nodeArgs @ npmExecPath :: pnpmArgs
            shell = false
        |}
    elif platform = "win32" || platform = "win" then
        {|
            command = comSpec
            args = ["/d"; "/s"; "/c"; WindowsCmdHelpers.buildCmdExeCommandLine "pnpm.cmd" pnpmArgs]
            shell = false
            windowsVerbatimArguments = true
        |}
    else
        {|
            command = "pnpm"
            args = pnpmArgs
            shell = false
        |}

let createPnpmRunnerSpawnSpec ?(params: (string * obj) list) =
    let runner = resolvePnpmRunner params
    let cwd = 
        params 
        |> Option.defaultValue [] 
        |> Map.ofList 
        |> Map.tryFind "cwd" 
        |> Option.defaultValue Directory.GetCurrentDirectory()
        |> unbox<string>

    let detached = 
        params 
        |> Option.defaultValue [] 
        |> Map.ofList 
        |> Map.tryFind "detached" 
        |> Option.defaultValue false 
        |> unbox<bool>

    let stdio = 
        params 
        |> Option.defaultValue [] 
        |> Map.ofList 
        |> Map.tryFind "stdio" 
        |> Option.defaultValue "inherit" 
        |> unbox<string>

    let env = 
        params 
        |> Option.defaultValue [] 
        |> Map.ofList 
        |> Map.tryFind "env" 
        |> Option.defaultValue (Process.GetCurrentProcess().StartInfo.Environment)

    {|
        command = runner.command
        args = runner.args
        options = 
            {|
                cwd = cwd
                detached = detached
                stdio = stdio
                env = env
                shell = runner.shell
                windowsVerbatimArguments = runner.windowsVerbatimArguments
            |}
    |}

let spawnPnpmRunner ?(params: (string * obj) list) =
    let spawnSpec = createPnpmRunnerSpawnSpec params
    let psi = ProcessStartInfo()
    psi.FileName <- spawnSpec.command
    psi.Arguments <- String.Join(" ", spawnSpec.args)
    psi.WorkingDirectory <- spawnSpec.options.cwd
    psi.UseShellExecute <- false
    psi.RedirectStandardInput <- spawnSpec.options.stdio = "pipe"
    psi.RedirectStandardOutput <- spawnSpec.options.stdio = "pipe"
    psi.RedirectStandardError <- spawnSpec.options.stdio = "pipe"
    psi.CreateNoWindow <- true
    psi.Environment.["PATH"] <- Environment.GetEnvironmentVariable("PATH")
    if spawnSpec.options.windowsVerbatimArguments then
        psi.ArgumentList.AddRange(spawnSpec.args)
        psi.UseShellExecute <- false
        psi.RedirectStandardInput <- spawnSpec.options.stdio = "pipe"
        psi.RedirectStandardOutput <- spawnSpec.options.stdio = "pipe"
        psi.RedirectStandardError <- spawnSpec.options.stdio = "pipe"
        psi.CreateNoWindow <- true
        psi.Environment.["PATH"] <- Environment.GetEnvironmentVariable("PATH")
    Process.Start(psi)
