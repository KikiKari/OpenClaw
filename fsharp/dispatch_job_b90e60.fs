// abstraction-provenance: {"artifact_sha256": "bee20aec97123e7f6d53ad2856ee7a05d708cd7c40f07e8c427d17c5bbe49203", "source_sha256": "b90e6088073aafc8bfc77b52ab627566c84180d458ce85805f058c9c9482dc0a", "target_language": "fsharp"}
// dispatch_job.py — portiert nach fsharp
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

module DispatchJob

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Text.Json

let private makeConfig (fields: (string * obj) list) =
    fields |> Map.ofList

let NODES: Map<string, Map<string, obj>> =
    [
        "node1", makeConfig [ "always_available", box true; "capacity", box "medium"; "priority", box 3; "description", box "Gateway" ]
        "node2", makeConfig [ "always_available", box false; "capacity", box "high"; "priority", box 1; "description", box "ARM Server" ]
        "node3", makeConfig [ "always_available", box false; "capacity", box "medium"; "priority", box 4; "description", box "AMD Server" ]
        "node4", makeConfig [ "always_available", box false; "capacity", box "low"; "priority", box 5; "device", box "Redmi Note 11S" ]
        "node5", makeConfig [ "always_available", box false; "capacity", box "high"; "priority", box 2; "device", box "openclaw-node5-abstractions (Lenovo)" ]
        "node6", makeConfig [ "always_available", box false; "device", box "Lenovo (Docker)" ]
    ]
    |> Map.ofList

let NODE_NAMES: Map<string, Set<string>> =
    [
        "node2", set [ "openclaw-node2"; "arm64-node"; "v2202604104722449961"; "v2202604104722449961.taild25fea.ts.net"; "100.82.198.122" ]
        "node3", set [ "openclaw-node3"; "openclaw-node3.taild25fea.ts.net"; "100.73.154.125" ]
        "node4", set [ "openclaw-node4"; "redmi-note-11s"; "redmi-note-11s.taild25fea.ts.net"; "100.94.134.39" ]
        "node5", set [ "openclaw-node5-abstractions"; "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202" ]
        "node6", set [ "openclaw-node6" ]
    ]
    |> Map.ofList

let private jsonProperty (element: JsonElement) (name: string) =
    let mutable value = Unchecked.defaultof<JsonElement>
    if element.ValueKind = JsonValueKind.Object && element.TryGetProperty(name, &value) then
        Some value
    else
        None

let private jsonStringValue (element: JsonElement) =
    match element.ValueKind with
    | JsonValueKind.String -> element.GetString()
    | JsonValueKind.Null -> "None"
    | JsonValueKind.True -> "True"
    | JsonValueKind.False -> "False"
    | _ -> element.ToString()

/// Return mapped OpenClaw connection states; None indicates lookup failure.
let fetch_node_status () : Map<string, bool> option =
    try
        use process = new Process()
        process.StartInfo <- ProcessStartInfo("openclaw")
        process.StartInfo.UseShellExecute <- false
        process.StartInfo.RedirectStandardOutput <- true
        process.StartInfo.RedirectStandardError <- true
        process.StartInfo.ArgumentList.Add("nodes")
        process.StartInfo.ArgumentList.Add("status")
        process.StartInfo.ArgumentList.Add("--json")

        if not (process.Start()) then
            None
        else
            let stdoutTask = process.StandardOutput.ReadToEndAsync()
            let stderrTask = process.StandardError.ReadToEndAsync()

            if not (process.WaitForExit(10000)) then
                try process.Kill(true) with _ -> ()
                None
            else
                let output = stdoutTask.GetAwaiter().GetResult()
                stderrTask.GetAwaiter().GetResult() |> ignore

                if process.ExitCode <> 0 then
                    None
                else
                    use document = JsonDocument.Parse(output)
                    let root = document.RootElement

                    match jsonProperty root "nodes" with
                    | Some nodes when nodes.ValueKind = JsonValueKind.Array ->
                        let states = Dictionary<string, bool>()
                        for node in NODE_NAMES do
                            states[node.Key] <- false

                        for item in nodes.EnumerateArray() do
                            if item.ValueKind = JsonValueKind.Object then
                                let names =
                                    [ "displayName"; "nodeId"; "remoteIp" ]
                                    |> List.choose (fun key -> jsonProperty item key)
                                    |> List.map (fun value -> jsonStringValue value |> fun name -> name.ToLowerInvariant())
                                    |> Set.ofList

                                let connected =
                                    match jsonProperty item "connected" with
                                    | Some value -> value.ValueKind = JsonValueKind.True
                                    | None -> false

                                if connected then
                                    for KeyValue(node, aliases) in NODE_NAMES do
                                        if not (Set.intersect names aliases).IsEmpty then
                                            states[node] <- true

                        states["node1"] <- true
                        states |> Seq.map (fun pair -> pair.Key, pair.Value) |> Map.ofSeq |> Some
                    | _ -> None
    with
    | :? IOException
    | :? UnauthorizedAccessException
    | :? System.ComponentModel.Win32Exception
    | :? InvalidOperationException
    | :? JsonException
    | :? FormatException
    | :? ArgumentException
    | :? System.Threading.Tasks.TaskCanceledException -> None

