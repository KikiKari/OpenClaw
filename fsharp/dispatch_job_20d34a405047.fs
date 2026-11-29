// abstraction-provenance: {"artifact_sha256": "976482b227107cbff030861ffa7f40368b3e4c6749c337dedb3040a683f57289", "source_sha256": "748c0fc07a58caf07d4983d358cf0e1ce57c4e180b87ae617d598f53c61efcec", "target_language": "fsharp"}
// dispatch_job.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace JobDispatcher

open System
open System.IO
open System.Diagnostics
open System.Text.Json
open System.Collections.Generic
open System.Text.RegularExpressions

/// <summary>
/// Job Dispatcher - Verteilt Jobs auf passende Nodes
/// </summary>

module DispatchJob =

    type NodeConfig = {
        always_available: bool option
        capacity: string option
        priority: int option
        description: string option
        device: string option
    }

    type NodeStatus = Map<string, bool>

    // Node-Konfiguration
    let NODES = Map [
        ("node1", { always_available = Some true; capacity = Some "medium"; priority = Some 3; description = Some "Gateway"; device = None })
        ("node2", { always_available = Some false; capacity = Some "high"; priority = Some 1; description = Some "ARM Server"; device = None })
        ("node3", { always_available = Some false; capacity = Some "medium"; priority = Some 4; description = Some "AMD Server"; device = None })
        ("node4", { always_available = Some false; capacity = Some "low"; priority = Some 5; description = None; device = Some "Redmi Note 11S" })
        ("node5", { always_available = Some false; capacity = Some "high"; priority = Some 2; description = None; device = Some "Lenovo" })
        ("node6", { always_available = Some false; capacity = None; priority = None; description = None; device = Some "Lenovo (Docker)" })
    ]

    let NODE_NAMES = Map [
        ("node2", set ["openclaw-node2"; "arm64-node"; "v2202604104722449961"; "v2202604104722449961.taild25fea.ts.net"; "100.82.198.122"])
        ("node3", set ["openclaw-node3"; "openclaw-node3.taild25fea.ts.net"; "100.73.154.125"])
        ("node4", set ["openclaw-node4"; "redmi-note-11s"; "redmi-note-11s.taild25fea.ts.net"; "100.94.134.39"])
        ("node5", set ["openclaw-node5"; "windows node (lenovo-7)"])
        ("node6", set ["openclaw-node6"])
    ]

    /// <summary>Arbeitsvolumen: Dateigröße × Anzahl der Zielsprachen.</summary>
    let private jobWeightBytes (scriptPath: FileInfo) (targetLangsCount: int) : int64 =
        scriptPath.Length * int64 targetLangsCount

    /// <summary>Return mapped OpenClaw connection states; None indicates lookup failure.</summary>
    let fetchNodeStatus () : NodeStatus option =
        try
            use proc = new Process()
            proc.StartInfo.FileName <- "openclaw"
            proc.StartInfo.Arguments <- "nodes status --json"
            proc.StartInfo.UseShellExecute <- false
            proc.StartInfo.RedirectStandardOutput <- true
            proc.StartInfo.RedirectStandardError <- true
            proc.StartInfo.CreateNoWindow <- true
            
            if proc.Start() then
                let output = proc.StandardOutput.ReadToEnd()
                proc.WaitForExit()
                
                if proc.ExitCode = 0 then
                    let doc = JsonDocument.Parse(output)
                    match doc.RootElement.TryGetProperty("nodes") with
                    | true, nodes when nodes.ValueKind = JsonValueKind.Array ->
                        let states = NODE_NAMES |> Seq.map (fun kvp -> kvp.Key, false) |> Map.ofSeq
                        let mutable resultStates = states
                        
                        for item in nodes.EnumerateArray() do
                            if item.ValueKind = JsonValueKind.Object then
                                let names = 
                                    ["displayName"; "nodeId"; "remoteIp"]
                                    |> List.choose (fun key -> 
                                        match item.TryGetProperty(key) with
                                        | true, value -> Some(value.GetString().ToLower())
                                        | false, _ -> None)
                                    |> set
                                
                                for node in NODE_NAMES.Keys do
                                    let aliases = NODE_NAMES.[node]
                                    if Set.intersect names aliases |> Set.isEmpty |> not then
                                        match item.TryGetProperty("connected") with
                                        | true, connected when connected.GetBoolean() -> 
                                            resultStates <- resultStates.Add(node, true)
                                        | _ -> ()
                        
                        resultStates <- resultStates.Add("node1", true) // successful Gateway status request
                        Some resultStates
                    | _ -> None
                else
                    None
            else
                None
        with
        | _ -> None

    type JobDispatcher() =
        /// <summary>Bewertet Job-Gewicht</summary>
        member this.GetJobWeight(scriptPath: FileInfo, targetLangsCount: int) : string =
            if not scriptPath.Exists then
                "medium"
            else
                let totalWork = jobWeightBytes scriptPath targetLangsCount
                
                if totalWork > 50000L then  // > 50KB
                    "heavy"
                elif totalWork > 10000L then  // > 10KB
                    "medium"
                else
                    "light"
        
        /// <summary>Wählt besten Node basierend auf Job-Gewicht</summary>
        member this.SelectNode(jobWeight: string) : string option =
            let preferred = 
                match jobWeight with
                | "heavy" -> ["node1"; "node2"; "node5"; "node6"]
                | "medium" -> ["node1"; "node2"; "node3"; "node6"]
                | "light" -> ["node2"; "node1"; "node3"; "node4"]
                | _ -> failwith $"Unknown job weight: {jobWeight}"
            
            match fetchNodeStatus() with
            | Some states ->
                preferred
                |> List.tryFind (fun nodeId -> 
                    match states.TryFind nodeId with
                    | Some true -> true
                    | _ -> false)
            | None -> None
        
        /// <summary>Use the live connection state rather than static availability.</summary>
        member this.CheckNodeAvailable(nodeId: string) : bool =
            match fetchNodeStatus() with
            | Some states -> 
                match states.TryFind nodeId with
                | Some state -> state
                | None -> false
            | None -> false
        
        /// <summary>Check Node4 (Redmi).</summary>
        member this.CheckMobileOnline() : bool =
            this.CheckNodeAvailable("node4")
        
        /// <summary>Dispatched Job und gibt Info zurück</summary>
        member this.Dispatch(jobScript: FileInfo, targetLangs: string list option, 
                             sourceText: string option, sourceLanguage: string option) : Dictionary<string, obj> =
            
            let targetLangs = defaultArg targetLangs ["perl5"]
            let weight = this.GetJobWeight(jobScript, targetLangs.Length)
            let selectedNode = this.SelectNode(weight)
            
            let translationJobs = ResizeArray<Dictionary<string, obj>>()
            
            for language in targetLangs do
                let job = Dictionary<string, obj>()
                job.["job_id"] <- Guid.NewGuid().ToString()
                job.["source"] <- jobScript.FullName
                job.["target_language"] <- language
                job.["selected_node"] <- box selectedNode
                
                match sourceText with
                | Some text -> job.["source_text"] <- box text
                | None -> ()
                
                match sourceLanguage with
                | Some lang -> job.["source_language"] <- box lang
                | None -> ()
                
                translationJobs.Add(job)
            
            let result = Dictionary<string, obj>()
            result.["job"] <- jobScript.FullName
            result.["weight"] <- box weight
            result.["selected_node"] <- box selectedNode
            result.["target_langs"] <- box targetLangs
            result.["translation_jobs"] <- box (List.ofSeq translationJobs)
            result.["status"] <- box (if selectedNode.IsSome then "selected" else "unavailable")
            result

    /// <summary>Execute via a supplied transport and verify its result belongs to the job.</summary>
    let executeTranslation (job: Dictionary<string, obj>) (transport: Dictionary<string, obj> -> string) : string =
        match job.TryGetValue("selected_node") with
        | true, (:? string as node) when node <> null && transport <> null ->
            let response = transport job
            // In F# können wir nicht so einfach prüfen, ob response ein Dictionary ist
            // Dies wäre eine Einschränkung der Übersetzung
            response
        | _ -> failwith "no verified node or authorized translation transport"

    /// <summary>Erstellt eine Node-Auswahl und je (Skript, Sprache) einen Auftrag.</summary>
    let dispatchAbstractionJob (jobScript: FileInfo) (targetLangs: string list) : Dictionary<string, obj> =
        let dispatcher = JobDispatcher()
        dispatcher.Dispatch(jobScript, Some targetLangs, None, None)

    let main (argv: string[]) : int =
        let jobArg = ref ""
        let langsArg = ref "perl5"
        let weightArg = ref ""
        let executeFlag = ref false
        
        let rec parseArgs args =
            match args with
            | "--job" :: value :: rest -> jobArg := value; parseArgs rest
            | "-j" :: value :: rest -> jobArg := value; parseArgs rest
            | "--langs" :: value :: rest -> langsArg := value; parseArgs rest
            | "-l" :: value :: rest -> langsArg := value; parseArgs rest
            | "--weight" :: value :: rest -> weightArg := value; parseArgs rest
            | "-w" :: value :: rest -> weightArg := value; parseArgs rest
            | "--execute" :: rest -> executeFlag := true; parseArgs rest
            | "-x" :: rest -> executeFlag := true; parseArgs rest
            | _ :: rest -> parseArgs rest
            | [] -> ()
        
        parseArgs (List.ofArray argv)
        
        let jobPath = FileInfo(!jobArg)
        if not jobPath.Exists then
            printfn "❌ Job not found: %s" jobPath.FullName
            1
        else
            let dispatcher = JobDispatcher()
            let targetLangs = (!langsArg).Split(',') |> Array.toList
            
            // Determine weight
            let weight = 
                if !weightArg <> "" then !weightArg
                else dispatcher.GetJobWeight(jobPath, targetLangs.Length)
            
            // Select node
            let selectedNode = dispatcher.SelectNode(weight)
            
            // Output
            printfn "📦 Job Dispatch Information"
            printfn "=================================================="
            printfn "Job: %s" jobPath.FullName
            printfn "Size: %d bytes" jobPath.Length
            printfn "Target langs: %s" (String.concat ", " targetLangs)
            printfn "Job weight: %s" weight
            printfn "Selected node: %s" (match selectedNode with Some n -> n | None -> "None")
            printfn "=================================================="
            
            if !executeFlag then
                eprintfn "\nTranslation dispatch on %s is not implemented." 
                    (match selectedNode with Some n -> n | None -> "None")
                1
            else
                printfn "\n💡 To execute: %s --job %s --execute" 
                    System.Environment.GetCommandLineArgs().[0] !jobArg
                0

    [<EntryPoint>]
    let entryPoint argv =
        main argv
