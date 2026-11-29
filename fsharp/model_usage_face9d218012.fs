// abstraction-provenance: {"artifact_sha256": "5a74bc33361965f287e23d52de7cc98fb2d75755cf7f5fceab98d92a827ab26e", "source_sha256": "502dcda47466a4ab74da59badbe4b12c4782ed031c43d5038f8bd8534373cd35", "target_language": "fsharp"}
// model_usage.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/model-usage/scripts/model_usage.py
// auch in: OpenClaw@gateway2:skills/model-usage/scripts/model_usage.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Summarize CodexBar local cost usage by model.
//
// Defaults to current model (most recent daily entry), or list all models.

open System
open System.Diagnostics
open System.IO
open System.Text.Json
open System.Text.Json.Serialization

let eprint (msg: string) =
    Console.Error.WriteLine msg

let runCodexbarCost (provider: string) : JsonElement =
    let cmd = ["codexbar"; "cost"; "--format"; "json"; "--provider"; provider]
    try
        use proc = new Process()
        proc.StartInfo.FileName <- "codexbar"
        proc.StartInfo.Arguments <- String.concat " " ["cost"; "--format"; "json"; "--provider"; provider]
        proc.StartInfo.UseShellExecute <- false
        proc.StartInfo.RedirectStandardOutput <- true
        proc.StartInfo.RedirectStandardError <- true
        ignore <| proc.Start()
        let output = proc.StandardOutput.ReadToEnd()
        let exitCode = proc.WaitForExit()
        if exitCode <> 0 then
            failwith $"codexbar cost failed (exit %d{exitCode})."
        JsonDocument.Parse(output).RootElement
    with
    | :? FileNotFoundException ->
        failwith "codexbar not found on PATH. Install CodexBar CLI first."
    | ex ->
        failwith $"Failed to run codexbar: %s{ex.Message}"

let loadPayload (inputPath: string option) (provider: string) : JsonElement =
    let data =
        match inputPath with
        | Some "-" ->
            let raw = Console.In.ReadToEnd()
            JsonDocument.Parse(raw).RootElement
        | Some path ->
            let raw = File.ReadAllText(path)
            JsonDocument.Parse(raw).RootElement
        | None ->
            runCodexbarCost provider

    match data.ValueKind with
    | JsonValueKind.Object ->
        data
    | JsonValueKind.Array ->
        let mutable found = None
        for i = 0 to data.GetArrayLength() - 1 do
            let entry = data.[i]
            if entry.ValueKind = JsonValueKind.Object then
                match entry.TryGetProperty("provider") with
                | true, prov when prov.GetString() = provider ->
                    found <- Some entry
                | _ -> ()
        match found with
        | Some elem -> elem
        | None -> failwith $"Provider '%s{provider}' not found in codexbar payload."
    | _ ->
        failwith "Unsupported JSON input format."

type ModelCost = {
    model: string
    cost: float
}

let parseDailyEntries (payload: JsonElement) : JsonElement list =
    match payload.TryGetProperty("daily") with
    | true, daily when daily.ValueKind = JsonValueKind.Array ->
        let mutable result = []
        for i = 0 to daily.GetArrayLength() - 1 do
            let entry = daily.[i]
            if entry.ValueKind = JsonValueKind.Object then
                result <- entry :: result
        List.rev result
    | _ -> []

let parseDate (value: string) : DateTime option =
    match DateTime.TryParseExact(value, "yyyy-MM-dd", null, Globalization.DateTimeStyles.None) with
    | true, dt -> Some dt
    | false, _ -> None

let filterByDays (entries: JsonElement list) (days: int option) : JsonElement list =
    match days with
    | None -> entries
    | Some n ->
        let cutoff = DateTime.Today.AddDays(float (1 - n))
        entries
        |> List.filter (fun entry ->
            match entry.TryGetProperty("date") with
            | true, dateProp ->
                match parseDate (dateProp.GetString()) with
                | Some dt -> dt >= cutoff
                | None -> false
            | false -> false
        )

let aggregateCosts (entries: JsonElement list) : Map<string, float> =
    let mutable totals = Map.empty
    for entry in entries do
        match entry.TryGetProperty("modelBreakdowns") with
        | true, breakdowns when breakdowns.ValueKind = JsonValueKind.Array ->
            for i = 0 to breakdowns.GetArrayLength() - 1 do
                let item = breakdowns.[i]
                if item.ValueKind = JsonValueKind.Object then
                    match item.TryGetProperty("modelName"), item.TryGetProperty("cost") with
                    | (true, model), (true, cost) ->
                        match model.GetString(), cost.TryGetDouble() with
                        | modelName, true, costValue ->
                            let current = defaultArg (Map.tryFind modelName totals) 0.0
                            totals <- Map.add modelName (current + costValue) totals
                        | _ -> ()
                    | _ -> ()
        | _ -> ()
    totals

