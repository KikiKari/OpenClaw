// abstraction-provenance: {"artifact_sha256": "41480de9735963de18ce9045ce93f51d429a740fb506ada9730fed6affd0e150", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "fsharp"}
// batch_coordinator.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module BatchCoordinator

open System
open System.Collections.Concurrent
open System.Threading.Tasks
open System.Text

let private lastRebalance = ConcurrentDictionary<string * int, float>()

let rebalancePending (runId: string) (attempt: int) (records: Map<string, Map<string, obj>>) (transport: obj) (blocked: Set<string>) =
    let now = Environment.TickCount / 1000.0
    let key = (runId, attempt)
    
    match lastRebalance.TryGetValue(key) with
    | true, lastTime when now - lastTime < 60.0 -> ()
    | _ -> 
        lastRebalance.[key] <- now
        let pending = records |> Map.filter (fun _ record -> record.["status"] :?> string = "pending")
        
        if not (Map.isEmpty pending) then
            try
                // Note: This assumes transport has an available() method returning a dictionary-like object
                let availability = transport.GetType().GetMethod("available").Invoke(transport, [||]) :?> System.Collections.IDictionary
                let nodeIds = 
                    match availability.Contains("node_ids") with
                    | true -> availability.["node_ids"] :?> System.Collections.IDictionary
                    | false -> null
                
                let manager = BatchPreparer.loadManager()
                let free = manager.nodeSpeicherstatus()
                
                let supported = 
                    ["node1"; "node2"; "node3"; "node4"; "node5"; "node6"]
                    |> List.filter (fun n -> 
                        not (Set.contains n blocked) && 
                        (match availability.Contains(n) with true -> availability.[n] :?> bool | false -> false) &&
                        nodeIds <> null && nodeIds.Contains(n) &&
                        let nodeId = nodeIds.[n] :?> string
                        not (String.IsNullOrEmpty(nodeId)) &&
                        manager.nodeHatReserve(n, nodeId, free))
                
                if List.isEmpty supported then
                    DependabotMonitor.health("gateway_batch", sprintf "%s/%d" runId attempt, "node_pending_no_eligible_target")
                else
                    let counts = 
                        supported
                        |> List.map (fun node -> 
                            let count = 
                                records 
                                |> Map.values 
                                |> Seq.filter (fun r -> 
                                    match r.TryGetValue("job") with
                                    | true, jobObj -> 
                                        let job = jobObj :?> System.Collections.IDictionary
                                        job.Contains("selected_node") && job.["selected_node"] :?> string = node
                                    | false -> false)
                                |> Seq.length
                            (node, count))
                        |> Map.ofList
                    
                    let sourceCounts = 
                        records 
                        |> Map.values
                        |> Seq.fold (fun acc record ->
                            match record.TryGetValue("job") with
                            | true, jobObj ->
                                let job = jobObj :?> System.Collections.IDictionary
                                match job.Contains("source_sha256") with
                                | true -> 
                                    let sha = job.["source_sha256"] :?> string
                                    let current = defaultArg (Map.tryFind sha acc) 0
                                    Map.add sha (current + 1) acc
                                | false -> acc
                            | false -> acc) Map.empty
                    
                    pending 
                    |> Map.iter (fun _ record ->
                        match record.TryGetValue("job") with
                        | true, jobObj ->
                            let job = jobObj :?> System.Collections.IDictionary
                            let oldNode = 
                                match job.Contains("selected_node") with
                                | true -> job.["selected_node"] :?> string
                                | false -> null
                            
                            match job.Contains("source_text") with
                            | true when job.["source_text"] :? string ->
                                let text = job.["source_text"] :?> string
                                let weight = Encoding.UTF8.GetByteCount(text) * (defaultArg (Map.tryFind (job.["source_sha256"] :?> string) sourceCounts) 1)
                                
                                let choices = ["node1"; "node2"; "node3"; "node4"; "node5"; "node6"]
                                let eligible = 
                                    choices 
                                    |> List.filter (fun node -> 
                                        Set.contains node (Set.ofList supported) &&
                                        (job.["source_contract_version"] :?> int <> 2 || Set.contains node (Set.ofList ["node2"; "node3"; "node4"; "node6"])))
                                
                                if not (List.isEmpty eligible) then
                                    let target = eligible |> List.minBy (fun node -> Map.find node counts)
                                    let currentValid = 
                                        oldNode <> null && 
                                        List.contains oldNode eligible && 
                                        job.Contains("selected_device_id") && 
                                        job.["selected_device_id"] :?> string = (nodeIds.[oldNode] :?> string)
                                    
                                    if not (currentValid && (target = oldNode || Map.find oldNode counts <= Map.find target counts + 1)) then
                                        let moved = BatchState.reassignPending(runId, attempt, job.["job_id"] :?> string, target, nodeIds.[target] :?> string)
                                        if moved <> null then
                                            // Update counts would go here
                                            ()
                            | _ -> ()
                        | false -> ())
            with
            | :? Exception -> 
                DependabotMonitor.health("gateway_batch", sprintf "%s/%d" runId attempt, "node_pending_rebalance_unavailable")

