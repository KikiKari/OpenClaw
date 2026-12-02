// abstraction-provenance: {"artifact_sha256": "a25b42915a78665cbc36a12f149bca911df855ceb2c5d44f756e932d40aac69e", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "fsharp"}
// cluster-manage.ps1 — portiert nach fsharp
// Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.Net.Http
open System.Threading.Tasks
open Newtonsoft.Json

type NodeResult = {
    Success: bool
    StatusCode: int
    Body: string
    Error: string
}

type HealthResult = {
    Node: string
    Status: string
    Code: int
}

let httpClient = new HttpClient()

let invokeNodeRequest (uri: string) (method: string) (timeoutSec: int) : Task<NodeResult> =
    task {
        try
            let timeout = TimeSpan.FromSeconds(float timeoutSec)
            use cts = new CancellationTokenSource(timeout)
            
            let! response = 
                match method.ToUpper() with
                | "POST" -> httpClient.PostAsync(uri, null, cts.Token)
                | _ -> httpClient.GetAsync(uri, cts.Token)
            
            let! content = response.Content.ReadAsStringAsync()
            return {
                Success = response.IsSuccessStatusCode
                StatusCode = int response.StatusCode
                Body = content
                Error = ""
            }
        with ex ->
            return {
                Success = false
                StatusCode = 0
                Body = ""
                Error = ex.Message
            }
    }

let healthAction (nodes: string[]) (timeoutSec: int) : Task<int> =
    task {
        let! results = 
            nodes
            |> Array.map (fun node -> 
                task {
                    let uri = sprintf "%s/health" node
                    let! result = invokeNodeRequest uri "GET" timeoutSec
                    return {
                        Node = node
                        Status = if result.Success then "OK" else "FAIL"
                        Code = result.StatusCode
                    }
                })
            |> Task.WhenAll

        results |> Array.iter (fun r -> 
            printfn "%s\t%s\t%d" r.Node r.Status r.Code)

        let failed = results |> Array.filter (fun r -> r.Status = "FAIL") |> Array.length
        if failed > 0 then
            printfn "WARNING: %d node(s) unreachable" failed
            return 1
        else
            return 0
    }

let restartAction (nodes: string[]) (timeoutSec: int) : Task<unit> =
    task {
        for node in nodes do
            printfn "Restarting %s..." node
            let uri = sprintf "%s/admin/restart" node
            let! result = invokeNodeRequest uri "POST" timeoutSec
            if result.Success then
                printfn "  OK"
            else
                printfn "  WARN: %s" result.Error
    }

let statusAction (nodes: string[]) (timeoutSec: int) : Task<unit> =
    task {
        for node in nodes do
            let uri = sprintf "%s/status" node
            let! result = invokeNodeRequest uri "GET" timeoutSec
            if result.Success then
                printfn "%s: %s" node result.Body
            else
                printfn "%s: %s" node result.Error
    }

[<EntryPoint>]
let main argv =
    let args = argv |> List.ofArray
    
    let action = 
        match args |> List.tryFindIndex (fun x -> x.StartsWith("--action=")) with
        | Some i -> args.[i].Substring(9)
        | None -> "Health"
    
    let timeoutSec = 
        match args |> List.tryFindIndex (fun x -> x.StartsWith("--timeout=")) with
        | Some i -> 
            match Int32.TryParse(args.[i].Substring(10)) with
            | (true, value) -> value
            | _ -> 5
        | None -> 5
    
    let nodes = 
        let nodeArgs = args |> List.filter (fun x -> x.StartsWith("--node="))
        if nodeArgs.IsEmpty then
            [|"http://localhost:8080"; "http://localhost:8081"|]
        else
            nodeArgs |> List.map (fun x -> x.Substring(7)) |> List.toArray

    let task = 
        match action with
        | "Health" -> healthAction nodes timeoutSec :> Task
        | "Restart" -> restartAction nodes timeoutSec :> Task
        | "Status" -> statusAction nodes timeoutSec :> Task
        | _ -> 
            printfn "Invalid action: %s" action
            Task.FromResult(1) :> Task

    task.Wait()
    match task with
    | :? Task<int> as t -> t.Result
    | _ -> 0
