// abstraction-provenance: {"artifact_sha256": "05cbae19b0568485e55b5fc974875245bb93d6fbc86385c44e2d9c4394cb61e0", "source_sha256": "128b137e5c7d86f81ea7fdb61718540c70e4ed38de4430ae6a23a5739962c024", "target_language": "fsharp"}
// dispatch_job.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:skills/multi-nodes-utils/scripts/dispatch_job.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module DispatchJob

open System
open System.Diagnostics
open System.IO
open System.Collections.Generic

// Node-Konfiguration
let NODES = 
    dict [
        ("node1", dict [("always_available", box true); ("capacity", box "medium"); ("priority", box 2)])
        ("node2", dict [("always_available", box true); ("capacity", box "medium"); ("priority", box 3)])
        ("node3", dict [("always_available", box false); ("capacity", box "medium"); ("priority", box 4)])
        ("node5", dict [("always_available", box false); ("capacity", box "low"); ("priority", box 5); ("device", box "Redmi Note 11S")])
        ("node7", dict [("always_available", box true); ("capacity", box "high"); ("priority", box 1)])
    ]

type JobDispatcher() =
    /// Bewertet Job-Gewicht
    member this.GetJobWeight(scriptPath: string, targetLangsCount: int) : string =
        if not (File.Exists(scriptPath)) then
            "medium"
        else
            let scriptSize = FileInfo(scriptPath).Length
            let totalWork = scriptSize * int64 targetLangsCount
            
            if totalWork > 50000L then  // > 50KB
                "heavy"
            elif totalWork > 10000L then  // > 10KB
                "medium"
            else
                "light"
    
    /// Wählt besten Node basierend auf Job-Gewicht
    member this.SelectNode(jobWeight: string) : string =
        let preferred = 
            match jobWeight with
            | "heavy" -> ["node7"; "node2"; "node1"]
            | "medium" -> ["node2"; "node1"; "node7"]
            | _ -> ["node5"; "node1"; "node2"]  // light
        
        // Prüfe Verfügbarkeit
        let rec findAvailable nodes =
            match nodes with
            | [] -> "node1"  // Fallback
            | node :: rest ->
                if this.CheckNodeAvailable(node) then
                    node
                else
                    findAvailable rest
        
        findAvailable preferred
    
    /// Prüft ob Node erreichbar ist
    member private this.CheckNodeAvailable(nodeId: string) : bool =
        if not (NODES.ContainsKey(nodeId)) then
            false
        else
            let node = NODES.[nodeId]
            
            // Nicht immer-verfügbare Nodes nur wenn explizit requested
            let alwaysAvailable = 
                match node.TryGetValue("always_available") with
                | true, value -> unbox<bool> value
                | false, _ -> false
            
            if not alwaysAvailable then
                // Für light-jobs prüfen wir ob online
                if nodeId = "node5" then  // Redmi
                    this.CheckMobileOnline()
                else
                    false
            else
                // Für immer-verfügbare Nodes: prüfe ob wirklich online
                try
                    let startInfo = ProcessStartInfo(
                        FileName = "openclaw",
                        Arguments = $"nodes status {nodeId}",
                        UseShellExecute = false,
                        RedirectStandardOutput = true,
                        CreateNoWindow = true
                    )
                    use proc = new Process(StartInfo = startInfo)
                    proc.Start() |> ignore
                    if proc.WaitForExit(3000) then
                        proc.ExitCode = 0
                    else
                        false
                with
                | _ -> alwaysAvailable
    
    /// Prüft ob Redmi (Node 5) Internet hat
    member private this.CheckMobileOnline() : bool =
        try
            let startInfo = ProcessStartInfo(
                FileName = "openclaw",
                Arguments = "nodes status node5",
                UseShellExecute = false,
                RedirectStandardOutput = true,
                CreateNoWindow = true
            )
            use proc = new Process(StartInfo = startInfo)
            proc.Start() |> ignore
            if proc.WaitForExit(5000) then
                proc.ExitCode = 0 && (proc.StandardOutput.ReadToEnd().ToLower().Contains("online"))
            else
                false
        with
        | _ -> false
    
    /// Dispatched Job und gibt Info zurück
    member this.Dispatch(jobScript: string, targetLangs: string list option) : Map<string, obj> =
        let targetLangs = defaultArg targetLangs ["perl5"]
        let weight = this.GetJobWeight(jobScript, List.length targetLangs)
        let selectedNode = this.SelectNode(weight)
        
        Map [
            ("job", box jobScript)
            ("weight", box weight)
            ("selected_node", box selectedNode)
            ("target_langs", box targetLangs)
            ("status", box "dispatched")
        ]

