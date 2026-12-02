// abstraction-provenance: {"artifact_sha256": "435c1168aa2c09515aff770be959d8e0853f2afef6562097f96d9450aff0f822", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "fsharp"}
// batch_results.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module BatchResults

open System
open System.Text
open System.Security.Cryptography
open Newtonsoft.Json
open GithubActionsInbox

let private canonical (value: obj) : byte[] =
    let settings = JsonSerializerSettings(SortKeys = true, Formatting = Formatting.None)
    let json = JsonConvert.SerializeObject(value, settings)
    Encoding.UTF8.GetBytes(json)

let build (manifest: Map<string, obj>) (records: Map<string, obj> list) : byte[] =
    validateJobs (manifest.["jobs"] :?> obj list) (manifest.["count"] :?> int)
    
    if records.Length <> (manifest.["jobs"] :?> obj list).Length then
        failwith "batch result count mismatch"
        
    let outputs = ResizeArray<obj>()
    
    let manifestJobs = manifest.["jobs"] :?> obj list
    for i in 0 .. manifestJobs.Length - 1 do
        let request = manifestJobs.[i] :?> Map<string, obj>
        let record = records.[i]
        
        match record.TryFind("status") with
        | Some (:? string as status) when status = "completed" || status = "failed" -> ()
        | _ -> failwith "batch has unresolved jobs"
        
        match record.TryFind("released") with
        | Some (:? bool as released) when released = true -> ()
        | _ -> failwith "batch has unconfirmed releases"
        
        let job = 
            match record.TryFind("job") with
            | Some (:? Map<string, obj> as j) -> j
            | _ -> Map.empty
            
        let jobIdMatch = 
            match job.TryFind("job_id"), request.TryFind("job_id") with
            | Some jobVal, Some reqVal -> jobVal = reqVal
            | _ -> false
            
        let sourceShaMatch = 
            match job.TryFind("source_sha256"), request.TryFind("source_sha256") with
            | Some jobVal, Some reqVal -> jobVal = reqVal
            | _ -> false
            
        let sourceLangMatch = 
            match job.TryFind("source_language"), request.TryFind("source_language") with
            | Some jobVal, Some reqVal -> jobVal = reqVal
            | _ -> false
            
        let targetLangMatch = 
            match job.TryFind("target_language"), request.TryFind("target_language") with
            | Some jobVal, Some reqVal -> jobVal = reqVal
            | _ -> false
            
        if not (jobIdMatch && sourceShaMatch && sourceLangMatch && targetLangMatch) then
            failwith "result does not match request"
            
        let entry = ResizeArray<string * obj>()
        entry.Add("job_id", request.["job_id"])
        entry.Add("source_sha256", request.["source_sha256"])
        entry.Add("target_language", request.["target_language"])
        entry.Add("status", record.["status"])
        
        let status = record.["status"] :?> string
        if status = "completed" then
            let result = 
                match record.TryFind("result") with
                | Some (:? Map<string, obj> as r) -> r
                | _ -> Map.empty
                
            match result.TryFind("code") with
            | Some (:? string as code) when not (String.IsNullOrWhiteSpace(code)) ->
                let resultStatusOk = 
                    match result.TryFind("status") with
                    | Some (:? string as s) -> s = "ok"
                    | _ -> false
                    
                let jobIdMatch = 
                    match result.TryFind("job_id"), job.TryFind("job_id") with
                    | Some resVal, Some jobVal -> resVal = jobVal
                    | _ -> false
                    
                let targetLangMatch = 
                    match result.TryFind("target_language"), job.TryFind("target_language") with
                    | Some resVal, Some jobVal -> resVal = jobVal
                    | _ -> false
                    
                let selectedNodeMatch = 
                    match result.TryFind("selected_node"), job.TryFind("selected_node") with
                    | Some resVal, Some jobVal -> resVal = jobVal
                    | _ -> false
                    
                if not (resultStatusOk && jobIdMatch && targetLangMatch && selectedNodeMatch) then
                    failwith "invalid node result"
                    
                entry.Add("code", code)
                
                use sha256 = SHA256.Create()
                let hashBytes = sha256.ComputeHash(Encoding.UTF8.GetBytes(code))
                let hash = Convert.ToBase64String(hashBytes)
                entry.Add("code_sha256", hash)
                
                entry.Add("selected_node", job.["selected_node"])
                entry.Add("attempt_id", job.["attempt_id"])
            | _ -> failwith "invalid node result"
            
        outputs.Add(Map.ofSeq entry)
        
    let value = Map [
        "version", box 1
        "run_id", manifest.["run_id"]
        "run_attempt", manifest.["run_attempt"]
        "workflow_sha", manifest.["workflow_sha"]
        "results", box (List.ofSeq outputs)
    ]
    
    canonical value

