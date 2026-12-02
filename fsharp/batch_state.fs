// abstraction-provenance: {"artifact_sha256": "957e3e0ef6f57c6050011ccae16b87f2c407063d23ec0f9887bb11eccdb075ac", "source_sha256": "fbc9b14bbbce757360e6c05c67a411915546ad6a7c5efed935526475c756207b", "target_language": "fsharp"}
// batch_state.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_state.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module BatchState

open System
open System.Text
open System.Text.Json
open System.Security.Cryptography

type ObservationQueueConnection = {
    Execute: string * obj[] -> unit
    ExecuteQuery: string * obj[] -> obj[]
    BeginTransaction: unit -> IDisposable
}

let connect(): ObservationQueueConnection =
    // Placeholder implementation - replace with actual database connection logic
    { 
        Execute = fun _ _ -> ()
        ExecuteQuery = fun _ _ -> [||]
        BeginTransaction = fun () -> { new IDisposable with member _.Dispose() = () }
    }

let initialize (db: ObservationQueueConnection) =
    db.Execute("""
        CREATE TABLE IF NOT EXISTS actions_batches (
            run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, workflow_sha TEXT NOT NULL,
            artifact_id INTEGER NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
            created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt))""", [||])
    
    db.Execute("""
        CREATE TABLE IF NOT EXISTS actions_batch_jobs (
            run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
            attempt_id TEXT NOT NULL, request_json TEXT NOT NULL, request_sha256 TEXT NOT NULL,
            status TEXT NOT NULL, result_json TEXT, updated_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt, job_id),
            UNIQUE (attempt_id))""", [||])
    
    db.Execute("""
        CREATE TABLE IF NOT EXISTS actions_batch_releases (
            run_id INTEGER NOT NULL, run_attempt INTEGER NOT NULL, job_id TEXT NOT NULL,
            attempt_id TEXT NOT NULL, released_at INTEGER NOT NULL,
            PRIMARY KEY (run_id, run_attempt, job_id))""", [||])

let canonical (value: obj): string * string =
    let options = JsonSerializerOptions()
    options.WriteIndented <- false
    let text = JsonSerializer.Serialize(value, options)
    use sha256 = SHA256.Create()
    let hash = sha256.ComputeHash(Encoding.UTF8.GetBytes(text))
    let hexHash = BitConverter.ToString(hash).Replace("-", "").ToLowerInvariant()
    text, hexHash

let registerBatch (manifest: Map<string, obj>): bool =
    let payload, digest = canonical manifest
    let now = int (DateTimeOffset.UtcNow.ToUnixTimeSeconds())
    
    use db = connect()
    initialize db
    use tx = db.BeginTransaction()
    
    let rows = db.ExecuteQuery(
        "SELECT request_sha256 FROM actions_batches WHERE run_id=? AND run_attempt=?", 
        [| manifest.["run_id"]; manifest.["run_attempt"] |])
    
    match rows with
    | [||] ->
        db.Execute(
            "INSERT INTO actions_batches VALUES (?,?,?,?,?,?,?,?)",
            [| manifest.["run_id"]; manifest.["run_attempt"]; manifest.["workflow_sha"]
               manifest.["artifact_id"]; payload; digest; now; now |])
        true
    | [| row |] ->
        let existingDigest = row :?> string
        if existingDigest <> digest then
            failwith "conflicting batch for workflow attempt"
        false
    | _ -> failwith "Unexpected query result"

