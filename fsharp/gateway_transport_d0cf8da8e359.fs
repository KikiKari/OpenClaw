// abstraction-provenance: {"artifact_sha256": "2added1a04aab27e232101b36f1b5a4e8902e499647be92c16c619ce52de1957", "source_sha256": "12c3ea0e67b1e873ac253df6f3f06d5ed42b603005d56186c531d8a5b0d7f377", "target_language": "fsharp"}
// gateway_transport.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace GatewayTransport

open System
open System.IO
open System.Net.Http
open System.Text
open System.Text.Json
open System.Threading

type TransportUnresolved(message: string, innerException: exn) =
    inherit Exception(message, innerException)

type TransportUnresolved(message: string) =
    inherit Exception(message)

let gatewayToken() =
    let token = 
        match Environment.GetEnvironmentVariable("OPENCLAW_GATEWAY_TOKEN") with
        | null -> ""
        | t -> t.Trim()
    
    if not (String.IsNullOrEmpty(token)) then
        token
    else
        let configPath = 
            match Environment.GetEnvironmentVariable("OPENCLAW_CONFIG_PATH") with
            | null -> Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".openclaw", "openclaw.json")
            | path -> path
        
        try
            let configText = File.ReadAllText(configPath, Encoding.UTF8)
            let config = JsonSerializer.Deserialize<JsonElement>(configText)
            match config.GetProperty("gateway").GetProperty("auth").TryGetProperty("token") with
            | true, tokenElement -> 
                let tokenValue = tokenElement.GetString()
                if not (isNull tokenValue) && not (tokenValue.StartsWith("${")) then
                    tokenValue.Trim()
                else ""
            | _ -> ""
        with
        | :? IOException | :? JsonException | :? KeyNotFoundException -> ""

