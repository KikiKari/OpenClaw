// abstraction-provenance: {"artifact_sha256": "94cdce3ad53958691de8d56fbb5878e3a8964578e22a4024e2e0b41839724d47", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "fsharp"}
// cluster-status.rb — portiert nach fsharp
// Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.Net.Http
open System.Threading.Tasks

let nodes = 
    match Environment.GetEnvironmentVariable("OPENCLAW_NODES") with
    | null -> "localhost:8080,localhost:8081".Split(',')
    | value -> value.Split(',')

let checkNode (httpClient: HttpClient) (node: string) =
    async {
        try
            let parts = node.Split(':')
            let host = parts.[0]
            let port = if parts.Length > 1 then parts.[1] else "8080"
            let url = sprintf "http://%s:%s/health" host port
            
            use! response = httpClient.GetAsync(url) |> Async.AwaitTask
            let statusCode = int response.StatusCode
            return {
                node = sprintf "%s:%s" host port
                status = statusCode
                ok = response.IsSuccessStatusCode
                error = None
            }
        with
        | ex ->
            return {
                node = node
                status = 0
                ok = false
                error = Some ex.Message
            }
    }

type NodeResult = {
    node: string
    status: int
    ok: bool
    error: string option
}

let printResult (result: NodeResult) =
    let symbol = if result.ok then "✓" else "✗"
    printfn "%s %s — %d" symbol result.node result.status

[<EntryPoint>]
let main argv =
    use httpClient = new HttpClient()
    httpClient.Timeout <- TimeSpan.FromSeconds(3.0)
    
    nodes
    |> Array.map (checkNode httpClient)
    |> Async.Parallel
    |> Async.RunSynchronously
    |> Array.iter printResult
    
    0
