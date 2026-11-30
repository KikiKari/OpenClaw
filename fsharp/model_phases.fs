// abstraction-provenance: {"artifact_sha256": "b23595d67e65e980412944e80138e4597a11a7fcfd5d8908544b8d86a84d2da3", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "fsharp"}
// model_phases.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

module ModelPhases

open System
open System.Collections.Generic

/// Configured translation model chains for each execution phase.

let PHASE_MODELS = 
    Map [
        ("external", [|
            "openai/gpt-6.1-terra"; "openrouter/qwen/qwen3-coder";
            "openrouter/deepseek/deepseek-v3"; "openrouter/qwen/qwen3-235b-a22b-2507";
            "openai/gpt-5.6-terra"; "openrouter/meta-llama/llama-4-maverick";
            "openai/gpt-5.4-mini"; "openai/gpt-5.6-luna"; "openai/gpt-5.6-sol";
            "openrouter/auto";
        |]);
        ("hybrid", [|
            "openrouter/qwen/qwen3-235b-a22b-2507"; "openrouter/qwen/qwen3-coder";
            "openrouter/deepseek/deepseek-v3"; "openai/gpt-6.1-terra"; "openai/gpt-5.6-terra";
            "ollama/deepcoder:14b-preview-q4_K_M"; "ollama/gemma4:12b";
            "ollama/ministral-3:14b"; "ollama/deepseek-r1:8b"; "ollama/ministral-3:8b";
            "ollama/nemotron-3-nano:4b"; "openrouter/auto";
        |]);
        ("local", [|
            "ollama/deepcoder:14b-preview-q4_K_M"; "ollama/gemma4:12b";
            "ollama/ministral-3:14b"; "ollama/deepseek-r1:8b"; "ollama/ministral-3:8b";
            "ollama/qwen3:8b"; "ollama/nemotron-3-nano:4b"; "ollama/gemma4:e4b";
            "ollama/llama3.2:3b";
        |]);
    ]

let modelsForPhase (phase: string) (overrideModel: string option) =
    if not (PHASE_MODELS.ContainsKey phase) then
        failwith "unknown translation phase"
    match overrideModel with
    | Some model -> [model]
    | None -> List.ofArray PHASE_MODELS.[phase]

let nextPhase (nodeState: Map<string, obj>) (cycleEnd: float) (now: float) =
    /// Return the next eligible phase for a node within a single cycle.
    ///
    /// The caller persists node_state and only records a phase after its pass has
    /// finished. Unknown in-flight attempts are reconciled by the transport, not
    /// by this scheduler.
    if now >= cycleEnd then
        None
    elif not (nodeState.ContainsKey "external_finished") || not (unbox<bool> nodeState.["external_finished"]) then
        Some "external"
    elif not (nodeState.ContainsKey "hybrid_finished") || not (unbox<bool> nodeState.["hybrid_finished"]) then
        Some "hybrid"
    else
        Some "local"

let finishPhase (nodeState: Dictionary<string, obj>) (phase: string) =
    /// Mark an external or hybrid pass complete, including terminal failure.
    match phase with
    | "external" ->
        nodeState.["external_finished"] <- box true
    | "hybrid" ->
        if not (nodeState.ContainsKey "external_finished") || not (unbox<bool> nodeState.["external_finished"]) then
            failwith "external phase has not finished"
        nodeState.["hybrid_finished"] <- box true
    | "local" -> ()
    | _ -> failwith "unknown translation phase"

let canRetryFailed (entry: Map<string, obj>) (phase: string) (now: float option) =
    if not (entry.ContainsKey "status") || unbox<string> entry.["status"] <> "failed" then
        false
    elif not (entry.ContainsKey "job") || entry.["job"] :? Map<string, obj> |> not then
        false
    else
        let job = unbox<Map<string, obj>> entry.["job"]
        let old = if job.ContainsKey "model_phase" then unbox<string> job.["model_phase"] else ""
        if (old, phase) = ("external", "hybrid") || (old, phase) = ("hybrid", "local") then
            true
        else
            let failedAt = if entry.ContainsKey "failed_at" then unbox<float> entry.["failed_at"] else 0.0
            // Capacity rejection occurs before worker execution; retry after cooldown.
            let retryableCapacity = 
                entry.ContainsKey "failure_reason" && unbox<string> entry.["failure_reason"] = "worker_capacity"
            
            let nowValue = defaultArg now (float (DateTimeOffset.UtcNow.ToUnixTimeSeconds()))
            (old = phase && (phase = "local" || retryableCapacity)
             && entry.ContainsKey "failed_at" 
             && failedAt > 0.0
             && nowValue - failedAt >= 300.0)

