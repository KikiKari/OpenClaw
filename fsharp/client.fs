// abstraction-provenance: {"artifact_sha256": "59c7d84484f0fc9b0a9c3007cefe526efe6f0468c82f88831ab887e4cced6864", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "fsharp"}
// client.py — portiert nach fsharp
// Quelle: python, OpenClaw@main:openclaw/client.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

namespace OpenClaw

open System
open System.Net.Http
open System.Text
open Newtonsoft.Json

/// HTTP client for a single OpenClaw gateway node.
type GatewayClient(url: string, timeout: int) =
    let baseUrl = url.TrimEnd('/')
    let httpClient = new HttpClient()
    
    do httpClient.Timeout <- TimeSpan.FromSeconds(float timeout)

    new(url: string) = GatewayClient(url, 5)

    member this.health() : obj =
        async {
            let! response = httpClient.GetStringAsync($"{baseUrl}/health") |> Async.AwaitTask
            return JsonConvert.DeserializeObject(response)
        } |> Async.RunSynchronously

    member this.send(payload: obj, ?endpoint: string) : obj =
        let endpoint = defaultArg endpoint "/api/agent"
        async {
            let json = JsonConvert.SerializeObject(payload)
            let content = new StringContent(json, Encoding.UTF8, "application/json")
            let! response = httpClient.PostAsync($"{baseUrl}{endpoint}", content) |> Async.AwaitTask
            let! result = response.Content.ReadAsStringAsync() |> Async.AwaitTask
            return JsonConvert.DeserializeObject(result)
        } |> Async.RunSynchronously
