// abstraction-provenance: {"artifact_sha256": "4cb6d1f5f92fb8fbcbc5cfedb9d6507461d780c905a61affc541b6daed6ab9b6", "source_sha256": "adf9a4091a19615b849b1c683d30174e607981f4fc0b5a5274e9dafd064e4643", "target_language": "fsharp"}
// actions_batch_wakeup.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_wakeup.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/// <summary>
/// Wake the normal observer for active, undelivered Actions requests.
/// </summary>
module ActionsBatchWakeup

open System
open System.Diagnostics
open System.Data.SQLite

let LOG = // Logging would typically use a framework like Microsoft.Extensions.Logging
    { new obj() with
        member _.ToString() = "actions-batch-wakeup" }

type ObservationQueueConnection() =
    let connection = new SQLiteConnection("Data Source=:memory:") // Placeholder - replace with actual connection logic
    interface IDisposable with
        member _.Dispose() = 
            connection.Dispose()
    member _.Connection = connection

let connect() =
    new ObservationQueueConnection()

module GithubResultOutbox =
    let initialize (db: SQLiteConnection) =
        // Initialize outbox table if needed
        ()

module GithubActionsInbox =
    type ActionRequest = {
        run_id: int64
        run_attempt: int
    }
    
    let discover (token: string) : ActionRequest list =
        // This should implement the actual discovery logic
        []

let pending (requests: GithubActionsInbox.ActionRequest list) : GithubActionsInbox.ActionRequest list =
    use dbConn = connect()
    let db = dbConn.Connection
    GithubResultOutbox.initialize(db)
    
    let isPending (request: GithubActionsInbox.ActionRequest) =
        use cmd = new SQLiteCommand("SELECT 1 FROM actions_result_outbox WHERE run_id=@run_id AND run_attempt=@run_attempt AND status_confirmed=1", db)
        cmd.Parameters.AddWithValue("@run_id", request.run_id) |> ignore
        cmd.Parameters.AddWithValue("@run_attempt", request.run_attempt) |> ignore
        
        match cmd.ExecuteScalar() with
        | null -> true  // No record found, so it's pending
        | _ -> false    // Record exists, so it's not pending
    
    requests |> List.filter isPending

let wake (token: string) 
         (?discover: string -> GithubActionsInbox.ActionRequest list) 
         (?start: string[] -> ProcessStartInfo -> Process) : string =
    
    let discoverFunc = defaultArg discover GithubActionsInbox.discover
    let startFunc = 
        defaultArg (start |> Option.map (fun s -> fun args -> s args)) 
                   (fun args -> 
                       let psi = ProcessStartInfo(
                           FileName = "systemctl",
                           Arguments = String.Join(" ", args.[1..]), // Skip first element if it's the command name
                           UseShellExecute = false,
                           RedirectStandardOutput = true,
                           RedirectStandardError = true
                       )
                       Process.Start(psi))
    
    let requests = pending (discoverFunc token)
    
    if List.isEmpty requests then 
        "not_needed"
    else
        try
            let proc = startFunc [| "systemctl"; "--user"; "start"; "--no-block"; "openclaw-actions-batch-observer.service" |]
            
            // Set up timeout handling
            let timeout = TimeSpan.FromSeconds(15.)
            if not (proc.WaitForExit(int timeout.TotalMilliseconds)) then
                proc.Kill()
                failwith "Process timed out"
                
            if proc.ExitCode <> 0 then
                raise (exn "observer_wakeup_failed")
                
            "requested"
        with
        | :? exn as e -> raise e