let private jobWeightBytes (scriptPath: string) (targetLangsCount: int) =
    let size = FileInfo(scriptPath).Length
    size * int64 targetLangsCount

type JobDispatcher() =

    /// Bewertet Job-Gewicht
    member _.GetJobWeight(scriptPath: string, targetLangsCount: int) =
        if not (File.Exists(scriptPath) || Directory.Exists(scriptPath)) then
            "medium"
        else
            let totalWork = jobWeightBytes scriptPath targetLangsCount

            if totalWork > 50000L then
                "heavy"
            elif totalWork > 10000L then
                "medium"
            else
                "light"

    member this.GetJobWeight(scriptPath: string) =
        this.GetJobWeight(scriptPath, 1)

    /// Wählt besten Node basierend auf Job-Gewicht
    member _.SelectNode(jobWeight: string) : string option =
        let preferred =
            match jobWeight with
            | "heavy" -> [ "node1"; "node2"; "node5"; "node6" ]
            | "medium" -> [ "node1"; "node2"; "node3"; "node6" ]
            | "light" -> [ "node2"; "node1"; "node3"; "node4" ]
            | _ -> invalidArg "jobWeight" (sprintf "Unknown job weight: %s" jobWeight)

        let states = fetch_node_status ()
        preferred
        |> List.tryFind (fun nodeId ->
            match states with
            | Some values -> Map.tryFind nodeId values = Some true
            | None -> false)

    /// Use the live connection state rather than static availability.
    member _.CheckNodeAvailable(nodeId: string) =
        match fetch_node_status () with
        | Some states -> Map.tryFind nodeId states = Some true
        | None -> false

    member _.ExecuteTranslation(job: Dictionary<string, obj>, transport: Dictionary<string, obj> -> obj) =
        execute_translation job (Some transport)

    /// Check Node4 (Redmi).
    member this.CheckMobileOnline() =
        this.CheckNodeAvailable("node4")

    /// Dispatched Job und gibt Info zurück
    member this.Dispatch
        (jobScript: string,
         ?targetLangs: string list,
         ?sourceText: string,
         ?sourceLanguage: string) : Dictionary<string, obj> =
        let languages = defaultArg targetLangs [ "perl5" ]
        let weight = this.GetJobWeight(jobScript, languages.Length)
        let selectedNode = this.SelectNode(weight)

        let translationJobs =
            languages
            |> List.map (fun language ->
                let job = Dictionary<string, obj>()
                job["job_id"] <- box (Guid.NewGuid().ToString())
                job["source"] <- box jobScript
                job["target_language"] <- box language
                job["selected_node"] <- (selectedNode |> Option.map box |> Option.defaultValue null)

                match sourceText with
                | Some text -> job["source_text"] <- box text
                | None -> ()

                match sourceLanguage with
                | Some languageName -> job["source_language"] <- box languageName
                | None -> ()

                job)
            |> List.toArray

        let result = Dictionary<string, obj>()
        result["job"] <- box jobScript
        result["weight"] <- box weight
        result["selected_node"] <- (selectedNode |> Option.map box |> Option.defaultValue null)
        result["target_langs"] <- box languages
        result["translation_jobs"] <- box translationJobs
        result["status"] <- box (if selectedNode.IsSome then "selected" else "unavailable")
        result

let private tryGet (dictionary: Dictionary<string, obj>) (key: string) =
    match dictionary.TryGetValue(key) with
    | true, value -> value
    | false, _ -> null

/// Execute via a supplied transport and verify its result belongs to the job.
let execute_translation
    (job: Dictionary<string, obj>)
    (transport: (Dictionary<string, obj> -> obj) option) : string =
    let selectedNode = tryGet job "selected_node"

    if isNull selectedNode || selectedNode.Equals(box "") || transport.IsNone then
        raise (InvalidOperationException("no verified node or authorized translation transport"))

    let responseObject = transport.Value job

    match responseObject with
    | :? Dictionary<string, obj> as response ->
        for key in [ "job_id"; "selected_node"; "target_language" ] do
            if not (Object.Equals(tryGet response key, tryGet job key)) then
                raise (ArgumentException("transport response does not match job"))

        let code = tryGet response "code"
        let status = tryGet response "status"

        match status, code with
        | (:? string as statusText), (:? string as codeText)
            when statusText = "ok" && not (String.IsNullOrWhiteSpace(codeText)) ->
            codeText
        | _ ->
            raise (ArgumentException("translation did not complete with code"))
    | _ ->
        raise (ArgumentException("invalid transport response"))

/// Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag.
let dispatch_abstraction_job (jobScript: string) (targetLangs: string list) =
    let dispatcher = JobDispatcher()
    dispatcher.Dispatch(jobScript, targetLangs = targetLangs)

/// Only count live, device-bound attempts, never historic completions.
let gateway_pass_limit
    (node: string)
    (available: IDictionary<string, obj>)
    (current: obj)
    (busy: obj) : int =
    let nodeIsKnown = NODES.ContainsKey(node)

    let availableValue =
        match available.TryGetValue(node) with
        | true, value -> value
        | false, _ -> null

    if not nodeIsKnown || not (Object.Equals(availableValue, box true)) then
        0
    else
        let device =
            match available.TryGetValue("node_ids") with
            | true, (:? IDictionary<string, obj> as nodeIds) ->
                match nodeIds.TryGetValue(node) with
                | true, value -> value
                | false, _ -> null
            | _ -> null

        let busyCount =
            match busy with
            | :? int as value -> Some value
            | :? int64 as value when value >= int64 Int32.MinValue && value <= int64 Int32.MaxValue -> Some(int value)
            | _ -> None

        match busyCount with
        | Some count when not (isNull device) && Object.Equals(device, current) && count >= 0 ->
            max 0 (4 - count)
        | _ -> 0

let private printUsage () =
    eprintfn "usage: dispatch_job.py --job JOB [--langs LANGS] [--weight {light,medium,heavy}] [--execute]"

let main (argv: string array) =
    let mutable jobPath: string option = None
    let mutable langs = "perl5"
    let mutable forcedWeight: string option = None
    let mutable execute = false
    let mutable parseError: string option = None
    let mutable index = 0

    while index < argv.Length && parseError.IsNone do
        let argument = argv[index]
        let takesValue optionName =
            if index + 1 >= argv.Length then
                parseError <- Some(sprintf "argument %s: expected one argument" optionName)
                None
            else
                index <- index + 1
                Some argv[index]

        match argument with
        | "--job"
        | "-j" ->
            match takesValue argument with
            | Some value -> jobPath <- Some value
            | None -> ()
        | "--langs"
        | "-l" ->
            match takesValue argument with
            | Some value -> langs <- value
            | None -> ()
        | "--weight"
        | "-w" ->
            match takesValue argument with
            | Some value when [ "light"; "medium"; "heavy" ] |> List.contains value ->
                forcedWeight <- Some value
            | Some value ->
                parseError <- Some(sprintf "argument %s: invalid choice: '%s' (choose from 'light', 'medium', 'heavy')" argument value)
            | None -> ()
        | "--execute"
        | "-x" -> execute <- true
        | _ -> parseError <- Some(sprintf "unrecognized arguments: %s" argument)

        index <- index + 1

    match parseError with
    | Some error ->
        printUsage ()
        eprintfn "dispatch_job.py: error: %s" error
        2
    | None when jobPath.IsNone ->
        printUsage ()
        eprintfn "dispatch_job.py: error: the following arguments are required: --job/-j"
        2
    | None ->
        let path = jobPath.Value

        if not (File.Exists(path) || Directory.Exists(path)) then
            printfn "❌ Job not found: %s" path
            1
        else
            let dispatcher = JobDispatcher()
            let targetLangs = langs.Split(',', StringSplitOptions.None) |> Array.toList
            let weight =
                match forcedWeight with
                | Some value -> value
                | None -> dispatcher.GetJobWeight(path, targetLangs.Length)

            let selectedNode = dispatcher.SelectNode(weight)
            let selectedNodeText = selectedNode |> Option.defaultValue "None"
            let size = FileInfo(path).Length

            printfn "📦 Job Dispatch Information"
            printfn "%s" (String.replicate 50 "=")
            printfn "Job: %s" path
            printfn "Size: %d bytes" size
            printfn "Target langs: %s" (String.Join(", ", targetLangs))
            printfn "Job weight: %s" weight
            printfn "Selected node: %s" selectedNodeText
            printfn "%s" (String.replicate 50 "=")

            if execute then
                eprintfn "\nTranslation dispatch on %s is not implemented." selectedNodeText
                1
            else
                let executable =
                    if argv.Length > 0 then
                        Environment.GetCommandLineArgs()[0]
                    else
                        "dispatch_job.py"

                printfn "\n💡 To execute: %s --job %s --execute" executable path
                0

[<EntryPoint>]
let entryPoint argv =
    main argv
