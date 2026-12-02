// abstraction-provenance: {"artifact_sha256": "8a0b6d9a94d71667a1dd00a71b7e7b15a1ea9d0cd8ce1dedf374a8ffaff04d9c", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "fsharp"}
// GatewayConnector.java — portiert nach fsharp
// Quelle: java, OpenClaw@main:examples/GatewayConnector.java
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.Net.Http
open System.Threading.Tasks

type GatewayConnector(baseUrl: string) =
    let client = new HttpClient()
    
    do
        client.Timeout <- TimeSpan.FromSeconds(5.0)
        
    member this.CheckHealth() : Task<int> =
        async {
            use request = new HttpRequestMessage(HttpMethod.Get, baseUrl + "/health")
            request.Headers.Add("Connection", "close")
            let! response = client.SendAsync(request) |> Async.AwaitTask
            return (int)response.StatusCode
        } |> Async.StartAsTask

module Program =
    [<EntryPoint>]
    let main args =
        let url = if args.Length > 0 then args.[0] else "http://localhost:8080"
        try
            let connector = GatewayConnector(url)
            let statusCode = connector.CheckHealth().Result
            printfn "Gateway %s -> HTTP %d" url statusCode
            0
        with
        | ex ->
            eprintfn "Error checking gateway health: %s" ex.Message
            1
