// abstraction-provenance: {"artifact_sha256": "405c645493b127f17446f10282cec81c7ce67cab007b34ed3bdc81f46683852d", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "fsharp"}
// actions_deadline_watchdog.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module ActionsDeadlineWatchdog

open System
open System.Net.Http
open System.Text.Json
open System.Collections.Generic
open Microsoft.Extensions.Logging

let BASE = "https://api.github.com/repos/KikiKari/Projects/actions"
let WORKFLOW = "abstraktionen.yml"
let MAX_AGE_SECONDS = 5 * 60 * 60
let ACTIVE = [| "queued"; "in_progress"; "waiting"; "pending" |]

type HttpClient with
    member this.GetAsyncWithTimeout(url: string, timeout: int) =
        async {
            use cts = new CancellationTokenSource(TimeSpan.FromSeconds(float timeout))
            try
                let! response = this.GetAsync(url, cts.Token) |> Async.AwaitTask
                let! content = response.Content.ReadAsByteArrayAsync() |> Async.AwaitTask
                if content.Length > 2_000_000 then
                    failwith "response_too_large"
                return response, content
            with :? OperationCanceledException ->
                failwith "timeout"
        }

let requestJson (client: HttpClient) (url: string) (token: string) (method: string) =
    async {
        let message = new HttpRequestMessage(new HttpMethod(method), url)
        message.Headers.Authorization <- Headers.AuthenticationHeaderValue("Bearer", token)
        message.Headers.Accept.Add(Headers.MediaTypeWithQualityHeaderValue("application/vnd.github+json"))
        message.Headers.UserAgent.ParseAdd("openclaw-actions-deadline-watchdog")
        
        if method = "POST" then
            message.Content <- new StringContent("", Text.Encoding.UTF8, "application/json")
            
        let! response, data = client.GetAsyncWithTimeout(url, 20)
        if response.IsSuccessStatusCode then
            let json = JsonSerializer.Deserialize<JsonElement>(data)
            return json
        else
            failwith $"HTTP {response.StatusCode}"
    }

