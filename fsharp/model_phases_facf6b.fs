// abstraction-provenance: {"artifact_sha256": "7a7be86622892a17e8d9534955448c14fcb246cfa0505400dee678b17048f18e", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "fsharp"}
// model_phases.py — portiert nach fsharp
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

module ModelPhases

open System
open System.Collections
open System.Collections.Generic

type ObjectMap = IDictionary<string, obj>

type GatewayCycleOptions =
    {
        Clock: unit -> float
        Sleep: float -> unit
        Duration: float
        PendingCollection: string
        Priority: obj option
        RepeatExternal: seq<string>
    }

let private newMap () : ObjectMap =
    Dictionary<string, obj>() :> ObjectMap

let private tryGet (map: ObjectMap) (key: string) =
    match map.TryGetValue(key) with
    | true, value -> Some value
    | _ -> None

let private getOr (map: ObjectMap) (key: string) (fallback: obj) =
    match tryGet map key with
    | Some value -> value
    | None -> fallback

let private setValue (map: ObjectMap) (key: string) (value: obj) =
    map.[key] <- value

let private asMap (value: obj) =
    match value with
    | :? ObjectMap as map -> Some map
    | _ -> None

let private pythonTruthy (value: obj) =
    match value with
    | null -> false
    | :? bool as b -> b
    | :? string as s -> not (String.IsNullOrEmpty s)
    | :? int as n -> n <> 0
    | :? int64 as n -> n <> 0L
    | :? float as n -> n <> 0.0
    | :? double as n -> n <> 0.0
    | :? decimal as n -> n <> 0M
    | :? ICollection as collection -> collection.Count > 0
    | _ -> true

let private asFloat (value: obj) =
    match value with
    | :? float as n -> n
    | :? double as n -> n
    | :? int as n -> float n
    | :? int64 as n -> float n
    | :? decimal as n -> float n
    | _ -> 0.0

let private asCount (value: obj) =
    match value with
    | :? int as n -> n
    | :? int64 as n -> int n
    | :? float as n -> int n
    | :? double as n -> int n
    | :? decimal as n -> int n
    | _ -> 0

let private getTruthy (map: ObjectMap) (key: string) =
    tryGet map key |> Option.exists pythonTruthy

let private phaseModels =
    dict [
        "external",
        [
            "openrouter/deepseek/deepseek-v4.1-flash-1017"
            "openrouter/z-ai/glm-5.3"
            "openrouter/qwen/qwen3-coder-next"
            "openai/gpt-6-luna"
        ]
        "hybrid",
        [
            "ollama/gemma4:12b"
            "ollama/qwen3.5:9b"
            "openai/gpt-6-luna"
            "openrouter/auto-code"
        ]
        "local",
        [
            "ollama/mimo-v2.6:9b"
            "ollama/qwen3.5:9b"
            "ollama/gemma4:12b"
            "ollama/qwen3.5:4b"
            "ollama/gemma4:e4b"
        ]
    ]

let PHASE_MODELS = phaseModels

let models_for_phase (phase: string) (override: string option) =
    match phaseModels.TryGetValue(phase) with
    | true, models ->
        match override with
        | Some model when not (String.IsNullOrEmpty model) -> [ model ]
        | _ -> List.ofSeq models
    | _ -> raise (ArgumentException("unknown translation phase"))

let next_phase (node_state: ObjectMap) (cycle_end: float) (now: float) =
    if now >= cycle_end then
        None
    elif not (getTruthy node_state "external_finished") then
        Some "external"
    elif not (getTruthy node_state "hybrid_finished") then
        Some "hybrid"
    else
        Some "local"

/// Mark an external or hybrid pass complete, including terminal failure.
let finish_phase (node_state: ObjectMap) (phase: string) =
    if phase = "external" then
        setValue node_state "external_finished" (box true)
    elif phase = "hybrid" then
        if not (getTruthy node_state "external_finished") then
            raise (ArgumentException("external phase has not finished"))
        setValue node_state "hybrid_finished" (box true)
    elif phase <> "local" then
        raise (ArgumentException("unknown translation phase"))