let pickCurrentModel (entries: JsonElement list) : string option * string option =
    if List.isEmpty entries then
        None, None
    else
        let sortedEntries = 
            entries 
            |> List.sortBy (fun entry ->
                match entry.TryGetProperty("date") with
                | true, dateProp -> dateProp.GetString()
                | false -> ""
            )
            |> List.rev
        
        for entry in sortedEntries do
            match entry.TryGetProperty("modelBreakdowns") with
            | true, breakdowns when breakdowns.ValueKind = JsonValueKind.Array && breakdowns.GetArrayLength() > 0 ->
                let mutable scored = []
                for i = 0 to breakdowns.GetArrayLength() - 1 do
                    let item = breakdowns.[i]
                    if item.ValueKind = JsonValueKind.Object then
                        match item.TryGetProperty("modelName"), item.TryGetProperty("cost") with
                        | (true, model), (true, cost) ->
                            match model.GetString(), cost.TryGetDouble() with
                            | modelName, true, costValue ->
                                scored <- { model = modelName; cost = costValue } :: scored
                            | _ -> ()
                        | _ -> ()
                
                if not (List.isEmpty scored) then
                    let sortedScored = scored |> List.sortByDescending (fun x -> x.cost)
                    let topModel = sortedScored.Head.model
                    let dateStr = 
                        match entry.TryGetProperty("date") with
                        | true, dateProp -> Some (dateProp.GetString())
                        | false -> None
                    return (Some topModel, dateStr)
            
            | _ ->
                match entry.TryGetProperty("modelsUsed") with
                | true, models when models.ValueKind = JsonValueKind.Array && models.GetArrayLength() > 0 ->
                    let lastIndex = models.GetArrayLength() - 1
                    let last = models.[lastIndex]
                    if last.ValueKind = JsonValueKind.String then
                        let model = last.GetString()
                        let dateStr = 
                            match entry.TryGetProperty("date") with
                            | true, dateProp -> Some (dateProp.GetString())
                            | false -> None
                        return (Some model, dateStr)
                | _ -> ()
        
        None, None

let usd (value: float option) : string =
    match value with
    | None -> "—"
    | Some v -> sprintf "$%.2f" v

let latestDayCost (entries: JsonElement list) (model: string) : string option * float option =
    if List.isEmpty entries then
        None, None
    else
        let sortedEntries = 
            entries 
            |> List.sortBy (fun entry ->
                match entry.TryGetProperty("date") with
                | true, dateProp -> dateProp.GetString()
                | false -> ""
            )
            |> List.rev
        
        for entry in sortedEntries do
            match entry.TryGetProperty("modelBreakdowns") with
            | true, breakdowns when breakdowns.ValueKind = JsonValueKind.Array ->
                for i = 0 to breakdowns.GetArrayLength() - 1 do
                    let item = breakdowns.[i]
                    if item.ValueKind = JsonValueKind.Object then
                        match item.TryGetProperty("modelName") with
                        | true, modelName when modelName.GetString() = model ->
                            match item.TryGetProperty("cost") with
                            | true, cost when cost.TryGetDouble() ->
                                let costValue = cost.GetDouble()
                                let dateStr = 
                                    match entry.TryGetProperty("date") with
                                    | true, dateProp -> Some (dateProp.GetString())
                                    | false -> None
                                return (dateStr, Some costValue)
                            | _ -> ()
                        | _ -> ()
            | _ -> ()
        
        None, None

let renderTextCurrent 
    (provider: string)
    (model: string)
    (latestDate: string option)
    (totalCost: float option)
    (latestCost: float option)
    (latestCostDate: string option)
    (entryCount: int)
    : string =
    
    let lines = [
        sprintf "Provider: %s" provider
        sprintf "Current model: %s" model
    ]
    
    let lines = 
        match latestDate with
        | Some date -> lines @ [sprintf "Latest model date: %s" date]
        | None -> lines
    
    let lines = lines @ [sprintf "Total cost (rows): %s" (usd totalCost)]
    
    let lines = 
        match latestCostDate with
        | Some date -> lines @ [sprintf "Latest day cost: %s (%s)" (usd latestCost) date]
        | None -> lines
    
    let lines = lines @ [sprintf "Daily rows: %d" entryCount]
    String.concat Environment.NewLine lines