let registerJob (runId: int) (runAttempt: int) (job: Map<string, obj>): bool =
    if not (Map.containsKey "job_id" job) || not (Map.containsKey "attempt_id" job) then
        failwith "job and attempt identity required"
        
    let jobId = job.["job_id"] :?> string
    let attemptId = job.["attempt_id"] :?> string
    let payload, digest = canonical job
    let now = int (DateTimeOffset.UtcNow.ToUnixTimeSeconds())
    
    use db = connect()
    initialize db
    use tx = db.BeginTransaction()
    
    let batchRows = db.ExecuteQuery(
        "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", 
        [| runId; runAttempt |])
    
    if Array.isEmpty batchRows then
        failwith "batch not registered"
    
    let rows = db.ExecuteQuery(
        "SELECT request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [| runId; runAttempt; jobId |])
    
    match rows with
    | [||] ->
        db.Execute(
            "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)",
            [| runId; runAttempt; jobId; attemptId; payload; digest; "pending"; now |])
        true
    | [| row |] ->
        let existingDigest = row :?> string
        if existingDigest <> digest then
            failwith "conflicting job identity"
        false
    | _ -> failwith "Unexpected query result"

let registerExcluded (runId: int) (runAttempt: int) (job: Map<string, obj>): unit =
    let validReasons = set ["source_contains_credentials"; "source_too_large"; "source_invalid_utf8"; "source_target_ineligible"; "source_empty"]
    let reason = job.["excluded_reason"] :?> string
    
    if not (validReasons.Contains(reason)) || 
       not (Map.containsKey "job_id" job) || 
       not (Map.containsKey "attempt_id" job) then
        failwith "invalid pre-submission exclusion"
    
    let jobId = job.["job_id"] :?> string
    let attemptId = job.["attempt_id"] :?> string
    let payload, digest = canonical job
    let now = int (DateTimeOffset.UtcNow.ToUnixTimeSeconds())
    
    use db = connect()
    initialize db
    use tx = db.BeginTransaction()
    
    let batchRows = db.ExecuteQuery(
        "SELECT 1 FROM actions_batches WHERE run_id=? AND run_attempt=?", 
        [| runId; runAttempt |])
    
    if Array.isEmpty batchRows then
        failwith "batch not registered"
    
    let existingRows = db.ExecuteQuery(
        "SELECT request_sha256,status FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [| runId; runAttempt; jobId |])
    
    match existingRows with
    | [||] ->
        db.Execute(
            "INSERT INTO actions_batch_jobs VALUES (?,?,?,?,?,?,?,NULL,?)", 
            [| runId; runAttempt; jobId; attemptId; payload; digest; "failed"; now |])
    | [| row |] ->
        let values = row :?> (string * string)
        if values <> (digest, "failed") then
            failwith "conflicting excluded job"
    | _ -> failwith "Unexpected query result"
    
    db.Execute(
        "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)",
        [| runId; runAttempt; jobId; attemptId; now |])

let claimJob (runId: int) (runAttempt: int) (jobId: string): Map<string, obj> option =
    use db = connect()
    initialize db
    use tx = db.BeginTransaction()
    
    let updatedCount = 
        // This would need to be implemented differently since we can't get rowcount directly
        // Placeholder for UPDATE operation
        0
    
    if updatedCount = 0 then
        None
    else
        let rows = db.ExecuteQuery(
            "SELECT request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
            [| runId; runAttempt; jobId |])
        
        match rows with
        | [| row |] ->
            let json = row :?> string
            // Deserialize JSON to Map - placeholder
            Some(Map.empty)
        | _ -> None

let getJob (runId: int) (runAttempt: int) (jobId: string): Map<string, obj> option =
    use db = connect()
    initialize db
    
    let rows = db.ExecuteQuery(
        """SELECT status,request_json,result_json,
           EXISTS (SELECT 1 FROM actions_batch_releases r WHERE r.run_id=j.run_id 
           AND r.run_attempt=j.run_attempt AND r.job_id=j.job_id AND r.attempt_id=j.attempt_id) 
           FROM actions_batch_jobs j 
           WHERE run_id=? AND run_attempt=? AND job_id=?""",
        [| runId; runAttempt; jobId |])
    
    match rows with
    | [| row |] ->
        let values = row :?> (string * string * string * bool)
        let status, requestJson, resultJson, released = values
        
        let job = JsonSerializer.Deserialize<Map<string, obj>>(requestJson)
        let result = if resultJson <> null then JsonSerializer.Deserialize<Map<string, obj>>(resultJson) else Map.empty
        
        Some(Map [("status", box status); ("job", box job); ("result", box result); ("released", box released)])
    | _ -> None

let recordRelease (runId: int) (runAttempt: int) (jobId: string) (attemptId: string): unit =
    use db = connect()
    initialize db
    use tx = db.BeginTransaction()
    
    let rows = db.ExecuteQuery(
        "SELECT status,attempt_id FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [| runId; runAttempt; jobId |])
    
    match rows with
    | [| row |] ->
        let status, existingAttemptId = row :?> (string * string)
        if status <> "completed" && status <> "failed" || existingAttemptId <> attemptId then
            failwith "release does not match terminal attempt"
        
        db.Execute(
            "INSERT OR IGNORE INTO actions_batch_releases VALUES (?,?,?,?,?)",
            [| runId; runAttempt; jobId; attemptId; int (DateTimeOffset.UtcNow.ToUnixTimeSeconds()) |])
    | _ -> failwith "release does not match terminal attempt"

let recordOutcome (runId: int) (runAttempt: int) (jobId: string) (attemptId: string) (status: string) (result: Map<string, obj> option): bool =
    if not (Set.contains status (set ["completed"; "failed"; "unknown"])) then
        failwith "invalid terminal status"
    
    if status = "completed" && result.IsNone then
        failwith "completed attempt requires a result"
    
    if status <> "completed" && result.IsSome then
        failwith "only completed attempts have results"
    
    let serialized = 
        match result with
        | Some r -> fst (canonical r)
        | None -> null
    
    use db = connect()
    initialize db
    use tx = db.BeginTransaction()
    
    let rows = db.ExecuteQuery(
        "SELECT status,result_json,request_json FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
        [| runId; runAttempt; jobId; attemptId |])
    
    match rows with
    | [| row |] ->
        let existingStatus, existingResult, requestJson = row :?> (string * string * string)
        
        if existingStatus = status && existingResult = serialized then
            false
        elif not (Set.contains existingStatus (set ["submitted"; "unknown"])) || 
             (existingStatus = "unknown" && status = "unknown") then
            failwith "invalid attempt transition"
        else
            if status = "completed" then
                let original = JsonSerializer.Deserialize<Map<string, obj>>(requestJson)
                let resultValue = result.Value
                if resultValue.["status"] :?> string <> "ok" ||
                   not (Map.containsKey "code" resultValue) ||
                   String.IsNullOrWhiteSpace(resultValue.["code"] :?> string) then
                    failwith "result does not match submitted job"
                
                // Check other required fields match
                for key in ["job_id"; "selected_node"; "target_language"] do
                    if resultValue.ContainsKey(key) <> original.ContainsKey(key) ||
                       (resultValue.ContainsKey(key) && resultValue.[key] <> original.[key]) then
                        failwith "result does not match submitted job"
            
            db.Execute(
                "UPDATE actions_batch_jobs SET status=?,result_json=?,updated_at=? WHERE run_id=? AND run_attempt=? AND job_id=? AND attempt_id=?",
                [| status; serialized; int (DateTimeOffset.UtcNow.ToUnixTimeSeconds()); runId; runAttempt; jobId; attemptId |])
            true
    | _ -> failwith "unknown attempt"

let reassignPending (runId: int) (runAttempt: int) (jobId: string) (node: string) (deviceId: string): Map<string, obj> option =
    if String.IsNullOrEmpty(node) || String.IsNullOrEmpty(deviceId) then
        failwith "invalid node identity"
    
    use db = connect()
    initialize db
    use tx = db.BeginTransaction()
    
    let rows = db.ExecuteQuery(
        "SELECT status,request_json,request_sha256 FROM actions_batch_jobs WHERE run_id=? AND run_attempt=? AND job_id=?",
        [| runId; runAttempt; jobId |])
    
    match rows with
    | [| row |] ->
        let status, requestJson, requestSha256 = row :?> (string * string * string)
        if status <> "pending" then
            None
        else
            let job = JsonSerializer.Deserialize<Map<string, obj>>(requestJson)
            let _, digest = canonical job
            
            if digest <> requestSha256 then
                failwith "persisted job integrity mismatch"
            
            let updatedJob = Map.add "selected_node" (box node) (Map.add "selected_device_id" (box deviceId) job)
            let payload, newDigest = canonical updatedJob
            
            // This would need proper implementation with row count checking
            // Placeholder for UPDATE operation
            Some(updatedJob)
    | _ -> None
