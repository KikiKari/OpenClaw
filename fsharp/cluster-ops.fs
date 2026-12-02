// abstraction-provenance: {"artifact_sha256": "254f1d12e51dfd46aebff06fbe4348f1a8334365243843bf7d0f9cdb80398105", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "fsharp"}
// cluster-ops.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.Net.Http
open System.Threading.Tasks

let nodes = Environment.GetEnvironmentVariable("OPENCLAW_NODES")
            |> fun s -> if isNull s then "localhost:8080 localhost:8081" else s
            |> fun s -> s.Split(' ') |> Array.toList

let timeout = 5

let usage () =
    Console.WriteLine("Usage: cluster-ops [health|restart|logs]")
    exit 1

let client = new HttpClient()

let health () =
    let mutable ok = 0
    let mutable fail = 0
    let tasks = 
        nodes |> List.map (fun node ->
            async {
                try
                    client.Timeout <- TimeSpan.FromSeconds(float timeout)
                    let! response = client.GetAsync($"http://{node}/health") |> Async.AwaitTask
                    if response.IsSuccessStatusCode then
                        Console.WriteLine($"  OK    {node}")
                        ok <- ok + 1
                    else
                        Console.WriteLine($"  FAIL  {node}")
                        fail <- fail + 1
                with ex ->
                    Console.WriteLine($"  FAIL  {node}")
                    fail <- fail + 1
            })
    Async.RunSynchronously(Async.Parallel tasks) |> ignore
    Console.WriteLine($"--- {ok} OK / {fail} FAIL")
    fail = 0

let restart () =
    nodes |> List.iter (fun node ->
        Console.WriteLine($"Restarting {node}...")
        try
            use content = new StringContent("", Text.Encoding.UTF8, "application/json")
            let response = client.PostAsync($"http://{node}/admin/restart", content).Result
            if not response.IsSuccessStatusCode then
                Console.WriteLine($"  WARNING: {node} did not respond")
        with ex ->
            Console.WriteLine($"  WARNING: {node} did not respond"))

let logs (node: string) =
    Console.WriteLine($"Streaming logs from {node} (Ctrl+C to stop)...")
    try
        use response = client.GetAsync($"http://{node}/logs/stream", HttpCompletionOption.ResponseHeadersRead).Result
        use stream = response.Content.ReadAsStreamAsync().Result
        use reader = new IO.StreamReader(stream)
        while not reader.EndOfStream do
            let line = reader.ReadLine()
            Console.WriteLine(line)
    with ex ->
        Console.WriteLine("Error streaming logs")

[<EntryPoint>]
let main argv =
    let arg1 = if argv.Length > 0 then argv.[0] else "health"
    match arg1 with
    | "health" -> 
        if health () then 0 else 1
    | "restart" -> 
        restart ()
        0
    | "logs" -> 
        let node = if argv.Length > 1 then argv.[1] else List.head nodes
        logs node
        0
    | _ -> 
        usage ()
        1