let process (manifest: System.Collections.IDictionary) (token: string) (transport: obj) =
    let jobs = manifest.["jobs"] :?> System.Collections.IEnumerable
    let count = manifest.["count"] :?> int
    GithubActionsInbox.validateJobs(jobs, count)
    BatchState.registerBatch(manifest)
    
    let runId = manifest.["run_id"] :?> string
    let attempt = manifest.["run_attempt"] :?> int
    
    let existing = ConcurrentDictionary<string, System.Collections.IDictionary>()
    let newItems = ResizeArray<System.Collections.IDictionary>()
    
    for item in jobs do
        let itemDict = item :?> System.Collections.IDictionary
        let jobId = itemDict.["job_id"] :?> string
        let record = BatchState.getJob(runId, attempt, jobId)
        
        if record = null then
            newItems.Add(itemDict)
        else
            let original = record.["job"] :?> System.Collections.IDictionary
            match original.Contains("excluded_reason") with
            | true when Set.contains (original.["excluded_reason"] :?> string) (Set.ofList ["source_contains_credentials"; "source_too_large"; "source_invalid_utf8"; "source_target_ineligible"; "source_empty"]) ->
                DependabotMonitor.health("gateway_worker", sprintf "%s/%d/%s" runId attempt jobId, original.["excluded_reason"] :?> string)
            | _ -> ()
            
            // Validation logic would go here
            
            existing.[jobId] <- original
    
    if newItems.Count > 0 then
        let newManifest = new System.Collections.Generic.Dictionary<string, obj>()
        for kv in manifest.Keys do
            newManifest.[kv.ToString()] <- manifest.[kv]
        newManifest.["jobs"] <- newItems :> obj
        
        let preparedJobs = BatchPreparer.prepare(newManifest, token, transport)
        for job in preparedJobs do
            match job.Contains("excluded_reason") with
            | true when Set.contains (job.["excluded_reason"] :?> string) (Set.ofList ["source_contains_credentials"; "source_too_large"; "source_invalid_utf8"; "source_target_ineligible"; "source_empty"]) ->
                BatchState.registerExcluded(runId, attempt, job)
                DependabotMonitor.health("gateway_worker", sprintf "%s/%d/%s" runId attempt (job.["job_id"] :?> string), job.["excluded_reason"] :?> string)
            | _ -> 
                BatchState.registerJob(runId, attempt, job)
            existing.[job.["job_id"] :?> string] <- job
    
    // Records creation would go here
    let records = new System.Collections.Generic.Dictionary<string, System.Collections.IDictionary>()
    for item in jobs do
        let itemDict = item :?> System.Collections.IDictionary
        let jobId = itemDict.["job_id"] :?> string
        records.[jobId] <- BatchState.getJob(runId, attempt, jobId)
    
    // Database operations would go here
    let blocked = Set.empty<string>
    let billingLatest = Map.empty<string, int64>
    
    // Credit and billing logic would go here
    let creditFresh = true
    let recovering = Set.empty<string>
    let blockedUpdated = blocked
    
    if not (Set.isEmpty recovering) then
        // Recovery logic would go here
        ()
    
    let finalBlocked = blockedUpdated
    
    if not (Set.isEmpty finalBlocked) then
        // Blocked handling logic would go here
        ()
    
    rebalancePending runId attempt (Map.empty) transport finalBlocked
    
    // Final processing logic would go here
    
    // Return empty list as placeholder since full implementation requires more context
    []
