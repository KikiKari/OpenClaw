// abstraction-provenance: {"artifact_sha256": "3cc694fdd7622f96c02749b5095e3ab252758b4108258bfd35629921aead171f", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "fsharp"}
// check_nodes.py — portiert nach fsharp
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Collections.Generic
open System.Diagnostics
open System.Globalization
open System.Text.Json

type NodeStatus =
    { Id: string
      Online: bool
      Available: bool
      Response: string }

type CliResult =
    | Run of outputFormat: string * savePath: string option
    | ShowHelp
    | Invalid of string

let makeConfig (items: (string * obj) list) =
    let config = Dictionary<string, obj>()
    for key, value in items do
        config.Add(key, value)
    config

// Node-Konfiguration (sollte aus einer Konfigurationsdatei geladen werden)
let nodes =
    dict [
        "node1", makeConfig [
            "always_available", box true
            "capacity", box "medium"
            "priority", box 3
            "description", box "Gateway"
        ]
        "node2", makeConfig [
            "always_available", box false
            "capacity", box "high"
            "priority", box 1
            "description", box "ARM Server"
        ]
        "node3", makeConfig [
            "always_available", box false
            "capacity", box "medium"
            "priority", box 4
            "description", box "AMD Server"
        ]
        "node4", makeConfig [
            "always_available", box false
            "capacity", box "low"
            "priority", box 5
            "device", box "Redmi Note 11S"
        ]
        "node5", makeConfig [
            "always_available", box false
            "capacity", box "high"
            "priority", box 2
            "device", box "openclaw-node5-abstractions (Lenovo)"
        ]
        "node6", makeConfig [
            "always_available", box false
            "device", box "Lenovo (Docker)"
        ]
    ]

let nodeNames =
    [
        "node2", Set.ofList [
            "openclaw-node2"
            "arm64-node"
            "v2202604104722449961"
            "v2202604104722449961.taild25fea.ts.net"
            "100.82.198.122"
        ]
        "node3", Set.ofList [
            "openclaw-node3"
            "openclaw-node3.taild25fea.ts.net"
            "100.73.154.125"
        ]
        "node4", Set.ofList [
            "openclaw-node4"
            "redmi-note-11s"
            "redmi-note-11s.taild25fea.ts.net"
            "100.94.134.39"
        ]
        "node5", Set.ofList [
            "openclaw-node5-abstractions"
            "7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202"
        ]
        "node6", Set.ofList [ "openclaw-node6" ]
    ]
    |> Map.ofList

let private jsonValueAsPythonString (value: JsonElement) =
    match value.ValueKind with
    | JsonValueKind.String ->
        match value.GetString() with
        | null -> "None"
        | text -> text
    | JsonValueKind.True -> "True"
    | JsonValueKind.False -> "False"
    | JsonValueKind.Null -> "None"
    | JsonValueKind.Undefined -> ""
    | _ -> value.GetRawText()