let renderTextAll (provider: string) (totals: Map<string, float>) : string =
    let lines = [
        sprintf "Provider: %s" provider
        "Models:"
    ]
    
    let sortedTotals = 
        totals 
        |> Map.toList 
        |> List.sortByDescending snd
    
    let modelLines = 
        sortedTotals
        |> List.map (fun (model, cost) -> sprintf "- %s: %s" model (usd (Some cost)))
    
    String.concat Environment.NewLine (lines @ modelLines)

type CurrentJson = {
    provider: string
    mode: string
    model: string
    latestModelDate: string option
    totalCostUSD: float option
    latestDayCostUSD: float option
    latestDayCostDate: string option
    dailyRowCount: int
}

type ModelEntry = {
    model: string
    totalCostUSD: float
}

type AllJson = {
    provider: string
    mode: string
    models: ModelEntry list
}

let buildJsonCurrent
    (provider: string)
    (model: string)
    (latestDate: string option)
    (totalCost: float option)
    (latestCost: float option)
    (latestCostDate: string option)
    (entryCount: int)
    : CurrentJson =
    {
        provider = provider
        mode = "current"
        model = model
        latestModelDate = latestDate
        totalCostUSD = totalCost
        latestDayCostUSD = latestCost
        latestDayCostDate = latestCostDate
        dailyRowCount = entryCount
    }

let buildJsonAll (provider: string) (totals: Map<string, float>) : AllJson =
    let sortedModels = 
        totals 
        |> Map.toList 
        |> List.sortByDescending snd
        |> List.map (fun (model, cost) -> { model = model; totalCostUSD = cost })
    
    {
        provider = provider
        mode = "all"
        models = sortedModels
    }

let main () : int =
    let args = Environment.GetCommandLineArgs()[1..]
    
    // Simple argument parsing
    let mutable provider = "codex"
    let mutable mode = "current"
    let mutable modelOpt = None
    let mutable inputOpt = None
    let mutable daysOpt = None
    let mutable formatOpt = "text"
    let mutable pretty = false
    
    let rec parseArgs index =
        if index < args.Length then
            match args.[index] with
            | "--provider" when index + 1 < args.Length ->
                provider <- args.[index + 1]
                parseArgs (index + 2)
            | "--mode" when index + 1 < args.Length ->
                mode <- args.[index + 1]
                parseArgs (index + 2)
            | "--model" when index + 1 < args.Length ->
                modelOpt <- Some args.[index + 1]
                parseArgs (index + 2)
            | "--input" when index + 1 < args.Length ->
                inputOpt <- Some args.[index + 1]
                parseArgs (index + 2)
            | "--days" when index + 1 < args.Length ->
                daysOpt <- Some (int args.[index + 1])
                parseArgs (index + 2)
            | "--format" when index + 1 < args.Length ->
                formatOpt <- args.[index + 1]
                parseArgs (index + 2)
            | "--pretty" ->
                pretty <- true
                parseArgs (index + 1)
            | arg ->
                eprint $"Unknown argument: %s{arg}"
                1
        else 0
    
    let parseResult = parseArgs 0
    if parseResult <> 0 then
        exit parseResult
    
    try
        let payload = loadPayload inputOpt provider
        let entries = parseDailyEntries payload
        let entries = filterByDays entries daysOpt
        
        if mode = "current" then
            let model = 
                match modelOpt with
                | Some m -> m
                | None ->
                    let modelChoice, _ = pickCurrentModel entries
                    match modelChoice with
                    | Some m -> m
                    | None -> 
                        eprint "No model data found in codexbar cost payload."
                        exit 2
            
            let totals = aggregateCosts entries
            let totalCost = Map.tryFind model totals
            let latestCostDate, latestCost = latestDayCost entries model
            
            if formatOpt = "json" then
                let payloadOut = buildJsonCurrent provider model None totalCost latestCost latestCostDate (List.length entries)
                let options = JsonSerializerOptions()
                options.WriteIndented <- pretty
                printfn "%s" (JsonSerializer.Serialize(payloadOut, options))
            else
                printfn "%s" (renderTextCurrent provider model None totalCost latestCost latestCostDate (List.length entries))
            0
        else
            let totals = aggregateCosts entries
            if Map.isEmpty totals then
                eprint "No model breakdowns found in codexbar cost payload."
                2
            else
                if formatOpt = "json" then
                    let payloadOut = buildJsonAll provider totals
                    let options = JsonSerializerOptions()
                    options.WriteIndented <- pretty
                    printfn "%s" (JsonSerializer.Serialize(payloadOut, options))
                else
                    printfn "%s" (renderTextAll provider totals)
                0
    with
    | ex ->
        eprint ex.Message
        1

[<EntryPoint>]
let entryPoint argv =
    main ()
