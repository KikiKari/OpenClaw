// abstraction-provenance: {"artifact_sha256": "230ab50e15d14c66c2139f6cccdcc9d55432289edbb0c520283f2fae4d7c8278", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "fsharp"}
// Update-ModelChains.ps1 — portiert nach fsharp
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO
open System.Net.Http
open System.Text
open Newtonsoft.Json

[<EntryPoint>]
let main _ =
    // Set strict mode equivalent: throw on null reference, etc.
    let errorActionPreference = "Stop"

    let revision = "b75cb5653e29c7af7532473274d024e3f095a616"
    let expectedHash = "ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea"
    let directory = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "AbstractionManager", "model-chains")
    Directory.CreateDirectory(directory) |> ignore

    let updaterPath = Path.Combine(directory, "update-model-chains.py")

    use client = new HttpClient()
    let url = $"https://raw.githubusercontent.com/KikiKari/OpenClaw/{revision}/abstraction-manager/container/update-model-chains.py"
    let! bytes = client.GetByteArrayAsync(url)
    File.WriteAllBytes(updaterPath, bytes)

    let actualHash = 
        use sha256 = System.Security.Cryptography.SHA256.Create()
        let hashBytes = sha256.ComputeHash(File.ReadAllBytes(updaterPath))
        BitConverter.ToString(hashBytes).Replace("-", "").ToLowerInvariant()

    if actualHash <> expectedHash then
        raise (Exception("Updater checksum mismatch."))

    let docker args =
        let psi = ProcessStartInfo("docker", String.Join(" ", args))
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        psi.UseShellExecute <- false
        psi.CreateNoWindow <- true
        use p = Process.Start(psi)
        let output = p.StandardOutput.ReadToEnd()
        let error = p.StandardError.ReadToEnd()
        p.WaitForExit()
        if p.ExitCode <> 0 then
            raise (Exception($"Docker failed: {String.Join(" ", args)}\n{error}"))
        output

    let targets = [|"openclaw-node"; "abstractions-manager"|]
    let containers = ref Map.empty

    // First pass: validate containers and copy updater
    for name in targets do
        let inspectOutput = docker ["inspect"; name]
        let! info = JsonConvert.DeserializeObjectAsync<obj[]>(inspectOutput)
        let info = info.[0]
        let state = info?State?Running |> unbox<bool>
        if not state then
            raise (Exception($"{name} is not running. Start the existing container and rerun."))

        let pythonPath = 
            let result = docker ["exec"; name; "sh"; "-c"; "command -v python3 || command -v python"]
            if String.IsNullOrEmpty(result) then
                raise (Exception($"No Python in {name}; nothing has been changed."))
            result.Trim().Split('\n') |> Array.head

        containers := !containers.Add(name, 
            { Info = info; Python = pythonPath })

        // Copy updater to container
        docker ["cp"; updaterPath; $"{name}:/tmp/update-model-chains.py"] |> ignore

        // Validate container
        docker ["exec"; "--user"; "0"; name; pythonPath; "/tmp/update-model-chains.py"] |> ignore

    // Second pass: apply updates and build images
    for name in targets do
        let containerInfo = !containers.[name]
        let info = containerInfo.Info
        let python = containerInfo.Python

        // Apply update
        docker ["exec"; "--user"; "0"; name; python; "/tmp/update-model-chains.py"; "--apply"] |> ignore

        let reportPath = Path.Combine(directory, $"{name}-models.json")
        docker ["cp"; $"{name}:/tmp/abstraction-model-update.json"; reportPath] |> ignore

        let reportJson = File.ReadAllText(reportPath)
        let report = JsonConvert.DeserializeObject<obj[]>(reportJson)

        let buildDir = Path.Combine(directory, $"{name}-image")
        Directory.CreateDirectory(buildDir) |> ignore

        let dockerfileLines = ref ["FROM " + (info?Image |> unbox<string>)]

        let mutable index = 0
        for file in report do
            let file = unbox<obj> file
            let backupPath = file?backup |> unbox<string>
            let path = file?path |> unbox<string>
            let uid = file?uid |> unbox<int>
            let gid = file?gid |> unbox<int>
            let mode = file?mode |> unbox<string>

            if not (String.IsNullOrEmpty(backupPath)) then
                let backupLocalPath = Path.Combine(directory, $"{name}-backup-{index}.py")
                docker ["cp"; $"{name}:{backupPath}"; backupLocalPath] |> ignore

            let mounted = 
                let mounts = info?Mounts |> unbox<obj[]>
                Array.exists (fun m ->
                    let dest = m?Destination |> unbox<string>
                    path = dest || path.StartsWith(dest.TrimEnd('/') + "/")
                ) mounts

            if not mounted then
                let localName = $"model-{index}.py"
                let localPath = Path.Combine(buildDir, localName)
                docker ["cp"; $"{name}:{path}"; localPath] |> ignore
                let copyPaths = JsonConvert.SerializeObject([| localName; path |], Formatting.None)
                dockerfileLines := !dockerfileLines @ [ $"COPY --chown={uid}:{gid} --chmod={mode} {copyPaths}" ]

            index <- index + 1

        if !dockerfileLines.Length > 1 then
            let imageTag = $"local/{name}:model-chains-{expectedHash.Substring(0, 12)}"
            let dockerfilePath = Path.Combine(buildDir, "Dockerfile")
            File.WriteAllLines(dockerfilePath, !dockerfileLines, UTF8Encoding(false))
            docker ["build"; "--pull=false"; "--tag"; imageTag; buildDir] |> ignore
            printfn "Image for future recreation: %s" imageTag
            printfn "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated."

        // Recheck before restart
        let idleExitCode = 
            let psi = ProcessStartInfo("docker", $"exec --user 0 {name} {python} /tmp/update-model-chains.py --idle")
            psi.UseShellExecute <- false
            psi.CreateNoWindow <- true
            use p = Process.Start(psi)
            p.WaitForExit()
            p.ExitCode

        if idleExitCode = 0 then
            docker ["restart"; "--timeout"; "30"; name] |> ignore
        elif idleExitCode = 3 then
            printfn "%s has active work; it will load the updated Python modules on its next worker/manager process. No restart performed." name
        else
            raise (Exception($"Could not recheck {name} before restart."))

        docker ["exec"; "--user"; "0"; name; python; "/tmp/update-model-chains.py"] |> ignore

    // Third pass: smoke tests
    for name in targets do
        let python = !containers.[name].Python
        docker ["exec"; "--user"; "0"; name; python; "/tmp/update-model-chains.py"; "--smoke"] |> ignore

    printfn "Reports: %s" directory
    printfn "No model weights were removed. The Windows Companion app was not modified."

    0
