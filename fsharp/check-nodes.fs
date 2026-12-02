// abstraction-provenance: {"artifact_sha256": "a3f4dfd9a051e1ef95a9b8bdbb048a81db6227a9dcbabf4b586603f930cf2c10", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "fsharp"}
// check-nodes.ps1 — portiert nach fsharp
// Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.Net.Http
open System.Threading

let checkNodes (nodes: string[]) (timeoutSeconds: int) =
    use client = new HttpClient()
    client.Timeout <- TimeSpan.FromSeconds(float timeoutSeconds)

    for node in nodes do
        try
            let! response = client.GetAsync($"{node}/health") |> Async.AwaitTask
            let statusCode = int response.StatusCode
            Console.ForegroundColor <- ConsoleColor.Green
            printfn $"OK   {node} -> {statusCode}"
            Console.ResetColor()
        with
        | ex ->
            Console.ForegroundColor <- ConsoleColor.Red
            printfn $"FAIL {node} -> {ex.Message}"
            Console.ResetColor()

[<EntryPoint>]
let main argv =
    let nodes = 
        if argv.Length > 0 then 
            argv 
        else 
            [| "http://localhost:8080"; "http://localhost:8081" |]

    let timeoutSeconds = 5
    checkNodes nodes timeoutSeconds
    0