let private isNumericButNotBool (value: obj) =
    match value with
    | :? bool -> false
    | :? int
    | :? int64
    | :? float
    | :? double
    | :? decimal -> true
    | _ -> false

let private currentUnixTime () =
    DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() |> float |> fun milliseconds -> milliseconds / 1000.0

let can_retry_failed (entry: obj) (phase: string) (now: float option) =
    match asMap entry with
    | None -> false
    | Some entryMap ->
        if getOr entryMap "status" null <> box "failed" then
            false
        else
            match tryGet entryMap "job" |> Option.bind asMap with
            | None -> false
            | Some job ->
                let old = getOr job "model_phase" null
                if (old = box "external" && phase = "hybrid")
                   || (old = box "hybrid" && phase = "local") then
                    true
                else
                    let retryableCapacity = getOr entryMap "failure_reason" null = box "worker_capacity"
                    match tryGet entryMap "failed_at" with
                    | Some failedAt when old = box phase
                                         && (phase = "local" || retryableCapacity)
                                         && isNumericButNotBool failedAt ->
                        let currentTime = defaultArg now (currentUnixTime ())
                        currentTime - asFloat failedAt >= 300.0
                    | _ -> false

let default_gateway_cycle_options =
    {
        Clock = currentUnixTime
        Sleep = fun seconds -> Threading.Thread.Sleep(TimeSpan.FromSeconds(seconds))
        Duration = 6.0 * 60.0 * 60.0
        PendingCollection = "auftraege"
        Priority = None
        RepeatExternal = Seq.empty
    }