let poll (client: HttpClient) (token: string) (now: DateTime) =
    async {
        if String.IsNullOrEmpty(token) then
            failwith "github_credential_missing"
            
        let seen = HashSet<int64>()
        let outcomes = ResizeArray<_>()
        
        for status in ACTIVE do
            for page in 1..100 do
                let url = $"{BASE}/workflows/{WORKFLOW}/runs?status={status}&per_page=100&page={page}"
                let! data = requestJson client url token "GET"
                
                match data.TryGetProperty("workflow_runs") with
                | true, runs when runs.ValueKind = JsonValueKind.Array ->
                    let runsArray = runs.EnumerateArray() |> Seq.toArray
                    
                    for run in runsArray do
                        match run.TryGetProperty("id"), run.TryGetProperty("created_at") with
                        | (true, idProp), (true, createdProp) ->
                            let rid = idProp.GetInt64()
                            let created = createdProp.GetString()
                            
                            if not (seen.Contains(rid)) && not (String.IsNullOrEmpty(created)) then
                                seen.Add(rid) |> ignore
                                
                                try
                                    let started = DateTime.Parse(created.Replace("Z", "+00:00")).ToUniversalTime()
                                    let age = (now - started).TotalSeconds
                                    
                                    if age < float MAX_AGE_SECONDS then
                                        if (status = "queued" || status = "waiting" || status = "pending") && age >= 3600.0 then
                                            outcomes.Add((rid, "workflow_queue_wait_long"))
                                            
                                        if status = "in_progress" then
                                            try
                                                for jobPage in 1..100 do
                                                    let jobUrl = $"{BASE}/runs/{rid}/jobs?per_page=100&page={jobPage}"
                                                    let! jobResponse = requestJson client jobUrl token "GET"
                                                    
                                                    match jobResponse.TryGetProperty("jobs") with
                                                    | true, jobs when jobs.ValueKind = JsonValueKind.Array ->
                                                        let jobsArray = jobs.EnumerateArray() |> Seq.toArray
                                                        
                                                        for job in jobsArray do
                                                            match job.TryGetProperty("steps") with
                                                            | true, steps when steps.ValueKind = JsonValueKind.Array ->
                                                                for step in steps.EnumerateArray() do
                                                                    match step.TryGetProperty("status"), step.TryGetProperty("started_at"), step.TryGetProperty("name") with
                                                                    | (true, statusProp, _), (true, startedAtProp, _), (true, nameProp, _) 
                                                                        when statusProp.GetString() = "in_progress" && not (String.IsNullOrEmpty(startedAtProp.GetString())) ->
                                                                            let whenStarted = DateTime.Parse(startedAtProp.GetString().Replace("Z", "+00:00")).ToUniversalTime()
                                                                            let stepAge = (now - whenStarted).TotalSeconds
                                                                            
                                                                            if stepAge >= 1800.0 then
                                                                                match nameProp.GetString() with
                                                                                | "Gateway-Auftrag vorbereiten" -> 
                                                                                    outcomes.Add((rid, "workflow_source_preparation_slow"))
                                                                                | "Ergebnis empfangen und pruefen" -> 
                                                                                    outcomes.Add((rid, "workflow_gateway_result_wait_long"))
                                                                                | _ -> ()
                                                                    | _ -> ()
                                                        
                                                        if jobsArray.Length < 100 then break
                                                    | _ -> failwith "invalid_github_response"
                                                
                                                // Pagination limit check would go here
                                            with ex ->
                                                outcomes.Add((rid, "watchdog_job_inspection_unavailable"))
                                    else
                                        try
                                            let cancelUrl = $"{BASE}/runs/{rid}/cancel"
                                            let! _ = requestJson client cancelUrl token "POST"
                                            let statusMsg = if status = "in_progress" then "workflow_run_age_exceeded" else "workflow_queue_delay_exceeded"
                                            outcomes.Add((rid, statusMsg))
                                        with 
                                        | :? HttpRequestException as ex when ex.Message.Contains("409") -> 
                                            outcomes.Add((rid, "already_terminal"))
                                        | _ -> 
                                            outcomes.Add((rid, "cancel_failed"))
                                with _ ->
                                    () // Skip invalid date formats
                        | _ -> ()
                    
                    if runsArray.Length < 100 then 
                        ()
                | _ -> failwith "invalid_github_response"
                
        return outcomes |> List.ofSeq
    }

let main argv =
    let loggerFactory = LoggerFactory.Create(fun builder -> builder.AddConsole().SetMinimumLevel(LogLevel.Information) |> ignore)
    let logger = loggerFactory.CreateLogger("actions-deadline-watchdog")
    
    let token = 
        Environment.GetEnvironmentVariable("GITHUB_TOKEN") ??
        Environment.GetEnvironmentVariable("GH_TOKEN") ??
        (Environment.GetEnvironmentVariable("GH_ACCESS_TOKEN") |> Option.ofObj |> Option.defaultValue "")
    
    use httpClient = new HttpClient()
    
    try
        let now = DateTime.UtcNow
        let outcomes = poll httpClient token now |> Async.RunSynchronously
        
        for rid, status in outcomes do
            logger.LogWarning($"run={rid} status={status}")
            // dependabot_monitor.health('actions_watchdog', str(rid), status)
        
        // from actions_batch_wakeup import wake
        // logger.LogInformation($"batch_wakeup={wake(token)}")
        // dependabot_monitor.health('actions_watchdog', 'global', 'ok')
        
        0
    with 
    | :? ArgumentException as ex when ex.Message = "github_credential_missing" -> 
        logger.LogError($"watchdog_failed state=watchdog_github_auth_unavailable type={ex.GetType().Name}")
        // dependabot_monitor.health('actions_watchdog', 'global', 'watchdog_github_auth_unavailable')
        1
    | ex ->
        let state = 
            match ex with
            | :? InvalidOperationException as iex when iex.Message = "invalid_github_response" -> "watchdog_github_response_invalid"
            | :? InvalidOperationException as iex when iex.Message = "response_too_large" -> "watchdog_pagination_incomplete"
            | _ -> "watchdog_unavailable"
            
        logger.LogError($"watchdog_failed state={state} type={ex.GetType().Name}")
        // dependabot_monitor.health('actions_watchdog', 'global', state)
        1

[<EntryPoint>]
let entryPoint argv =
    main argv