let verify (data: byte[]) (manifest: Map<string, obj>) : Map<string, obj> =
    if data = null || data.Length > 100 * 1024 * 1024 then
        failwith "invalid result envelope size"
        
    validateJobs (manifest.["jobs"] :?> obj list) (manifest.["count"] :?> int)
    
    let json = Encoding.UTF8.GetString(data)
    let value = JsonConvert.DeserializeObject<Map<string, obj>>(json)
    
    let requiredKeys = Set ["version"; "run_id"; "run_attempt"; "workflow_sha"; "results"]
    let actualKeys = value |> Map.keys |> Set.ofSeq
    
    if actualKeys <> requiredKeys then
        failwith "invalid result envelope"
        
    if (value.["version"] :?> int) <> 1 then
        failwith "result run mismatch"
        
    let runIdMatch = 
        match value.TryFind("run_id"), manifest.TryFind("run_id") with
        | Some val1, Some val2 -> val1 = val2
        | _ -> false
        
    let runAttemptMatch = 
        match value.TryFind("run_attempt"), manifest.TryFind("run_attempt") with
        | Some val1, Some val2 -> val1 = val2
        | _ -> false
        
    let workflowShaMatch = 
        match value.TryFind("workflow_sha"), manifest.TryFind("workflow_sha") with
        | Some val1, Some val2 -> val1 = val2
        | _ -> false
        
    if not (runIdMatch && runAttemptMatch && workflowShaMatch) then
        failwith "result run mismatch"
        
    let results = value.["results"] :?> obj list
    let manifestJobs = manifest.["jobs"] :?> obj list
    
    if results.Length <> manifestJobs.Length then
        failwith "result count mismatch"
        
    for i in 0 .. manifestJobs.Length - 1 do
        let expected = manifestJobs.[i] :?> Map<string, obj>
        let actual = results.[i] :?> Map<string, obj>
        
        let jobIdMatch = 
            match actual.TryFind("job_id"), expected.TryFind("job_id") with
            | Some actVal, Some expVal -> actVal = expVal
            | _ -> false
            
        let sourceShaMatch = 
            match actual.TryFind("source_sha256"), expected.TryFind("source_sha256") with
            | Some actVal, Some expVal -> actVal = expVal
            | _ -> false
            
        let targetLangMatch = 
            match actual.TryFind("target_language"), expected.TryFind("target_language") with
            | Some actVal, Some expVal -> actVal = expVal
            | _ -> false
            
        if not (jobIdMatch && sourceShaMatch && targetLangMatch) then
            failwith "result identity mismatch"
            
        match actual.TryFind("status") with
        | Some (:? string as status) when status = "failed" ->
            let actualKeys = actual |> Map.keys |> Set.ofSeq
            let expectedKeys = Set ["job_id"; "source_sha256"; "target_language"; "status"]
            if actualKeys <> expectedKeys then
                failwith "invalid failed result"
                
        | Some (:? string as status) when status = "completed" ->
            let actualKeys = actual |> Map.keys |> Set.ofSeq
            let expectedKeys = Set ["job_id"; "source_sha256"; "target_language"; "status"; "code";
                                   "code_sha256"; "selected_node"; "attempt_id"]
            if actualKeys <> expectedKeys then
                failwith "invalid completed result"
                
            match actual.TryFind("code") with
            | Some (:? string as code) when not (String.IsNullOrWhiteSpace(code)) ->
                use sha256 = SHA256.Create()
                let hashBytes = sha256.ComputeHash(Encoding.UTF8.GetBytes(code))
                let hash = Convert.ToBase64String(hashBytes)
                
                let hashMatches = 
                    match actual.TryFind("code_sha256") with
                    | Some (:? string as sha) -> hash = sha
                    | _ -> false
                    
                let selectedNodeValid = 
                    match actual.TryFind("selected_node") with
                    | Some (:? string as node) -> not (String.IsNullOrEmpty(node))
                    | _ -> false
                    
                let attemptIdValid = 
                    match actual.TryFind("attempt_id") with
                    | Some (:? string as id) -> not (String.IsNullOrEmpty(id))
                    | _ -> false
                    
                if not (hashMatches && selectedNodeValid && attemptIdValid) then
                    failwith "invalid result content"
            | _ -> failwith "invalid result content"
            
        | _ -> failwith "nonterminal result"
        
    value
