// abstraction-provenance: {"artifact_sha256": "3307398b1238e3acaffb91f15deb22eadd30d7e6f5343c3b81f786110f7f790a", "source_sha256": "ce0f93167c11e62f243a62f6a5af39094d3ac2aa1e3580b3b497c5c2a95b332b", "target_language": "fsharp"}
// qr-import-docker.sh — portiert nach fsharp
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/qr-import-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module QRImportDocker =
    open DockerE2eLogs in

    let rootDir =
        Directory.current
        |> Path.dirname
        |> Path.dirname
        |> Path.dirname
        |> Path.normalize

    let image_name =
        match
            Environment.getEnvVar "OPENCLAW_QR_SMOKE_IMAGE"
            |> Option.defaultValue "openclaw-qr-smoke"
        with
        | Some value -> value
        | None -> "openclaw-qr-smoke"

    let buildImage () =
        printfn "Building Docker image..."
        runLogged "qr-import-build"
        (
            "docker build"
            |> DockerCommand
            |> DockerCommand.addArg "-t" image_name
            |> DockerCommand.addArg "-f" (Path.combine rootDir "scripts" "e2e" "Dockerfile.qr-import")
            |> DockerCommand.addArg rootDir
        )

    let runSmoke () =
        printfn "Running qrcode-terminal import smoke..."
        runLogged "qr-import-run"
        (
            "docker run"
            |> DockerCommand
            |> DockerCommand.addFlag "-rm"
            |> DockerCommand.addFlag "-t"
            |> DockerCommand.addArg image_name
            |> DockerCommand.addArg "node"
            |> DockerCommand.addArg
                (
                    "node -e \"import('qrcode-terminal').then((m)=>m.default.generate('qr-smoke',{small:true}))\""
                    |> String.replace "\"" "\\\""
                )
        )

    let runAll () =
        buildImage()
        runSmoke()

    runAll()