let fetchNodeStatus () =
    try
        let startInfo = ProcessStartInfo()
        startInfo.FileName <- "openclaw"
        startInfo.ArgumentList.Add("nodes")
        startInfo.ArgumentList.Add("status")
        startInfo.ArgumentList.Add("--json")
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.CreateNoWindow <- true

        use process = new Process()
        process.StartInfo <- startInfo

        if not (process.Start()) then
            None
        else
            let stdoutTask = process.StandardOutput.ReadToEndAsync()
            let stderrTask = process.StandardError.ReadToEndAsync()

            if not (process.WaitForExit(10000)) then
                process.Kill(true)
                process.WaitForExit()
                None
            else
                let stdout = stdoutTask.Result
                let _ = stderrTask.Result

                if process.ExitCode <> 0 then
                    None
                else
                    use document = JsonDocument.Parse(stdout)
                    let root = document.RootElement
                    let mutable nodesElement = Unchecked.defaultof<JsonElement>

                    if root.ValueKind <> JsonValueKind.Object
                       || not (root.TryGetProperty("nodes", &nodesElement))
                       || nodesElement.ValueKind <> JsonValueKind.Array then
                        None
                    else
                        let states = Dictionary<string, bool>()
                        for nodeId in nodeNames.Keys do
                            states[nodeId] <- false

                        for item in nodesElement.EnumerateArray() do
                            if item.ValueKind = JsonValueKind.Object then
                                let names =
                                    [ "displayName"; "nodeId"; "remoteIp" ]
                                    |> List.map (fun key ->
                                        let mutable value = Unchecked.defaultof<JsonElement>
                                        if item.TryGetProperty(key, &value) then
                                            jsonValueAsPythonString value
                                                .ToLowerInvariant()
                                        else
                                            "")
                                    |> Set.ofList

                                let mutable connectedElement = Unchecked.defaultof<JsonElement>
                                let connected =
                                    item.TryGetProperty("connected", &connectedElement)
                                    && connectedElement.ValueKind = JsonValueKind.True

                                if connected then
                                    for KeyValue(nodeId, aliases) in nodeNames do
                                        if not (Set.intersect names aliases).IsEmpty then
                                            states[nodeId] <- true

                        states["node1"] <- true
                        Some states
    with _ ->
        None

let checkNodeStatus (nodeId: string) (states: Dictionary<string, bool> option) =
    let currentStates =
        match states with
        | Some value -> Some value
        | None -> fetchNodeStatus()

    match currentStates with
    | None ->
        { Id = nodeId
          Online = false
          Available = false
          Response = "Status unbekannt" }
    | Some values ->
        let mutable online = false
        if values.TryGetValue(nodeId, &online) then
            { Id = nodeId
              Online = online
              Available = online
              Response = if online then "Verbunden" else "Nicht verbunden" }
        else
            { Id = nodeId
              Online = false
              Available = false
              Response = "Nicht verbunden" }

let private statusToJson (status: NodeStatus) =
    let result = Dictionary<string, obj>()
    result["id"] <- box status.Id
    result["online"] <- box status.Online
    result["available"] <- box status.Available
    result["response"] <- box status.Response
    result

let private timestampIso () =
    DateTime.Now.ToString("yyyy-MM-dd'T'HH:mm:ss.ffffff", CultureInfo.InvariantCulture)

let private pythonLength (text: string) =
    text.EnumerateRunes() |> Seq.length

let private padRightPython (width: int) (text: string) =
    text + String(' ', max 0 (width - pythonLength text))

let private configString (config: Dictionary<string, obj>) key defaultValue =
    match config.TryGetValue(key) with
    | true, value -> Convert.ToString(value, CultureInfo.InvariantCulture)
    | false, _ -> defaultValue

let printTable (statuses: NodeStatus list) =
    printfn ""
    printfn "%s" (String('=', 90))
    printfn "%s %s %s %s %s %s"
        (padRightPython 8 "Node")
        (padRightPython 12 "Status")
        (padRightPython 12 "Verfügbar")
        (padRightPython 10 "Kapazität")
        (padRightPython 10 "Priorität")
        "Gerät/Beschreibung"
    printfn "%s" (String('=', 90))

    for status in statuses do
        let config = nodes[status.Id]
        let statusIcon = if status.Online then "🟢 Online" else "🔴 Offline"
        let availabilityIcon = if status.Available then "✅ Ja" else "❌ Nein"
        let capacity = configString config "capacity" "unknown"
        let priority = configString config "priority" "-"
        let device = configString config "device" (configString config "description" "")

        printfn "%s %s %s %s %s %s"
            (padRightPython 8 status.Id)
            (padRightPython 12 statusIcon)
            (padRightPython 12 availabilityIcon)
            (padRightPython 10 capacity)
            (padRightPython 10 priority)
            device

    printfn "%s" (String('=', 90))
    printfn "\nGeprüft am: %s" (DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture))

