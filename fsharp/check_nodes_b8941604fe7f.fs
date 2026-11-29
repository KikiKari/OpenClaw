// abstraction-provenance: {"artifact_sha256": "50376c3375028b0974fd61cda66c51cee84b3450661a0b3cc2956d14f42c6035", "source_sha256": "5a841c728d9c1585b5c3191e88fdd38cf887a0d51560ce803b8c0172412bef3d", "target_language": "fsharp"}
// check_nodes.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/check_nodes.py
// auch in: OpenClaw@gateway2:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace CheckNodes

open System
open System.Diagnostics
open System.IO
open System.Text.Json
open System.Collections.Generic
open System.CommandLine
open System.CommandLine.Invocation

// Node-Konfiguration (sollte aus config file geladen werden)
let NODES = dict [
    ("node1", dict [
        ("always_available", box true)
        ("capacity", box "medium")
        ("priority", box 2)
        ("description", box "Gateway-Master")
    ])
    ("node2", dict [
        ("always_available", box true)
        ("capacity", box "medium")
        ("priority", box 3)
        ("description", box "Stable Worker")
    ])
    ("node3", dict [
        ("always_available", box false)
        ("capacity", box "medium")
        ("priority", box 4)
        ("description", box "Bald verfügbar (nach Reorganisation)")
    ])
    ("node5", dict [
        ("always_available", box false)
        ("capacity", box "low")
        ("priority", box 5)
        ("device", box "Redmi Note 11S")
        ("description", box "Mobile (bei Internet verfügbar)")
    ])
    ("node7", dict [
        ("always_available", box true)
        ("capacity", box "high")
        ("priority", box 1)
        ("description", box "Docker Hauptarbeitspferd (bald verfügbar)")
    ])
]

type NodeStatus = {
    Id: string
    Online: bool
    Available: bool
    Response: string
}

let checkNodeStatus (nodeId: string) : NodeStatus =
    try
        let startInfo = ProcessStartInfo("openclaw", $"nodes status {nodeId}")
        startInfo.UseShellExecute <- false
        startInfo.RedirectStandardOutput <- true
        startInfo.RedirectStandardError <- true
        startInfo.CreateNoWindow <- true
        
        use proc = new Process()
        proc.StartInfo <- startInfo
        proc.Start() |> ignore
        
        let finished = proc.WaitForExit(5000)
        if not finished then
            proc.Kill()
            { Id = nodeId; Online = false; Available = unbox(NODES.[nodeId].["always_available"]); Response = "Timeout" }
        else
            let output = proc.StandardOutput.ReadToEnd()
            let error = proc.StandardError.ReadToEnd()
            
            let isOnline = 
                proc.ExitCode = 0 && 
                (output.ToLower().Contains("online") || output.ToLower().Contains("active"))
            
            { Id = nodeId; Online = isOnline; Available = unbox(NODES.[nodeId].["always_available"]); Response = if String.IsNullOrEmpty(output) then "No response" else output.Trim().Substring(0, min 100 output.Length) }
    with
    | :? System.Exception as ex -> 
        { Id = nodeId; Online = false; Available = unbox(NODES.[nodeId].["always_available"]); Response = $"Error: {ex.Message}" }

let printTable (nodesStatus: NodeStatus list) =
    printfn "\n%s" (String.replicate 90 "=")
    printfn "%-8s %-12s %-12s %-10s %-10s %s" "Node" "Status" "Verfügbar" "Kapazität" "Priorität" "Gerät/Beschreibung"
    printfn "%s" (String.replicated 90 "=")
    
    for status in nodesStatus do
        let config = NODES.[status.Id]
        
        let statusIcon = if status.Online then "🟢 Online" else "🔴 Offline"
        let availIcon = if status.Available then "✅ Immer" else "📱 Bedingt"
        let capacity = match config.TryGetValue("capacity") with | (true, v) -> unbox<string> v | _ -> "unknown"
        let priority = match config.TryGetValue("priority") with | (true, v) -> string (unbox<int> v) | _ -> "-"
        let device = 
            match config.TryGetValue("device") with 
            | (true, v) -> unbox<string> v 
            | _ -> match config.TryGetValue("description") with | (true, v) -> unbox<string> v | _ -> ""
        
        printfn "%-8s %-12s %-12s %-10s %-10s %s" status.Id statusIcon availIcon capacity priority device
    
    printfn "%s" (String.replicated 90 "=")
    printfn "\nGeprüft am: %s" (DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss"))

let printJson (nodesStatus: NodeStatus list) =
    let output = dict [
        ("timestamp", box (DateTime.Now.ToString("o")))
        ("nodes", box (nodesStatus |> List.map (fun s -> (s.Id, box (dict [("status", box s); ("config", box NODES.[s.Id])])))))
    ]
    
    let options = JsonSerializerOptions(WriteIndented = true)
    let json = JsonSerializer.Serialize(output, options)
    printfn "%s" json

let saveToFile (filename: string) (nodesStatus: NodeStatus list) =
    let output = dict [
        ("timestamp", box (DateTime.Now.ToString("o")))
        ("nodes", box (nodesStatus |> List.map (fun s -> (s.Id, box s))))
    ]
    
    let options = JsonSerializerOptions(WriteIndented = true)
    let json = JsonSerializer.Serialize(output, options)
    File.WriteAllText(filename, json)
    printfn "\n💾 Gespeichert: %s" filename

let printSummary (nodesStatus: NodeStatus list) =
    let onlineCount = nodesStatus |> List.filter (fun s -> s.Online) |> List.length
    printfn "\n📊 Zusammenfassung: %d/%d Nodes online" onlineCount nodesStatus.Length

[<EntryPoint>]
let main argv =
    let rootCommand = Command("check_nodes", "Check all node statuses")
    
    let formatOption = Option<string>(
        "--format", 
        'f', 
        "Output format (table or json)")
    formatOption.AddAlias("-f")
    formatOption.SetDefaultValue("table")
    formatOption.FromAmong([|"table"; "json"|]) |> ignore
    
    let saveOption = Option<string>(
        "--save", 
        's', 
        "Save to file")
    saveOption.AddAlias("-s")
    
    rootCommand.AddOption(formatOption)
    rootCommand.AddOption(saveOption)
    
    rootCommand.Handler <- CommandHandler.Create(fun (format: string) (save: string) ->
        printfn "🔍 Prüfe Node-Status..."
        
        // Prüfe alle Nodes
        let nodesStatus = 
            NODES.Keys
            |> Seq.sort
            |> Seq.map (fun nodeId -> 
                printf $"  → %s{nodeId}... "
                let status = checkNodeStatus nodeId
                printfn "%s" (if status.Online then "✓" else "✗")
                status)
            |> Seq.toList
        
        // Ausgabe
        match format with
        | "table" -> printTable nodesStatus
        | "json" -> printJson nodesStatus
        | _ -> printTable nodesStatus
        
        // Speichern
        if not (String.IsNullOrEmpty save) then
            saveToFile save nodesStatus
        
        // Zusammenfassung
        printSummary nodesStatus
    )
    
    rootCommand.Invoke argv