type RunPassResult = {
    erzeugt: int
    uebersprungen: int
    verworfen: int
    dateien: int
    nicht_zugeordnet: int
    zeitfenster_abgelaufen: bool
    node_nicht_verfuegbar: bool
    gestartet: int
    accepted: bool
    status: string
    failed_at: float
    model_phase: string
    model_cycle: float
}

let runGatewayCycle 
    (state: Dictionary<string, obj>) 
    (nodes: string list) 
    (localNodes: Set<string>) 
    (runPass: string -> string -> float -> RunPassResult) 
    (save: Dictionary<string, obj> -> unit)
    (?clock: unit -> float)
    (?sleep: float -> unit)
    (?duration: float)
    (?pendingCollection: string)
    (?priority: obj) =

    /// Run resumable per-node passes, then local passes within the cycle.
    ///
    /// A pass callback returns counters plus optional ``node_nicht_verfuegbar``
    /// and ``zeitfenster_abgelaufen`` flags. Completed translations and attempt
    /// identities remain owned by the manager/transport, not this scheduler.
    
    let clock = defaultArg clock (fun () -> float (DateTimeOffset.UtcNow.ToUnixTimeSeconds()))
    let sleep = defaultArg sleep (fun secs -> System.Threading.Thread.Sleep(int (secs * 1000.0)))
    let duration = defaultArg duration (6.0 * 60.0 * 60.0)
    let pendingCollection = defaultArg pendingCollection "auftraege"
    
    if duration <= 0.0 then
        failwith "cycle duration must be positive"
    
    let now = clock()
    let mutable cycle = 
        if state.ContainsKey "modellzyklus" && state.["modellzyklus"] :? Dictionary<string, obj> then
            let cycleDict = unbox<Dictionary<string, obj>> state.["modellzyklus"]
            if cycleDict.ContainsKey "ende" && unbox<float> cycleDict.["ende"] > now then
                cycleDict
            else
                null
        else
            null
    
    if isNull cycle then
        cycle <- Dictionary<string, obj>()
        cycle.["start"] <- box now
        cycle.["ende"] <- box (now + duration)
        cycle.["nodes"] <- box (nodes |> Set.ofList |> Set.toArray |> Array.toList)
        cycle.["status"] <- box (Dictionary<string, obj>())
        if priority.IsSome then
            cycle.["prioritaet"] <- priority.Value
        state.["modellzyklus"] <- box cycle
        save(state)
    
    let totals = Dictionary<string, int>([
        ("erzeugt", 0)
        ("uebersprungen", 0)
        ("verworfen", 0)
        ("dateien", 0)
    ])
    
    let mutable unassigned = 0
    
    let add (result: RunPassResult) =
        for key in ["erzeugt"; "uebersprungen"; "verworfen"; "dateien"] do
            if totals.ContainsKey(key) then
                totals.[key] <- totals.[key] + (if key = "erzeugt" then result.erzeugt
                                               elif key = "uebersprungen" then result.uebersprungen
                                               elif key = "verworfen" then result.verworfen
                                               else result.dateien)
        unassigned <- unassigned + result.nicht_zugeordnet
    
    let finish() =
        let mutable unresolved = 0
        if state.ContainsKey(pendingCollection) && state.[pendingCollection] :? Dictionary<string, obj> then
            let pendingDict = unbox<Dictionary<string, obj>> state.[pendingCollection]
            for entry in pendingDict.Values do
                if entry :? Dictionary<string, obj> then
                    let entryDict = unbox<Dictionary<string, obj>> entry
                    if entryDict.ContainsKey("job") && entryDict.["job"] :? Dictionary<string, obj> then
                        let job = unbox<Dictionary<string, obj>> entryDict.["job"]
                        if job.ContainsKey("model_cycle") && unbox<float> job.["model_cycle"] = unbox<float> cycle.["start"] then
                            if not (entryDict.ContainsKey("status") && unbox<string> entryDict.["status"] = "completed") || 
                               not (entryDict.ContainsKey("accepted") && unbox<bool> entryDict.["accepted"]) then
                                unresolved <- unresolved + 1
        
        let mutable unfinishedNodes = 0
        if cycle.ContainsKey("nodes") && cycle.["nodes"] :? list<string> then
            let cycleNodes = unbox<list<string>> cycle.["nodes"]
            for node in cycleNodes do
                let mutable allFinished = true
                for phase in ["external"; "hybrid"] do
                    let statusKey = phase + "_finished"
                    let nodeFinished = 
                        if cycle.ContainsKey("status") && cycle.["status"] :? Dictionary<string, obj> then
                            let statusDict = unbox<Dictionary<string, obj>> cycle.["status"]
                            if statusDict.ContainsKey(node) && statusDict.[node] :? Dictionary<string, obj> then
                                let nodeStatus = unbox<Dictionary<string, obj>> statusDict.[node]
                                nodeStatus.ContainsKey(statusKey) && unbox<bool> nodeStatus.[statusKey]
                            else
                                false
                        else
                            false
                    if not nodeFinished then
                        allFinished <- false
                if not allFinished then
                    unfinishedNodes <- unfinishedNodes + 1
        
        totals.["verworfen"] <- unassigned + unresolved + unfinishedNodes
        Map.ofSeq (totals |> Seq.map (fun kvp -> (kvp.Key, kvp.Value)))
    
    while clock() < unbox<float> cycle.["ende"] do
        for phase in ["external"; "hybrid"] do
            if clock() >= unbox<float> cycle.["ende"] then
                return finish()
            
            if cycle.ContainsKey("nodes") && cycle.["nodes"] :? list<string> then
                let cycleNodes = unbox<list<string>> cycle.["nodes"]
                for node in cycleNodes do
                    if clock() >= unbox<float> cycle.["ende"] then
                        return finish()
                    
                    let nodeStatus = 
                        if cycle.ContainsKey("status") && cycle.["status"] :? Dictionary<string, obj> then
                            let statusDict = unbox<Dictionary<string, obj>> cycle.["status"]
                            if not (statusDict.ContainsKey(node)) then
                                let newNodeStatus = Dictionary<string, obj>()
                                statusDict.[node] <- box newNodeStatus
                                newNodeStatus
                            else
                                unbox<Dictionary<string, obj>> statusDict.[node]
                        else
                            let newStatus = Dictionary<string, obj>()
                            cycle.["status"] <- box newStatus
                            let newNodeStatus = Dictionary<string, obj>()
                            newStatus.[node] <- box newNodeStatus
                            newNodeStatus
                    
                    let finishedKey = phase + "_finished"
                    if nodeStatus.ContainsKey(finishedKey) && unbox<bool> nodeStatus.[finishedKey] then
                        ()
                    elif phase = "hybrid" && (not (nodeStatus.ContainsKey("external_finished")) || not (unbox<bool> nodeStatus.["external_finished"])) then
                        ()
                    else
                        let result = runPass node phase (unbox<float> cycle.["ende"])
                        add result
                        if result.zeitfenster_abgelaufen then
                            return finish()
                        if not result.node_nicht_verfuegbar && result.gestartet > 0 then
                            finishPhase nodeStatus phase
                            save(state)
        
        let mutable progress = 0
        let mutable failed = false
        
        if cycle.ContainsKey("nodes") && cycle.["nodes"] :? list<string> then
            let cycleNodes = unbox<list<string>> cycle.["nodes"]
            for node in cycleNodes do
                if clock() >= unbox<float> cycle.["ende"] then
                    break
                
                if Set.contains node localNodes && 
                   (cycle.ContainsKey("status") && cycle.["status"] :? Dictionary<string, obj> &&
                    let statusDict = unbox<Dictionary<string, obj>> cycle.["status"]
                    statusDict.ContainsKey(node) && statusDict.[node] :? Dictionary<string, obj> &&
                    let nodeStatus = unbox<Dictionary<string, obj>> statusDict.[node]
                    nodeStatus.ContainsKey("hybrid_finished") && unbox<bool> nodeStatus.["hybrid_finished"]) then
                    
                    let result = runPass node "local" (unbox<float> cycle.["ende"])
                    add result
                    progress <- progress + result.erzeugt
                    failed <- failed || (result.verworfen > 0 || result.node_nicht_verfuegbar)
                    if result.zeitfenster_abgelaufen then
                        return finish()
        
        if progress = 0 then
            let mutable pending = false
            if state.ContainsKey(pendingCollection) && state.[pendingCollection] :? Dictionary<string, obj> then
                let pendingDict = unbox<Dictionary<string, obj>> state.[pendingCollection]
                for entry in pendingDict.Values do
                    if entry :? Dictionary<string, obj> then
                        let entryDict = unbox<Dictionary<string, obj>> entry
                        if entryDict.ContainsKey("status") && unbox<string> entryDict.["status"] = "failed" &&
                           entryDict.ContainsKey("job") && entryDict.["job"] :? Dictionary<string, obj> then
                            
                            let job = unbox<Dictionary<string, obj>> entryDict.["job"]
                            if job.ContainsKey("model_phase") && 
                               unbox<string> job.["model_phase"] |> Set.contains (Set.ofList ["external"; "hybrid"; "local"]) &&
                               entryDict.ContainsKey("failed_at") && entryDict.["failed_at"] :? float then
                                
                                let failedAt = unbox<float> entryDict.["failed_at"]
                                if failedAt >= unbox<float> cycle.["start"] then
                                    pending <- true
            
            // A missing node is retained as unfinished, but must not hold the
            // manager lock for hours when no runnable work remains.
            if not (failed || pending) then
                break
            
            let remaining = unbox<float> cycle.["ende"] - clock()
            if remaining <= 0.0 then
                break
            sleep(Math.Min(300.0, remaining))
    
    finish()