// Argument parsing type
type Arguments = {
    Job: string
    Langs: string
    Weight: string option
    Execute: bool
}

let parseArgs (args: string[]) : Arguments option =
    let mutable job = ""
    let mutable langs = "perl5"
    let mutable weight = None
    let mutable execute = false
    
    let rec parse index =
        if index >= args.Length then
            if job <> "" then
                Some { Job = job; Langs = langs; Weight = weight; Execute = execute }
            else
                None
        else
            match args.[index] with
            | "--job" | "-j" when index + 1 < args.Length ->
                job <- args.[index + 1]
                parse (index + 2)
            | "--langs" | "-l" when index + 1 < args.Length ->
                langs <- args.[index + 1]
                parse (index + 2)
            | "--weight" | "-w" when index + 1 < args.Length ->
                weight <- Some args.[index + 1]
                parse (index + 2)
            | "--execute" | "-x" ->
                execute <- true
                parse (index + 1)
            | arg when arg.StartsWith("-") && index + 1 < args.Length ->
                // Handle single-dash combined arguments like -j file.js
                if arg.Length > 1 && arg.[1] <> '-' then
                    match arg.Substring(1) with
                    | 'j' when index + 1 < args.Length ->
                        job <- args.[index + 1]
                        parse (index + 2)
                    | 'l' when index + 1 < args.Length ->
                        langs <- args.[index + 1]
                        parse (index + 2)
                    | 'w' when index + 1 < args.Length ->
                        weight <- Some args.[index + 1]
                        parse (index + 2)
                    | 'x' ->
                        execute <- true
                        parse (index + 1)
                    | _ -> parse (index + 1)
                else
                    parse (index + 1)
            | _ -> parse (index + 1)
    
    parse 0

let main argv =
    match parseArgs argv with
    | None ->
        printfn "Usage: dispatch_job [--job|-j] JOB_FILE [--langs|-l LANGS] [--weight|-w WEIGHT] [--execute|-x]"
        1
    | Some args ->
        let jobPath = args.Job
        if not (File.Exists(jobPath)) then
            printfn $"❌ Job not found: {jobPath}"
            1
        else
            let dispatcher = JobDispatcher()
            let targetLangs = args.Langs.Split(',') |> Array.toList
            
            // Determine weight
            let weight = 
                match args.Weight with
                | Some w -> w
                | None -> dispatcher.GetJobWeight(jobPath, List.length targetLangs)
            
            // Select node
            let selectedNode = dispatcher.SelectNode(weight)
            
            // Output
            printfn "📦 Job Dispatch Information"
            printfn "=================================================="
            printfn $"Job: {jobPath}"
            printfn $"Size: {(FileInfo(jobPath)).Length} bytes"
            printfn $"Target langs: {String.Join(", ", targetLangs)}"
            printfn $"Job weight: {weight}"
            printfn $"Selected node: {selectedNode}"
            printfn "=================================================="
            
            if args.Execute then
                printfn $"\n🚀 Executing on {selectedNode}..."
                // TODO: Implement remote execution
                printfn "(Remote execution not yet implemented)"
            else
                printfn $"\n💡 To execute: %s{System.Reflection.Assembly.GetEntryAssembly().Location} --job {args.Job} --execute"
            
            0

[<EntryPoint>]
let entryPoint argv =
    main argv
