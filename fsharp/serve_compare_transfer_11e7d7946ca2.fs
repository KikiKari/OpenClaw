// abstraction-provenance: {"artifact_sha256": "7570c611fcd036bb3c8731a7b5cdda92fd2fd93f36afda4e811ddc93c5332350", "source_sha256": "d5eb18db536b690023fd61c3dfa4d99f899ec602247f48fb044c53baebb78556", "target_language": "fsharp"}
// serve_compare_transfer.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/serve_compare_transfer.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Net
open System.Net.Sockets
open System.Threading.Tasks
open Microsoft.AspNetCore.Builder
open Microsoft.AspNetCore.Hosting
open Microsoft.AspNetCore.StaticFiles
open Microsoft.Extensions.DependencyInjection
open Microsoft.Extensions.FileProviders

let compareDir = @"/home/openclaw/.openclaw/workspace/vscode/compare"
let transferDir = @"/home/openclaw/.openclaw/workspace/vscode/compare/transfer"
let hostIp = "152.53.145.65"
let port = 80
let selfPath = System.Reflection.Assembly.GetExecutingAssembly().Location.Replace("\\", "/")

[<EntryPoint>]
let main _ =
    let files =
        Directory.GetFiles(compareDir, "*", SearchOption.TopDirectoryOnly)
        |> Array.filter (fun f -> f.Replace("\\", "/") <> selfPath)
        |> Array.sort
        |> Array.map Path.GetFileName

    if files.Length = 0 then
        printfn "Keine Dateien in %s gefunden." compareDir
        exit 1

    printfn ""
    printfn "Bereitgestellte Dateien aus %s:" compareDir
    files |> Array.iter (printfn "- %s")

    printfn ""
    printfn "Copy/Paste auf anderem Gateway (Download nach %s):" transferDir
    files |> Array.iter (fun file ->
        printfn "curl -fL --retry 3 --connect-timeout 10 -o %s/%s http://%s:%d/%s" transferDir file hostIp port file
    )

    printfn ""
    printfn "Server auf Port %d aktiv. Beenden mit STRG+C." port
    printfn ""

    let webHostBuilder =
        WebHostBuilder()
            .UseKestrel(fun options ->
                options.Listen(IPAddress.Any, port)
            )
            .ConfigureServices(fun services ->
                services.AddDirectoryBrowser() |> ignore
            )
            .Configure(fun app ->
                app.UseStaticFiles(
                    StaticFileOptions(
                        FileProvider = new PhysicalFileProvider(compareDir),
                        RequestPath = ""
                    )
                )
                app.UseDirectoryBrowser(
                    DirectoryBrowserOptions(
                        FileProvider = new PhysicalFileProvider(compareDir),
                        RequestPath = ""
                    )
                )
            )
            .UseContentRoot(compareDir)

    let host = webHostBuilder.Build()
    host.Start()

    printfn "Drücken Sie [STRG+C], um den Server zu beenden..."
    let tcs = new TaskCompletionSource<obj>()
    let cancellationSource = new CancellationTokenSource()

    Console.CancelKeyPress |> Event.subscribe (fun _ ->
        cancellationSource.Cancel()
        tcs.SetResult(null)
    )

    tcs.Task.Wait(cancellationSource.Token) |> ignore
    0
