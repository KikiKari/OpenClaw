// abstraction-provenance: {"artifact_sha256": "1c43be7089568d202c8866b0d82e3d994f746c4e86ab2439ec49da78ecc32a3e", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "fsharp"}
// cluster.py — portiert nach fsharp
// Quelle: python, OpenClaw@main:openclaw/cluster.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

namespace Cluster

open System
open System.Collections.Generic
open System.Threading.Tasks
open Client

/// Manages a pool of OpenClaw gateway nodes.
type ClusterManager(nodes: string list) =
    let clients = nodes |> List.map (fun n -> GatewayClient(n))

    /// <summary>
    /// Performs health checks on all nodes concurrently.
    /// </summary>
    /// <returns>List of health check results.</returns>
    member this.HealthCheck() : IDictionary<string, obj> list =
        let check (client: GatewayClient) =
            try
                client.Health()
                let result = new Dictionary<string, obj>()
                result.["url"] <- box client.Url
                result.["status"] <- box "ok"
                result :> IDictionary<string, obj>
            with
            | ex ->
                let result = new Dictionary<string, obj>()
                result.["url"] <- box client.Url
                result.["status"] <- box "error"
                result.["error"] <- box (ex.Message)
                result :> IDictionary<string, obj>

        clients |> List.map check

    /// <summary>
    /// Broadcasts a payload to all nodes.
    /// </summary>
    /// <param name="payload">The payload to send.</param>
    /// <returns>List of responses from nodes.</returns>
    member this.Broadcast(payload: IDictionary<string, obj>) : IDictionary<string, obj> list =
        clients |> List.map (fun n -> n.Send(payload))
