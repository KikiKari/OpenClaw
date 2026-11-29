// abstraction-provenance: {"artifact_sha256": "080f810821cd1d36a5b57a492e0065473c52d31e4d194f83603a7deb2b05801f", "source_sha256": "b0b2d14634c78d492d814989a9bf887ffef50ac058176565e0d55191bb8ac787", "target_language": "fsharp"}
// serve_compare_transfer.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway2:scripts/serve_compare_transfer.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Net
open System.Net.Sockets
open System.Threading.Tasks
open Microsoft.AspNetCore.Builder
open Microsoft.AspNetCore.Hosting
open Microsoft.AspNetCore.Http
open Microsoft.Extensions.Hosting

[<EntryPoint>]
let main args =
    let compareDir = @"/home/openclaw/.openclaw/workspace/vscode/compare"
    let transferDir = Path.Combine(compareDir, "transfer")
    let hostIp = "89.58.15.220"
    let port = 80
    let selfPath = System.Reflection.Assembly.GetExecutingAssembly().Location

    let files =
        Directory.GetFiles(compareDir, "*", SearchOption.TopDirectoryOnly)
        |> Array.filter (fun f -> f <> selfPath)
        |> Array.sort
        |> Array.toList

    if files.IsEmpty then
        printfn "Keine Dateien in %s gefunden." compareDir
        exit 1

    printfn ""
    printfn "Bereitgestellte Dateien aus %s:" compareDir
    files |> List.iter (fun f -> printfn "- %s" (Path.GetFileName f))

    printfn ""
    printfn "Copy/Paste auf anderem Gateway (Download nach %s):" transferDir
    files |> List.iter (fun f ->
        let file = Path.GetFileName f
        printfn "curl -fL --retry 3 --connect-timeout 10 -o %s/%s http://%s:%d/%s" transferDir file hostIp port file
    )

    printfn ""
    printfn "Server auf Port %d aktiv. Beenden mit STRG+C." port
    printfn ""

    // Starte HTTP-Server
    let hostBuilder = Host.CreateDefaultBuilder(args)
    let appBuilder = WebApplication.CreateBuilder(args)

    appBuilder.WebHost.UseKestrel(fun options ->
        options.Listen(IPAddress.Any, port)
    ) |> ignore

    let app = appBuilder.Build()

    app.UseRouting() |> ignore
    app.UseStaticFiles() |> ignore

    app.UseEndpoints(fun endpoints ->
        endpoints.MapGet("/{filename}", fun context ->
            let filename = context.Request.RouteValues.["filename"].ToString()
            let filePath = Path.Combine(compareDir, filename)
            if File.Exists(filePath) then
                context.Response.ContentType <- "application/octet-stream"
                context.Response.SendFileAsync(filePath) :> Task
            else
                context.Response.StatusCode <- 404
                Task.CompletedTask
        ) |> ignore
    ) |> ignore

    app.Run()

    0
