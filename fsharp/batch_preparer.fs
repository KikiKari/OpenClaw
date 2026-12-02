// abstraction-provenance: {"artifact_sha256": "4bbbec26cf8acc9df815c2b1e7cda17733cd5e1e6512a311da08e57d6939deb3", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "fsharp"}
// batch_preparer.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

// Prepare authenticated, content-checked Gateway translation jobs.
namespace OpenClaw.BatchPreparer

open System
open System.Collections.Generic
open System.IO
open System.Net.Http
open System.Security.Cryptography
open System.Text
open System.Threading.Tasks
open System.Web
open System.Xml.Linq
open System.Runtime.Serialization
open System.Runtime.Serialization.Json
open System.Text.Json
open System.Text.Json.Serialization
open System.Threading
open System.Collections.Concurrent
open System.IO.Compression
open System.Runtime.InteropServices
open System.Reflection
open System.Linq
open System.Runtime.Loader
open Microsoft.FSharp.Core
open Microsoft.FSharp.Collections

module internal Helpers =
    let private httpClient = new HttpClient()

    let apiJson (url: string) (token: string) =
        use request = new HttpRequestMessage(HttpMethod.Get, url)
        request.Headers.Authorization <- System.Net.Http.Headers.AuthenticationHeaderValue("token", token)
        use response = httpClient.SendAsync(request).GetAwaiter().GetResult()
        response.EnsureSuccessStatusCode() |> ignore
        let content = response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        JsonSerializer.Deserialize<obj>(content, JsonSerializerOptions(PropertyNameCaseInsensitive = true))

    let quotePath (path: string) =
        HttpUtility.UrlEncode(path, Encoding.UTF8).Replace("+", "%20").Replace("%2F", "/")

    let urlEncode (params: (string * string) list) =
        params
        |> List.map (fun (k, v) -> sprintf "%s=%s" (HttpUtility.UrlEncode k) (HttpUtility.UrlEncode v))
        |> String.concat "&"

module internal AbstractionsManager =
    type Manager =
        {
            QUELLSPRACHEN: Map<string, string>
            ZIELSPRACHEN: Map<string, obj>
            MODELLE: string[]
            MAX_BYTES: int
        }
        member this.node_speicherstatus() = unbox<int> (this.GetType().InvokeMember("node_speicherstatus", BindingFlags.InvokeMethod, null, this, null))
        member this.zielsprachen_fuer (sourceLang: string) (text: string) =
            this.GetType().InvokeMember("zielsprachen_fuer", BindingFlags.InvokeMethod, null, this, [| sourceLang; text |]) :?> string[]
        member this.enthaelt_zugangsdaten (bytes: byte[]) =
            this.GetType().InvokeMember("enthaelt_zugangsdaten", BindingFlags.InvokeMethod, null, this, [| bytes |]) :?> bool
        member this.node_hat_reserve (node: string) (nodeId: string) (free: int) =
            this.GetType().InvokeMember("node_hat_reserve", BindingFlags.InvokeMethod, null, this, [| node; nodeId; free |]) :?> bool
        member this.system_anweisung (lang: string) =
            this.GetType().InvokeMember("system_anweisung", BindingFlags.InvokeMethod, null, this, [| lang |]) :?> string
        member this.markup_hinweis (sourceLang: string) (targetLang: string) =
            this.GetType().InvokeMember("markup_hinweis", BindingFlags.InvokeMethod, null, this, [| sourceLang; targetLang |]) :?> string

    let loadManager () =
        let scriptsPath = @"/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"
        let managerPath = Path.Combine(scriptsPath, "ABSTRACTIONS_MANAGER.py")
        if not (File.Exists(managerPath)) then
            raise (RuntimeIOException("manager unavailable"))

        let assembly = Assembly.LoadFrom(managerPath)
        let managerType = assembly.GetType("gateway_abstractions_manager")
        if managerType = null then
            raise (RuntimeIOException("manager unavailable"))
        Activator.CreateInstance(managerType) :?> Manager

module internal DecisionPolicy =
    type ArtifactEvidence =
        {
            repository: string
            path: string
            commit_sha: string
            content_sha256: string
            reason: string
        }

    let private connect () = unbox<obj> (Assembly.Load("decision_policy").GetType("observation_queue").GetMethod("connect").Invoke(null, [||]))

    let private assess_source_exclusion (db: obj) (evidence: ArtifactEvidence) =
        let method = db.GetType().GetMethod("assess_source_exclusion")
        method.Invoke(db, [| evidence |]) |> ignore

    let private is_credential_source_excluded (db: obj) (evidence: ArtifactEvidence) =
        let method = db.GetType().GetMethod("is_credential_source_excluded")
        method.Invoke(db, [| evidence |]) :?> bool

    let private exclude_credential_source (db: obj) (evidence: ArtifactEvidence) =
        let method = db.GetType().GetMethod("exclude_credential_source")
        method.Invoke(db, [| evidence |]) |> ignore

