// abstraction-provenance: {"artifact_sha256": "aa703ff955714957c16f91a78d4fe8c3bb14d13d941eda58b72312ae58c06c9f", "source_sha256": "f80a900286765830dfb91de220857506ed88663a8668786b6365aaac97d1846b", "target_language": "fsharp"}
// live-docker-stage.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/lib/live-docker-stage.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

module LiveDockerStage

open System
open System.Diagnostics
open System.IO
open System.Threading.Tasks

let private startProcess
    (executable: string)
    (arguments: string list)
    (workingDirectory: string option)
    (redirectStandardInput: bool)
    (redirectStandardOutput: bool)
    =
    let startInfo = ProcessStartInfo()
    startInfo.FileName <- executable
    startInfo.UseShellExecute <- false
    startInfo.RedirectStandardInput <- redirectStandardInput
    startInfo.RedirectStandardOutput <- redirectStandardOutput

    match workingDirectory with
    | Some directory -> startInfo.WorkingDirectory <- directory
    | None -> ()

    for argument in arguments do
        startInfo.ArgumentList.Add(argument)

    let process = new Process()
    process.StartInfo <- startInfo

    if not (process.Start()) then
        raise (InvalidOperationException(sprintf "Could not start %s" executable))

    process

let private copyTarPipeline (sourceDirectory: string) (destinationDirectory: string) (excludes: string list) =
    let sourceArguments =
        [ "-C"; sourceDirectory
          "--warning=no-file-changed"
          "--ignore-failed-read" ]
        @ (excludes |> List.collect (fun pattern -> [ "--exclude=" + pattern ]))
        @ [ "-cf"; "-"; "." ]

    use destination =
        startProcess
            "tar"
            [ "-C"; destinationDirectory; "-xf"; "-" ]
            None
            true
            false

    use source =
        startProcess
            "tar"
            sourceArguments
            None
            false
            true

    let copyTask =
        Task.Run(fun () ->
            try
                source.StandardOutput.BaseStream.CopyTo(destination.StandardInput.BaseStream)
            with
            | :? IOException -> ()
            | :? ObjectDisposedException -> ()

            try
                destination.StandardInput.Close()
            with _ ->
                ())

    source.WaitForExit()
    destination.WaitForExit()
    copyTask.GetAwaiter().GetResult()

    if destination.ExitCode > 1 then
        destination.ExitCode
    else
        0

let openclaw_live_stage_source_tree (destDir: string) =
    if isNull destDir then
        invalidArg "destDir" "destination directory required"

    let excludes =
        [ ".git"
          "node_modules"
          "dist"
          "ui/dist"
          "ui/node_modules"
          ".pnpm-store"
          ".tmp"
          ".tmp-precommit-venv"
          ".worktrees"
          "__openclaw_vitest__"
          "relay.sock"
          "*.sock"
          "*/*.sock"
          "apps/*/.build"
          "apps/*/*.bun-build"
          "apps/*/.gradle"
          "apps/*/.kotlin"
          "apps/*/build" ]

    copyTarPipeline "/src" destDir excludes

let openclaw_live_link_runtime_tree (destDir: string) =
    if isNull destDir then
        invalidArg "destDir" "destination directory required"

    Directory.CreateSymbolicLink(destDir + "/node_modules", "/app/node_modules") |> ignore
    Directory.CreateSymbolicLink(destDir + "/dist", "/app/dist") |> ignore

    if Directory.Exists("/app/dist-runtime/extensions") then
        Environment.SetEnvironmentVariable(
            "OPENCLAW_BUNDLED_PLUGINS_DIR",
            "/app/dist-runtime/extensions",
            EnvironmentVariableTarget.Process
        )
    elif Directory.Exists("/app/dist/extensions") then
        Environment.SetEnvironmentVariable(
            "OPENCLAW_BUNDLED_PLUGINS_DIR",
            "/app/dist/extensions",
            EnvironmentVariableTarget.Process
        )

    0

let openclaw_live_stage_state_dir (destDir: string) =
    if isNull destDir then
        invalidArg "destDir" "destination directory required"

    let home =
        match Environment.GetEnvironmentVariable("HOME") with
        | null -> ""
        | value -> value

    let sourceDir = home + "/.openclaw"
    Directory.CreateDirectory(destDir) |> ignore

    if Directory.Exists(sourceDir) then
        let excludes =
            [ "workspace"
              "sandboxes"
              "relay.sock"
              "*.sock"
              "*/*.sock" ]

        let status = copyTarPipeline sourceDir destDir excludes

        if status > 1 then
            status
        else
            try
                use chmod =
                    startProcess
                        "chmod"
                        [ "-R"; "u+rwX"; destDir ]
                        None
                        false
                        false

                chmod.WaitForExit()
            with _ ->
                ()

            let sourceWorkspace = sourceDir + "/workspace"
            let destinationWorkspace = destDir + "/workspace"

            if Directory.Exists(sourceWorkspace)
               && not (File.Exists(destinationWorkspace) || Directory.Exists(destinationWorkspace)) then
                Directory.CreateSymbolicLink(destinationWorkspace, sourceWorkspace) |> ignore

    Environment.SetEnvironmentVariable(
        "OPENCLAW_STATE_DIR",
        destDir,
        EnvironmentVariableTarget.Process
    )

    Environment.SetEnvironmentVariable(
        "OPENCLAW_CONFIG_PATH",
        destDir + "/openclaw.json",
        EnvironmentVariableTarget.Process
    )

    0

let openclaw_live_prepare_staged_config () =
    let configPath = Environment.GetEnvironmentVariable("OPENCLAW_CONFIG_PATH")

    if String.IsNullOrEmpty(configPath) || not (File.Exists(configPath)) then
        0
    else
        use process =
            startProcess
                "node"
                [ "--import"; "tsx"; "/src/scripts/live-docker-normalize-config.ts" ]
                (Some "/app")
                false
                false

        process.WaitForExit()
        process.ExitCode