let printJson (statuses: NodeStatus list) =
    let output = Dictionary<string, obj>()
    output["timestamp"] <- box (timestampIso ())

    let outputNodes = Dictionary<string, obj>()
    for status in statuses do
        let entry = Dictionary<string, obj>()
        entry["status"] <- box (statusToJson status)
        entry["config"] <- box nodes[status.Id]
        outputNodes[status.Id] <- box entry

    output["nodes"] <- box outputNodes
    let options = JsonSerializerOptions(WriteIndented = true)
    printfn "%s" (JsonSerializer.Serialize(output, options))

let private usage =
    "usage: check_nodes [--format {table,json}] [--save SAVE]\n" +
    "\nCheck all node statuses\n" +
    "\noptions:\n" +
    "  -h, --help            show this help message and exit\n" +
    "  -f, --format {table,json}\n" +
    "                        Output format\n" +
    "  -s, --save SAVE       Save to file"

let parseArguments (arguments: string array) =
    let mutable outputFormat = "table"
    let mutable savePath: string option = None
    let mutable index = 0
    let mutable result: CliResult option = None

    while index < arguments.Length && result.IsNone do
        let argument = arguments[index]

        if argument = "-h" || argument = "--help" then
            result <- Some ShowHelp
            index <- index + 1
        elif argument = "-f" || argument = "--format" then
            if index + 1 >= arguments.Length then
                result <- Some(Invalid("argument " + argument + ": expected one argument"))
            else
                let value = arguments[index + 1]
                if value <> "table" && value <> "json" then
                    result <- Some(Invalid("argument " + argument + ": invalid choice: '" + value + "' (choose from 'table', 'json')"))
                else
                    outputFormat <- value
                    index <- index + 2
        elif argument.StartsWith("--format=", StringComparison.Ordinal) then
            let value = argument.Substring("--format=".Length)
            if value <> "table" && value <> "json" then
                result <- Some(Invalid("argument --format: invalid choice: '" + value + "' (choose from 'table', 'json')"))
            else
                outputFormat <- value
                index <- index + 1
        elif argument = "-s" || argument = "--save" then
            if index + 1 >= arguments.Length then
                result <- Some(Invalid("argument " + argument + ": expected one argument"))
            else
                savePath <- Some arguments[index + 1]
                index <- index + 2
        elif argument.StartsWith("--save=", StringComparison.Ordinal) then
            savePath <- Some(argument.Substring("--save=".Length))
            index <- index + 1
        else
            result <- Some(Invalid("unrecognized arguments: " + argument))

    match result with
    | Some value -> value
    | None -> Run(outputFormat, savePath)

let main arguments =
    match parseArguments arguments with
    | ShowHelp ->
        printfn "%s" usage
        0
    | Invalid message ->
        eprintfn "%s" usage
        eprintfn "check_nodes: error: %s" message
        2
    | Run(outputFormat, savePath) ->
        printfn "🔍 Prüfe Node-Status..."

        let statuses =
            nodes.Keys
            |> Seq.sort
            |> Seq.map (fun nodeId ->
                printf "  → %s... " nodeId
                Console.Out.Flush()
                let status = checkNodeStatus nodeId None
                printfn "%s" (if status.Online then "✓" else "✗")
                status)
            |> Seq.toList

        if outputFormat = "table" then
            printTable statuses
        else
            printJson statuses

        match savePath with
        | Some path ->
            let output = Dictionary<string, obj>()
            output["timestamp"] <- box (timestampIso ())
            let outputNodes = Dictionary<string, obj>()
            for status in statuses do
                outputNodes[status.Id] <- box (statusToJson status)
            output["nodes"] <- box outputNodes

            let options = JsonSerializerOptions(WriteIndented = true)
            let json = JsonSerializer.Serialize(output, options)
            System.IO.File.WriteAllText(path, json)
            printfn "\n💾 Gespeichert: %s" path
        | None -> ()

        let onlineCount = statuses |> List.sumBy (fun status -> if status.Online then 1 else 0)
        printfn "\n📊 Zusammenfassung: %d/%d Nodes online" onlineCount statuses.Length
        0

[<EntryPoint>]
let entryPoint arguments =
    main arguments