let run_gateway_cycle_with_options
    (state: ObjectMap)
    (nodes: seq<string>)
    (local_nodes: seq<string>)
    (run_pass: string -> string -> float -> ObjectMap)
    (save: ObjectMap -> unit)
    (options: GatewayCycleOptions)
    : ObjectMap =

    if options.Duration <= 0.0 then
        raise (ArgumentException("cycle duration must be positive"))

    let now = options.Clock ()
    let existingCycle = tryGet state "modellzyklus" |> Option.bind asMap

    let cycle =
        match existingCycle with
        | Some existing when now < asFloat (getOr existing "ende" (box 0.0)) ->
            existing
        | _ ->
            let cycle = newMap ()
            let uniqueNodes = nodes |> Seq.distinct |> Seq.toList
            setValue cycle "start" (box now)
            setValue cycle "ende" (box (now + options.Duration))
            setValue cycle "nodes" (box uniqueNodes)
            setValue cycle "status" (box (newMap ()))
            match options.Priority with
            | Some priority -> setValue cycle "prioritaet" priority
            | None -> ()
            setValue state "modellzyklus" (box cycle)
            save state
            cycle

    let cycleStart = asFloat (getOr cycle "start" (box 0.0))
    let cycleEnd = asFloat (getOr cycle "ende" (box 0.0))
    let cycleNodes =
        match getOr cycle "nodes" null with
        | :? (string list) as values -> values
        | :? (seq<string>) as values -> Seq.toList values
        | _ -> []

    let status =
        tryGet cycle "status"
        |> Option.bind asMap
        |> Option.defaultWith newMap

    let totals = newMap ()
    setValue totals "erzeugt" (box 0)
    setValue totals "uebersprungen" (box 0)
    setValue totals "verworfen" (box 0)
    setValue totals "dateien" (box 0)

    let mutable unassigned = 0

    let add (result: ObjectMap) =
        for key in [ "erzeugt"; "uebersprungen"; "verworfen"; "dateien" ] do
            let current = asCount (getOr totals key (box 0))
            let added = asCount (getOr result key (box 0))
            setValue totals key (box (current + added))
        unassigned <- unassigned + asCount (getOr result "nicht_zugeordnet" (box 0))

    let finish () =
        let mutable unresolved = 0

        match tryGet state options.PendingCollection |> Option.bind asMap with
        | Some pending ->
            for entryValue in pending.Values do
                match asMap entryValue with
                | None -> ()
                | Some entry ->
                    match tryGet entry "job" |> Option.bind asMap with
                    | None -> ()
                    | Some job ->
                        if asFloat (getOr job "model_cycle" (box Double.NaN)) = cycleStart
                           && (getOr entry "status" null <> box "completed"
                               || not (getTruthy entry "accepted")) then
                            unresolved <- unresolved + 1
        | None -> ()

        let mutable unfinishedNodes = 0
        for node in cycleNodes do
            let nodeState =
                tryGet status node
                |> Option.bind asMap
                |> Option.defaultWith newMap

            if not (getTruthy nodeState "external_finished"
                    && getTruthy nodeState "hybrid_finished") then
                unfinishedNodes <- unfinishedNodes + 1

        setValue totals "verworfen" (box (unassigned + unresolved + unfinishedNodes))
        totals

    let localNodeSet = HashSet<string>(local_nodes)
    let repeatExternalSet = HashSet<string>(options.RepeatExternal)

    let mutable idleRounds = 0
    let mutable shouldContinue = true
    let mutable finishedResult: ObjectMap option = None

    while shouldContinue && options.Clock () < cycleEnd do
        let mutable started = 0

        for phase in [ "external"; "hybrid" ] do
            for node in cycleNodes do
                if options.Clock () >= cycleEnd then
                    finishedResult <- Some (finish ())
                    shouldContinue <- false
                else
                    let nodeState =
                        match tryGet status node |> Option.bind asMap with
                        | Some existing -> existing
                        | None ->
                            let created = newMap ()
                            setValue status node (box created)
                            created

                    let phaseFinished = getTruthy nodeState (phase + "_finished")
                    let hybridBlocked =
                        phase = "hybrid" && not (getTruthy nodeState "external_finished")

                    if not phaseFinished && not hybridBlocked && shouldContinue then
                        let result = run_pass node phase cycleEnd
                        started <- started + asCount (getOr result "gestartet" (box 0))
                        add result

                        if getTruthy result "zeitfenster_abgelaufen" then
                            finishedResult <- Some (finish ())
                            shouldContinue <- false
                        elif not (getTruthy result "node_nicht_verfuegbar") then
                            finish_phase nodeState phase
                            save state

        if shouldContinue then
            let mutable progress = 0
            let mutable failed = false

            for node in cycleNodes do
                if options.Clock () < cycleEnd then
                    let nodeState =
                        tryGet status node
                        |> Option.bind asMap
                        |> Option.defaultWith newMap

                    let eligible =
                        (localNodeSet.Contains(node) || repeatExternalSet.Contains(node))
                        && getTruthy nodeState "hybrid_finished"

                    if eligible then
                        let phase = if localNodeSet.Contains(node) then "local" else "external"
                        let result = run_pass node phase cycleEnd
                        started <- started + asCount (getOr result "gestartet" (box 0))
                        add result
                        progress <- progress + asCount (getOr result "erzeugt" (box 0))
                        failed <-
                            failed
                            || getTruthy result "verworfen"
                            || getTruthy result "node_nicht_verfuegbar"

                        if getTruthy result "zeitfenster_abgelaufen" then
                            finishedResult <- Some (finish ())
                            shouldContinue <- false
                else
                    ()

            if shouldContinue then
                if progress > 0 then
                    idleRounds <- 0

                if progress = 0 then
                    // Ignore historical failures. Allow one further pass for late results.
                    idleRounds <- if started > 0 then 0 else idleRounds + 1

                    if idleRounds >= 2 then
                        shouldContinue <- false
                    elif started = 0 then
                        options.Sleep (min 15.0 (max 0.0 (cycleEnd - options.Clock ())))
                    else
                        let remaining = cycleEnd - options.Clock ()
                        if remaining <= 0.0 then
                            shouldContinue <- false
                        else
                            options.Sleep (min 30.0 remaining)

    match finishedResult with
    | Some result -> result
    | None -> finish ()

let run_gateway_cycle
    (state: ObjectMap)
    (nodes: seq<string>)
    (local_nodes: seq<string>)
    (run_pass: string -> string -> float -> ObjectMap)
    (save: ObjectMap -> unit)
    : ObjectMap =
    run_gateway_cycle_with_options state nodes local_nodes run_pass save default_gateway_cycle_options