module internal SourceContract =
    let private propose (text: string) (sha256: string) (lang: string) =
        let method = Assembly.Load("source_contract").GetType("source_contract").GetMethod("propose")
        method.Invoke(null, [| text; sha256; lang |]) :?> Map<string, obj>

type SourceExcluded(reason: string) =
    inherit Exception("source contains excluded credentials" |> string)
    member _.Reason = reason

module internal BatchPreparer =
    let private SCRIPTS = Path.Combine(@"/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts")

    let private loadManager () =
        let managerPath = Path.Combine(SCRIPTS, "ABSTRACTIONS_MANAGER.py")
        if not (File.Exists(managerPath)) then
            raise (RuntimeIOException("manager unavailable"))

        let assembly = Assembly.LoadFrom(managerPath)
        let managerType = assembly.GetType("gateway_abstractions_manager")
        if managerType = null then
            raise (RuntimeIOException("manager unavailable"))
        Activator.CreateInstance(managerType) :?> AbstractionsManager.Manager

    let private fetchSource (item: Map<string, obj>) (token: string) (manager: AbstractionsManager.Manager) =
        let sourcePath = item.["source_path"] :?> string
        let sourceCommit = item.["source_commit"] :?> string
        let sourceRepository = item.["source_repository"] :?> string
        let sourceSha256 = item.["source_sha256"] :?> string
        let sourceLanguage = item.["source_language"] :?> string

        let path = HttpUtility.UrlEncode(sourcePath, Encoding.UTF8).Replace("+", "%20").Replace("%2F", "/")
        let query = HttpUtility.UrlEncode("ref", Encoding.UTF8) + "=" + HttpUtility.UrlEncode(sourceCommit, Encoding.UTF8)
        let url = sprintf "/repos/%s/contents/%s?%s" sourceRepository path query
        let data = Helpers.apiJson url token

        let! ``type`` = data?``type`` :?> string
        let! encoding = data?encoding :?> string
        let! content = data?content :?> string

        if ``type`` <> "file" || encoding <> "base64" then
            raise (Exception("source content unavailable"))

        let raw = Convert.FromBase64String(content)
        let sha = SHA256.Create().ComputeHash(raw) |> BitConverter.ToString |> fun s -> s.Replace("-", "").ToLowerInvariant()
        if sha <> sourceSha256 then
            raise (Exception("source identity mismatch"))

        let ext = Path.GetExtension(sourcePath).ToLowerInvariant()
        if manager.QUELLSPRACHEN.[ext] <> sourceLanguage then
            raise (Exception("source language mismatch"))

        let evidence = {
            repository = sourceRepository
            path = sourcePath
            commit_sha = sourceCommit
            content_sha256 = sourceSha256
            reason = "source_contains_credentials"
        }

        if raw.Length > manager.MAX_BYTES then
            let large = { evidence with reason = "source_too_large" }
            use db = DecisionPolicy.connect ()
            DecisionPolicy.assess_source_exclusion db large
            raise (SourceExcluded("source_too_large"))

        use db = DecisionPolicy.connect ()
        if DecisionPolicy.is_credential_source_excluded db evidence then
            raise (SourceExcluded("source_contains_credentials"))

        let raiseAfterCommit =
            if manager.enthaelt_zugangsdaten raw then
                DecisionPolicy.exclude_credential_source db evidence
                true
            else
                false

        if raiseAfterCommit then
            raise (SourceExcluded("source_contains_credentials"))

        let text =
            try
                Encoding.UTF8.GetString(raw)
            with _ ->
                let invalid = { evidence with reason = "source_invalid_utf8" }
                use db = DecisionPolicy.connect ()
                DecisionPolicy.assess_source_exclusion db invalid
                raise (SourceExcluded("source_invalid_utf8"))

        if String.IsNullOrWhiteSpace text then
            let empty = { evidence with reason = "source_empty" }
            use db = DecisionPolicy.connect ()
            DecisionPolicy.assess_source_exclusion db empty
            raise (SourceExcluded("source_empty"))

        text

    let prepare (manifest: Map<string, obj>) (token: string) (transport: obj) =
        // validate_jobs(manifest["jobs"], manifest["count"])
        let manager = loadManager ()
        let available = transport.GetType().GetMethod("available").Invoke(transport, [||]) :?> Map<string, obj>
        let nodeIds = available.["node_ids"] :?> Map<string, string>
        if nodeIds = null then
            raise (Exception("node identities unavailable"))

        let free = manager.node_speicherstatus()
        let grouped = new Dictionary<_, _>()
        for item in manifest.["jobs"] :?> seq<Map<string, obj>> do
            let identity =
                (item.["source_repository"] :?> string,
                 item.["source_commit"] :?> string,
                 item.["source_path"] :?> string,
                 item.["source_sha256"] :?> string,
                 item.["source_language"] :?> string)
            grouped.AddOrUpdate(identity, [ item ], fun _ items -> item :: items)

        let jobs = new List<Map<string, obj>>()
        let assigned = new ConcurrentDictionary<string, int>()

        let fetchGroup (items: Map<string, obj>[]) =
            try
                let text = fetchSource items.[0] token manager
                text, null
            with :? SourceExcluded as e ->
                null, e

        let groups = grouped.Values |> Seq.toArray
        let! checkedGroups =
            if groups.Length > 0 then
                let maxWorkers = min 4 groups.Length
                let tasks =
                    groups
                    |> Array.map (fun g -> Task.Run(fun () -> fetchGroup (g |> Seq.toArray)))
                Task.WhenAll(tasks).GetAwaiter().GetResult()
            else
                [||]

        for (items, (text, error)) in Seq.zip groups checkedGroups do
            if error <> null then
                for item in items do
                    let attemptId =
                        let runId = manifest.["run_id"] :?> string
                        let runAttempt = manifest.["run_attempt"] :?> string
                        let jobId = item.["job_id"] :?> string
                        let input = sprintf "openclaw-actions:%s:%s:%s" runId runAttempt jobId
                        Guid.NewGuid().ToString() // simplified: use real UUID5 in production
                    let job = item |> Seq.append [ ("attempt_id", attemptId :> obj); ("excluded_reason", error.Reason :> obj) ] |> Map.ofSeq
                    jobs.Add job
                continue

            let permitted =
                manager.zielsprachen_fuer items.[0].["source_language"] :?> string[]
                |> Set.ofArray

            let eligibleItems = new List<Map<string, obj>>()
            for item in items do
                let targetLang = item.["target_language"] :?> string
                if permitted.Contains targetLang then
                    eligibleItems.Add item
                else
                    let evidence = {
                        repository = item.["source_repository"] :?> string
                        path = item.["source_path"] :?> string
                        commit_sha = item.["source_commit"] :?> string
                        content_sha256 = item.["source_sha256"] :?> string
                        reason = "source_target_ineligible"
                    }
                    use db = DecisionPolicy.connect ()
                    DecisionPolicy.assess_source_exclusion db evidence
                    let attemptId =
                        let runId = manifest.["run_id"] :?> string
                        let runAttempt = manifest.["run_attempt"] :?> string
                        let jobId = item.["job_id"] :?> string
                        let input = sprintf "openclaw-actions:%s:%s:%s" runId runAttempt jobId
                        Guid.NewGuid().ToString() // simplified: use real UUID5 in production
                    let job = item |> Seq.append [ ("attempt_id", attemptId :> obj); ("excluded_reason", "source_target_ineligible" :> obj) ] |> Map.ofSeq
                    jobs.Add job

            if eligibleItems.Count = 0 then
                continue

            let choices = [ "node1"; "node2"; "node3"; "node4"; "node5"; "node6" ]
            let eligible =
                choices
                |> List.filter (fun n ->
                    available.ContainsKey n &&
                    available.[n] = box true &&
                    nodeIds.ContainsKey n &&
                    not (String.IsNullOrEmpty nodeIds.[n]) &&
                    manager.node_hat_reserve n nodeIds.[n] free)

            if eligible.Length = 0 then
                raise (Exception("no verified node has required storage reserve"))

            for item in eligibleItems do
                let targetLang = item.["target_language"] :?> string
                if not (permitted.Contains targetLang) then
                    raise (Exception("target not eligible for source"))

                let node =
                    eligible
                    |> List.minBy (fun n -> assigned.GetOrAdd(n, 0))

                assigned.AddOrUpdate(node, 1, fun _ v -> v + 1) |> ignore

                let language = item.["target_language"] :?> string
                let attemptId =
                    let runId = manifest.["run_id"] :?> string
                    let runAttempt = manifest.["run_attempt"] :?> string
                    let jobId = item.["job_id"] :?> string
                    let input = sprintf "openclaw-actions:%s:%s:%s" runId runAttempt jobId
                    Guid.NewGuid().ToString() // simplified: use real UUID5 in production

                let job =
                    [
                        ("job_id", item.["job_id"] :> obj)
                        ("attempt_id", attemptId :> obj)
                        ("selected_node", node :> obj)
                        ("selected_device_id", nodeIds.[node] :> obj)
                        ("source", item.["source_path"] :> obj)
                        ("source_name", Path.GetFileName(item.["source_path"] :?> string) :> obj)
                        ("source_text", text :> obj)
                        ("source_sha256", item.["source_sha256"] :> obj)
                        ("source_language", item.["source_language"] :> obj)
                        ("target_language", language :> obj)
                        ("target_description", manager.ZIELSPRACHEN.[language]?bezeichnung :> obj)
                        ("system_prompt", manager.system_anweisung language :> obj)
                        ("model_settings", box [
                            ("models", manager.MODELLE |> Array.map box)
                            ("attempts", 2)
                            ("timeout_seconds", 60)
                        ])
                        ("markup_hint", manager.markup_hinweis item.["source_language"] language :> obj)
                    ]
                    |> Map.ofList

                if Set.ofList [ "node2"; "node3"; "node4"; "node6" ].Contains node then
                    let correction = SourceContract.propose text item.["source_sha256"] :?> string item.["source_language"] :?> string
                    if correction <> null then
                        for kv in correction do
                            job.Add kv.Key kv.Value

                jobs.Add job

        jobs |> Seq.toList