type GatewayTransport(state: obj, save: obj -> unit, url: string, token: string, ?timeout: int, ?interval: float, 
                      ?opener: HttpRequestMessage -> HttpResponseMessage, ?clock: unit -> float, ?sleep: float -> unit) =
    
    let timeout = defaultArg timeout 3900
    let interval = defaultArg interval 3.0
    let opener = defaultArg opener (fun req -> 
        use client = new HttpClient()
        client.Send(req))
    let clock = defaultArg clock (fun () -> float(DateTime.Now.Ticks) / 10000000.0)
    let sleep = defaultArg sleep Thread.Sleep
    
    let mutable httpClient = new HttpClient()
    
    do
        if String.IsNullOrWhiteSpace(token) || timeout <= 0 || interval <= 0.0 then
            invalidOp "Gateway token and positive timeouts required"
        
        let uri = Uri(url)
        if uri.Scheme <> "http" && uri.Scheme <> "https" then
            invalidOp "invalid Gateway URL"
        
        if uri.Scheme = "http" && uri.Host <> "127.0.0.1" && uri.Host <> "localhost" && uri.Host <> "::1" then
            invalidOp "unencrypted Gateway must use loopback"

    member private this.Request(node: string, request: obj, ?deviceId: string) =
        let deviceId = defaultArg deviceId null
        let payloadObj = 
            {| node = node
               device_id = deviceId
               request = request |}
        
        let payload = JsonSerializer.Serialize(payloadObj, JsonSerializerOptions(Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping))
        let content = new StringContent(payload, Encoding.UTF8, "application/json")
        
        let req = new HttpRequestMessage(HttpMethod.Post, url)
        req.Content <- content
        req.Headers.Add("Authorization", "Bearer " + token.Trim())
        
        try
            use result = opener req
            let raw = result.Content.ReadAsByteArrayAsync().Result
            if raw.Length > 4_000_000 then
                failwith "response too large"
            
            let data = JsonSerializer.Deserialize<JsonElement>(Encoding.UTF8.GetString(raw))
            if data.ValueKind <> JsonValueKind.Object || not (data.TryGetProperty("result", Nullable())) then
                failwith "invalid gateway response"
                
            if not (isNull deviceId) && data.GetProperty("device_id").GetString() <> deviceId then
                failwith "gateway device identity mismatch"
                
            data.GetProperty("result")
        with
        | :? IOException | :? JsonException | :? HttpRequestException as error ->
            raise (TransportUnresolved("Gateway request failed", error))

    member this.Available() =
        let result = this.Request("node1", {| operation = "availability" |})
        // In F#, we need to check the type differently - assuming it's a JsonElement
        if result.ValueKind <> JsonValueKind.Object then
            raise (TransportUnresolved("invalid node availability"))
        result

    member private this.Release(original: Map<string, obj>, entry: Map<string, obj>) =
        if entry.ContainsKey("released") then
            ()
        else
            try
                let result = this.Request(
                    unbox<string> original.["selected_node"], 
                    {| operation = "release"
                       job_id = original.["job_id"]
                       attempt_id = original.["attempt_id"] |},
                    unbox<string> original.["selected_device_id"])
                // Process result based on your needs
                entry.["released"] <- true
                save(state)
            with
            | :? TransportUnresolved ->
                () // Retry cleanup later; the result is durable in manager state.

    member this.ReleasePending() =
        match state with
        | :? Map<string, obj> as stateMap ->
            match stateMap.TryGetValue("auftraege") with
            | true, (:? Map<string, obj> as auftraege) ->
                auftraege |> Map.iter (fun _ entry ->
                    match entry with
                    | :? Map<string, obj> as entryMap when 
                        (entryMap.ContainsKey("status") && 
                         (entryMap.["status"] :?> string = "completed" || 
                          entryMap.["status"] :?> string = "rejected" || 
                          entryMap.["status"] :?> string = "failed")) &&
                        entryMap.ContainsKey("job") && entryMap.["job"] :? Map<string, obj> ->
                            this.Release(unbox<Map<string, obj>> entryMap.["job"], entryMap)
                    | _ -> ())
            | _ -> ()
        | _ -> ()

    member this.Reject(job: Map<string, obj>, reason: string) =
        let key = (unbox<string> job.["source_sha256"]) + ":" + (unbox<string> job.["target_language"])
        
        match state with
        | :? Map<string, obj> as stateMap ->
            match stateMap.TryGetValue("auftraege") with
            | true, (:? Map<string, obj> as auftraege) ->
                match auftraege.TryGetValue(key) with
                | true, (:? Map<string, obj> as entry) when entry.ContainsKey("status") && entry.["status"] :?> string = "completed" ->
                    if entry.ContainsKey("job") && entry.["job"] :? Map<string, obj> then
                        let entryJob = unbox<Map<string, obj>> entry.["job"]
                        if entryJob.["attempt_id"] <> job.["attempt_id"] then
                            raise (TransportUnresolved("rejected attempt identity mismatch"))
                        
                        let mutable updatedEntry = entry
                        updatedEntry.["status"] <- "rejected"
                        updatedEntry.["validation_error"] <- reason.Substring(0, min 500 reason.Length)
                        save(state)
                | _ -> ()
            | _ -> ()
        | _ -> ()

    member this.Invoke(job: Map<string, obj>) =
        if not (job.ContainsKey("source_sha256")) || 
           not (job.ContainsKey("target_language")) || 
           not (job.ContainsKey("selected_device_id")) then
            invalidOp "missing source identity"
            
        let key = (unbox<string> job.["source_sha256"]) + ":" + (unbox<string> job.["target_language"])
        
        let entries = 
            match state with
            | :? Map<string, obj> as stateMap ->
                match stateMap.TryGetValue("auftraege") with
                | true, (:? Map<string, obj> as existingEntries) -> existingEntries
                | _ -> 
                    let newEntries = Map.empty<string, obj>
                    stateMap.["auftraege"] <- newEntries :> obj
                    newEntries
            | _ -> Map.empty<string, obj>
        
        let entry = 
            match entries.TryGetValue(key) with
            | true, e -> Some(e)
            | _ -> None
            
        let fresh, original, entry =
            match entry with
            | Some(:? Map<string, obj> as entryMap) when entryMap.ContainsKey("status") && entryMap.["status"] :?> string = "rejected" ->
                this.Release(unbox<Map<string, obj>> entryMap.["job"], entryMap)
                if not (entryMap.ContainsKey("released")) then
                    raise (TransportUnresolved("rejected attempt release is unresolved"))
                    
                let previous = entryMap
                let original = Map [("attempt_id", box(Guid.NewGuid().ToString()))] |> Map.union job
                let newEntry = Map [("job", box original); ("status", box "submitted"); ("previous_attempts", entryMap.["previous_attempts"])]
                entries.[key] <- newEntry :> obj
                save(state)
                true, original, newEntry
                
            | Some(:? Map<string, obj> as entryMap) ->
                false, unbox<Map<string, obj>>(entryMap.["job"]), entryMap
                
            | None ->
                let original = Map [("attempt_id", box(Guid.NewGuid().ToString()))] |> Map.union job
                let newEntry = Map [("job", box original); ("status", box "submitted")]
                entries.[key] <- newEntry :> obj
                save(state)
                true, original, newEntry
        
        // Update job with original values
        job |> Map.iter (fun k v -> 
            if original.ContainsKey(k) then
                ignore(job.Remove(k))
                job.[k] <- original.[k])
        
        match entry with
        | entryMap when entryMap.ContainsKey("response") ->
            this.Release(original, entryMap)
            entryMap.["response"] :?> obj
            
        | entryMap when entryMap.ContainsKey("status") && entryMap.["status"] :?> string = "failed" ->
            raise (TransportUnresolved("attempt requires reconciliation"))
            
        | entryMap ->
            let mutable status = None
            if fresh then
                try
                    let result = this.Request(
                        unbox<string> original.["selected_node"],
                        {| operation = "execute"; job = original |},
                        unbox<string> original.["selected_device_id"])
                    status <- Some(result)
                with
                | :? TransportUnresolved -> () // The request may have been accepted. Query, never resend.
            
            let deadline = clock() + float(timeout)
            let rec loop() =
                let currentStatus = 
                    match status with
                    | Some(s) -> s
                    | None ->
                        this.Request(
                            unbox<string> original.["selected_node"],
                            {| operation = "status"
                               job_id = original.["job_id"]
                               attempt_id = original.["attempt_id"] |},
                            unbox<string> original.["selected_device_id"])
                
                // Validate status structure
                if currentStatus.ValueKind <> JsonValueKind.Object then
                    raise (TransportUnresolved("attempt is not known by the node"))
                
                // Check identity fields
                let jobIdMatch = currentStatus.GetProperty("job_id").GetString() = unbox<string> original.["job_id"]
                let attemptIdMatch = currentStatus.GetProperty("attempt_id").GetString() = unbox<string> original.["attempt_id"]  
                let selectedNodeMatch = currentStatus.GetProperty("selected_node").GetString() = unbox<string> original.["selected_node"]
                let targetLanguageMatch = currentStatus.GetProperty("target_language").GetString() = unbox<string> original.["target_language"]
                
                if not (jobIdMatch && attemptIdMatch && selectedNodeMatch && targetLanguageMatch) then
                    raise (TransportUnresolved("status identity mismatch"))
                
                let stateProp = currentStatus.GetProperty("status").GetString()
                if stateProp = "completed" then
                    let response = currentStatus.GetProperty("response")
                    // Validate response
                    if response.ValueKind <> JsonValueKind.Object ||
                       response.GetProperty("status").GetString() <> "ok" then
                        raise (TransportUnresolved("invalid translation result"))
                    
                    let responseJobId = response.GetProperty("job_id").GetString()
                    let responseSelectedNode = response.GetProperty("selected_node").GetString() 
                    let responseTargetLanguage = response.GetProperty("target_language").GetString()
                    let responseCode = response.GetProperty("code").GetString()
                    
                    if responseJobId <> unbox<string> original.["job_id"] ||
                       responseSelectedNode <> unbox<string> original.["selected_node"] ||
                       responseTargetLanguage <> unbox<string> original.["target_language"] ||
                       String.IsNullOrWhiteSpace(responseCode) then
                        raise (TransportUnresolved("invalid translation result"))
                    
                    // Update entry
                    entryMap.["response"] <- response :> obj
                    entryMap.["status"] <- "completed" :> obj
                    save(state)
                    this.Release(original, entryMap)
                    response :> obj
                    
                elif stateProp = "failed" || stateProp = "unknown" then
                    entryMap.["status"] <- stateProp :> obj
                    save(state)
                    if stateProp = "failed" then
                        this.Release(original, entryMap)
                    raise (TransportUnresolved("attempt requires reconciliation"))
                    
                elif stateProp <> "running" || clock() >= deadline then
                    raise (TransportUnresolved("attempt is unresolved"))
                    
                else
                    sleep(interval * 1000.0 |> int)
                    loop()
                    
            loop()
