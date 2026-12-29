// abstraction-provenance: {"artifact_sha256": "abf45e4d62dd22f6448e1f4380f5ef43b2b599bc6f21498ca334b8d3ff2fb106", "source_sha256": "dee073b71ed62ff77e8afb8d91e3d2effd830203f22544571f4242b1d3f226ff", "target_language": "fsharp"}
// gateway_transport.py — portiert nach fsharp
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

module GatewayTransport

open System
open System.Collections.Generic
open System.Diagnostics
open System.IO
open System.Net
open System.Security.Cryptography
open System.Text
open System.Text.Json
open System.Text.RegularExpressions

type private Data = Dictionary<string, obj>

exception TransportUnresolved of string

let private failureReasons =
    set [
        "provider_billing"; "provider_authentication"; "provider_permission"
        "provider_rate_limit"; "provider_invalid_request"; "provider_model_unavailable"
        "provider_server_error"; "provider_timeout"; "provider_transport"
        "provider_invalid_response"; "provider_http_error"; "provider_response_too_large"
        "provider_invalid_json"; "provider_missing_fields"; "provider_incomplete_finish"
        "provider_empty_content"; "provider_usage_limit"; "worker_failed"
        "worker_input_or_system"; "worker_invalid_job"; "worker_node_mismatch"
        "worker_credential_missing"; "worker_invalid_settings"; "worker_response_too_large"
        "worker_exit_nonzero"; "worker_unavailable"; "worker_job_already_admitted"
        "worker_capacity"; "node_process_restarted"; "worker_invalid_response"
        "source_correction_unsupported"; "source_correction_source_hash_mismatch"
        "source_correction_corrected_hash_mismatch"; "source_correction_rejected"
    ]

let private asData (value: obj) =
    match value with
    | :? Data as data -> data
    | _ -> Dictionary<string, obj>()

let private get (data: Data) key =
    match data.TryGetValue(key) with
    | true, value -> value
    | _ -> null

let private contains (data: Data) key = data.ContainsKey(key)

let private put (data: Data) key value = data[key] <- value

let private stringValue (value: obj) =
    match value with
    | :? string as text -> Some text
    | _ -> None

let private isTrue (value: obj) = value :? bool && unbox<bool> value

let private isInteger (value: obj) =
    match value with
    | :? int -> true
    | :? int64 -> true
    | :? uint32 -> true
    | :? uint64 -> true
    | _ -> false

let private int64Value (value: obj) =
    match value with
    | :? int as number -> int64 number
    | :? int64 as number -> number
    | :? uint32 as number -> int64 number
    | :? uint64 as number when number <= uint64 Int64.MaxValue -> int64 number
    | _ -> 0L

let private toData (element: JsonElement) =
    let rec convert (item: JsonElement) : obj =
        match item.ValueKind with
        | JsonValueKind.Object ->
            let result = Data()
            for property in item.EnumerateObject() do
                result[property.Name] <- convert property.Value
            result :> obj
        | JsonValueKind.Array ->
            item.EnumerateArray() |> Seq.map convert |> Seq.toList :> obj
        | JsonValueKind.String -> item.GetString() :> obj
        | JsonValueKind.Number ->
            match item.TryGetInt64() with
            | true, number -> box number
            | _ -> box (item.GetDouble())
        | JsonValueKind.True -> box true
        | JsonValueKind.False -> box false
        | _ -> null
    convert element |> asData

let private jsonBytes (value: obj) =
    JsonSerializer.SerializeToUtf8Bytes(value)

let private jsonObjectBytes (value: Data) =
    JsonSerializer.SerializeToUtf8Bytes(value)

let private dataOfBytes (bytes: byte[]) =
    use document = JsonDocument.Parse(bytes)
    if document.RootElement.ValueKind <> JsonValueKind.Object then
        raise (JsonException("Expected a JSON object"))
    toData document.RootElement

let failure_reason (status: obj) =
    let reason = get (asData status) "reason"
    match stringValue reason with
    | Some value when failureReasons.Contains(value) -> value
    | _ -> "unspecified"

let private sensitivePrefix =
    Regex(@"^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)",
          RegexOptions.IgnoreCase ||| RegexOptions.CultureInvariant)

let private safeCodePattern =
    Regex(@"^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$",
          RegexOptions.CultureInvariant)

let private validSafeCode value =
    match stringValue value with
    | Some text -> safeCodePattern.IsMatch(text) && not (sensitivePrefix.IsMatch(text))
    | None -> false

let safe_diagnostics (status: obj) =
    let raw = get (asData status) "diagnostics"
    match raw with
    | :? (obj list) as items ->
        items
        |> List.truncate 48
        |> List.choose (fun item ->
            match item with
            | :? Data as detail ->
                let model = get detail "model"
                let provider = get detail "provider"
                let reason = get detail "reason"
                let validModel =
                    match stringValue model with
                    | Some text ->
                        Regex.IsMatch(text, @"^[A-Za-z0-9_.:/-]{1,160}$",
                                      RegexOptions.CultureInvariant)
                    | None -> false
                let validProvider =
                    match stringValue provider with
                    | Some ("openai" | "openrouter" | "ollama" | "docker") -> true
                    | _ -> false
                let validReason =
                    match stringValue reason with
                    | Some text -> failureReasons.Contains(text)
                    | None -> false
                if not validModel || not validProvider || not validReason then
                    None
                else
                    let result = Data()
                    put result "model" model
                    put result "provider" provider
                    put result "reason" reason
                    let code = get detail "http_status"
                    if isInteger code && int64Value code >= 100L && int64Value code <= 599L then
                        put result "http_status" code
                    let errorCode = get detail "error_code"
                    if isInteger errorCode
                       && int64Value errorCode >= -2147483648L
                       && int64Value errorCode <= 2147483647L then
                        put result "error_code" errorCode
                    elif validSafeCode errorCode then
                        put result "error_code" errorCode
                    let errorType = get detail "error_type"
                    if validSafeCode errorType then
                        put result "error_type" errorType
                    Some (result :> obj)
            | _ -> None)
    | _ -> []

let log_diagnostics node status =
    match stringValue node with
    | Some ("node1" | "node2" | "node3" | "node4" | "node5" | "node6") ->
        for item in safe_diagnostics status do
            let detail = asData item
            let httpStatus =
                if contains detail "http_status" then string (int64Value (get detail "http_status"))
                else "0"
            let code =
                if contains detail "error_code" then
                    match stringValue (get detail "error_code") with
                    | Some text -> text
                    | None -> string (int64Value (get detail "error_code"))
                else "unknown"
            let codeKind =
                if isInteger (get detail "error_code") then "integer" else "string"
            let errorType =
                match stringValue (get detail "error_type") with
                | Some text -> text
                | None -> "unknown"
            Trace.TraceWarning(
                "provider_detail node={0} model={1} provider={2} reason={3} http={4} code={5} error_type={6} code_kind={7}",
                node, get detail "model", get detail "provider", get detail "reason",
                httpStatus, code, errorType, codeKind)
    | _ -> ()

let gateway_token () =
    let environmentToken =
        match Environment.GetEnvironmentVariable("OPENCLAW_GATEWAY_TOKEN") with
        | null -> ""
        | value -> value.Trim()
    if environmentToken <> "" then
        environmentToken
    else
        let configuredPath = Environment.GetEnvironmentVariable("OPENCLAW_CONFIG_PATH")
        let path =
            if String.IsNullOrEmpty(configuredPath) then
                Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
                             ".openclaw", "openclaw.json")
            else configuredPath
        try
            let parsed = File.ReadAllBytes(path) |> dataOfBytes
            let token =
                parsed
                |> fun root -> get root "gateway"
                |> asData
                |> fun gateway -> get gateway "auth"
                |> asData
                |> fun auth -> get auth "token"
            match stringValue token with
            | Some value when not (value.StartsWith("${", StringComparison.Ordinal)) -> value.Trim()
            | _ -> ""
        with
        | :? IOException
        | :? UnauthorizedAccessException
        | :? JsonException
        | :? ArgumentException
        | :? NullReferenceException -> ""

type GatewayTransport
    (state: Data,
     save: Data -> unit,
     url: string,
     token: string,
     ?timeout: float,
     ?interval: float,
     ?opener: (string * byte[] * int -> byte[]),
     ?clock: (unit -> float),
     ?sleep: (float -> unit)) =

    let timeout = defaultArg timeout 3900.0
    let interval = defaultArg interval 3.0
    let clock = defaultArg clock (fun () -> float (Environment.TickCount64) / 1000.0)
    let sleep = defaultArg sleep (fun seconds -> Threading.Thread.Sleep(TimeSpan.FromSeconds(seconds)))
    let mutable cursor = Dictionary<string, int>()

    let uri =
        match Uri.TryCreate(url, UriKind.Absolute) with
        | true, parsed -> parsed
        | _ -> raise (ArgumentException("invalid Gateway URL"))

    let token = token.Trim()

    let defaultOpener (requestUrl, body, requestTimeout) =
        let request = WebRequest.Create(Uri(requestUrl)) :?> HttpWebRequest
        request.Method <- "POST"
        request.ContentType <- "application/json"
        request.Headers[HttpRequestHeader.Authorization] <- "Bearer " + token
        request.Timeout <- requestTimeout * 1000
        request.ReadWriteTimeout <- requestTimeout * 1000
        request.ContentLength <- int64 body.Length
        use stream = request.GetRequestStream()
        stream.Write(body, 0, body.Length)
        stream.Close()
        use response = request.GetResponse()
        use responseStream = response.GetResponseStream()
        use memory = new MemoryStream()
        let buffer = Array.zeroCreate<byte> 8192
        let mutable total = 0
        let mutable reading = true
        while reading && total <= 4_000_000 do
            let count = responseStream.Read(buffer, 0, min buffer.Length (4_000_001 - total))
            if count = 0 then reading <- false
            else
                memory.Write(buffer, 0, count)
                total <- total + count
        memory.ToArray()

    let opener = defaultArg opener defaultOpener

    do
        if (uri.Scheme <> Uri.UriSchemeHttp && uri.Scheme <> Uri.UriSchemeHttps)
           || String.IsNullOrEmpty(uri.Host) then
            raise (ArgumentException("invalid Gateway URL"))
        if uri.Scheme = Uri.UriSchemeHttp
           && uri.Host <> "127.0.0.1"
           && uri.Host <> "localhost"
           && uri.Host <> "::1" then
            raise (ArgumentException("unencrypted Gateway must use loopback"))
        if token = "" || timeout <= 0.0 || interval <= 0.0 then
            raise (ArgumentException("Gateway token and positive timeouts required"))

    member private _.request(node: string, request: Data, deviceId: obj option) =
        let payload = Data()
        put payload "node" (box node)
        put payload "device_id" (match deviceId with Some value -> value | None -> null)
        put payload "request" (request :> obj)
        let bytes = jsonObjectBytes payload
        try
            let raw = opener(url, bytes, if node = "node4" then 150 else 40)
            if raw.Length > 4_000_000 then
                raise (InvalidDataException("response too large"))
            let data = dataOfBytes raw
            if not (contains data "result") then
                raise (InvalidDataException("invalid gateway response"))
            match deviceId with
            | Some expected when get data "device_id" <> expected ->
                raise (InvalidDataException("gateway device identity mismatch"))
            | _ -> ()
            get data "result"
        with
        | TransportUnresolved _ as error -> raise error
        | :? IOException
        | :? WebException
        | :? JsonException
        | :? InvalidDataException
        | :? ArgumentException
        | :? FormatException ->
            raise (TransportUnresolved("Gateway request failed"))

    member this.available() =
        let request = Data()
        put request "operation" (box "availability")
        let result = this.request("node1", request, None)
        match result with
        | :? Data as data -> data
        | _ -> raise (TransportUnresolved("invalid node availability"))

    member private this.release(original: Data, entry: Data) =
        if isTrue (get entry "released") then
            ()
        else
            try
                let request = Data()
                put request "operation" (box "release")
                put request "job_id" (get original "job_id")
                put request "attempt_id" (get original "attempt_id")
                let result =
                    this.request(
                        string (get original "selected_node"),
                        request,
                        Some (get original "selected_device_id"))
                match result with
                | :? Data as resultData
                    when get resultData "status" = box "released"
                         && [ "job_id"; "attempt_id"; "selected_node"; "target_language" ]
                            |> List.forall (fun key -> get resultData key = get original key) ->
                    put entry "released" (box true)
                    save state
                | _ -> ()
            with
            | TransportUnresolved _ -> ()

    member this.reconcile_node(node: string, device: obj, ?budget: int) =
        let budget = defaultArg budget 8
        let entries = asData (get state "auftraege")
        let candidates =
            entries
            |> Seq.choose (fun pair ->
                match pair.Value with
                | :? Data as entry when not (isTrue (get entry "released")) ->
                    let job = asData (get entry "job")
                    let validStatus =
                        match stringValue (get entry "status") with
                        | Some ("submitted" | "unknown" | "completed" | "failed" | "rejected") -> true
                        | _ -> false
                    if get job "selected_node" = box node
                       && get job "selected_device_id" = device
                       && validStatus then
                        Some (pair.Key, entry, job)
                    else None
                | _ -> None)
            |> Seq.toList
            |> List.rev

        let old = candidates |> List.skip (min 4 candidates.Length)
        let start =
            match cursor.TryGetValue(node) with
            | true, value -> value % max 1 old.Length
            | _ -> 0
        cursor[node] <- start + max 1 (budget - 4)
        let ordered =
            let current = candidates |> List.truncate 4
            let rotated = (old @ old) |> List.skip start |> List.truncate old.Length
            current @ rotated |> List.truncate (max 0 budget)

        let mutable busy = 0
        for key, entry, job in ordered do
            let required =
                [ "source_sha256"; "target_language"; "attempt_id"; "job_id"; "selected_node" ]
            let complete = required |> List.forall (fun field -> not (isNull (get job field)))
            let sourceHash = stringValue (get job "source_sha256")
            let language = stringValue (get job "target_language")
            let keyMatches =
                match sourceHash, language with
                | Some hash, Some target -> key = hash + ":" + target
                | _ -> false
            let source =
                match stringValue (get job "original_source_text") with
                | Some text when text <> "" -> Some text
                | _ -> stringValue (get job "source_text")
            let sourceMatches =
                match source, sourceHash with
                | Some text, Some hash ->
                    let digest = SHA256.HashData(Encoding.UTF8.GetBytes(text))
                    Convert.ToHexString(digest).ToLowerInvariant() = hash
                | _ -> false
            if complete && keyMatches && sourceMatches then
                let request = Data()
                put request "operation" (box "status")
                put request "job_id" (get job "job_id")
                put request "attempt_id" (get job "attempt_id")
                let status =
                    try this.request(node, request, Some device)
                    with
                    | TransportUnresolved _ -> raise (TransportUnresolved("reconciliation unavailable"))
                match status with
                | :? Data as statusData ->
                    let identityMatches =
                        required
                        |> List.skip 1
                        |> List.forall (fun field -> get statusData field = get job field)
                    if identityMatches then
                        match stringValue (get statusData "status") with
                        | Some "running" -> busy <- busy + 1
                        | Some "released" ->
                            match stringValue (get entry "status") with
                            | Some ("completed" | "failed" | "unknown" | "rejected") ->
                                put entry "released" (box true)
                                save state
                            | _ -> ()
                        | Some "unknown"
                            when get statusData "reason" <> box "node_process_restarted" ->
                            busy <- busy + 1
                        | Some (("completed" | "failed" | "unknown") as terminalState) ->
                            let currentState = stringValue (get entry "status")
                            match currentState with
                            | Some ("submitted" | "unknown") ->
                                try
                                    this.consume_terminal(job, entry, statusData) |> ignore
                                with
                                | TransportUnresolved _ ->
                                    if stringValue (get entry "status") <> Some terminalState then
                                        ()
                                if terminalState = "unknown" then
                                    let reconciliation = Data()
                                    put reconciliation "worker_status" (box "unknown")
                                    put reconciliation "reason" (box "node_process_restarted")
                                    put reconciliation "observed_at" (box (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0))
                                    put entry "reconciliation" (reconciliation :> obj)
                                    save state
                            | _ -> ()
                            let finalState = stringValue (get entry "status")
                            if finalState = Some terminalState
                               || (terminalState = "completed" && finalState = Some "rejected") then
                                this.release(job, entry)
                        | _ -> ()
                | _ -> ()
        busy

    member this.release_pending() =
        let entries = asData (get state "auftraege")
        for pair in entries do
            match pair.Value with
            | :? Data as entry ->
                match stringValue (get entry "status"), get entry "job" with
                | Some ("completed" | "rejected" | "failed"), (:? Data as job) ->
                    this.release(job, entry)
                | _ -> ()
            | _ -> ()

    member this.reject(job: Data, reason: obj) =
        let key = string (get job "source_sha256") + ":" + string (get job "target_language")
        let entries = asData (get state "auftraege")
        match entries.TryGetValue(key) with
        | true, (:? Data as entry) when get entry "status" = box "completed" ->
            let previousJob = asData (get entry "job")
            if get previousJob "attempt_id" <> get job "attempt_id" then
                raise (TransportUnresolved("rejected attempt identity mismatch"))
            put entry "status" (box "rejected")
            let message =
                match reason with
                | null -> "None"
                | :? string as text -> text
                | other -> string other
            put entry "validation_error" (box (message.Substring(0, min 500 message.Length)))
            save state
        | _ -> ()

    member this.Invoke(job: Data) =
        if isNull (get job "source_sha256")
           || isNull (get job "target_language")
           || isNull (get job "selected_device_id") then
            raise (ArgumentException("missing source identity"))

        let key = string (get job "source_sha256") + ":" + string (get job "target_language")
        let entries =
            if contains state "auftraege" then asData (get state "auftraege")
            else
                let created = Data()
                put state "auftraege" (created :> obj)
                created

        let mutable existing =
            match entries.TryGetValue(key) with
            | true, (:? Data as entry) -> Some entry
            | _ -> None

        let phase = get job "model_phase"
        let retryPhase =
            match existing with
            | Some entry -> ModelPhases.can_retry_failed entry phase
            | None -> false
        let authorizedMissing =
            match existing with
            | Some entry -> get entry "status" = box "retry_authorized_missing"
            | None -> false

        let mutable fresh = false
        match existing with
        | Some previous
            when get previous "status" = box "rejected"
                 || retryPhase
                 || authorizedMissing ->
            if not authorizedMissing then
                let previousJob = asData (get previous "job")
                this.release(previousJob, previous)
                if not (isTrue (get previous "released")) then
                    raise (TransportUnresolved("previous attempt release is unresolved"))

            let original = Data(previous.Count + job.Count + 1)
            for pair in job do original[pair.Key] <- pair.Value
            put original "attempt_id" (box (Guid.NewGuid().ToString()))
            let previousAttempts =
                match get previous "previous_attempts" with
                | :? (obj list) as items -> items
                | _ -> []
            let previousJob = asData (get previous "job")
            let summary = Data()
            for field in [ "job_id"; "attempt_id"; "selected_node"; "model_phase" ] do
                if contains previousJob field then put summary field (get previousJob field)
            if contains previous "status" then put summary "status" (get previous "status")
            if contains previous "validation_error" then put summary "validation_error" (get previous "validation_error")
            if contains previous "reconciliation" then put summary "reconciliation" (get previous "reconciliation")
            let entry = Data()
            put entry "job" (original :> obj)
            put entry "status" (box "submitted")
            put entry "previous_attempts" (previousAttempts @ [ summary :> obj ] :> obj)
            entries[key] <- entry
            save state
            existing <- Some entry
            fresh <- true
        | None -> fresh <- true
        | _ -> ()

        if existing.IsNone then
            let original = Data(job.Count + 1)
            for pair in job do original[pair.Key] <- pair.Value
            put original "attempt_id" (box (Guid.NewGuid().ToString()))
            let entry = Data()
            put entry "job" (original :> obj)
            put entry "status" (box "submitted")
            entries[key] <- entry
            save state
            existing <- Some entry
            fresh <- true

        let entry = existing.Value
        let original = asData (get entry "job")
        for pair in original do job[pair.Key] <- pair.Value

        if isTrue (get entry "released") && get entry "status" = box "unknown" then
            raise (TransportUnresolved("attempt requires reconciliation"))
        if not (isNull (get entry "response")) then
            this.release(original, entry)
            get entry "response"
        elif get entry "status" = box "failed" then
            raise (TransportUnresolved("attempt requires reconciliation"))
        else
            let mutable status: obj = null
            if fresh then
                try
                    let request = Data()
                    put request "operation" (box "execute")
                    put request "job" (original :> obj)
                    status <- this.request(
                        string (get original "selected_node"),
                        request,
                        Some (get original "selected_device_id"))
                with
                | TransportUnresolved _ -> ()

            let deadline = clock() + timeout
            let mutable finished = false
            let mutable response: obj = null
            while not finished do
                if isNull status then
                    let request = Data()
                    put request "operation" (box "status")
                    put request "job_id" (get original "job_id")
                    put request "attempt_id" (get original "attempt_id")
                    status <-
                        this.request(
                            string (get original "selected_node"),
                            request,
                            Some (get original "selected_device_id"))

                match status with
                | :? Data as statusData ->
                    let identityMatches =
                        [ "job_id"; "attempt_id"; "selected_node"; "target_language" ]
                        |> List.forall (fun field -> get statusData field = get original field)
                    if not identityMatches then
                        raise (TransportUnresolved("status identity mismatch"))
                    match stringValue (get statusData "status") with
                    | Some ("completed" | "failed" | "unknown") ->
                        response <- this.consume_terminal(original, entry, statusData)
                        finished <- true
                    | Some "running" when clock() < deadline ->
                        sleep interval
                        status <- null
                    | Some "running" -> raise (TransportUnresolved("attempt is unresolved"))
                    | _ -> raise (TransportUnresolved("attempt is unresolved"))
                | _ -> raise (TransportUnresolved("attempt is not known by the node"))
            response

    member private this.consume_terminal(original: Data, entry: Data, status: Data) =
        match stringValue (get status "status") with
        | Some "completed" ->
            let response = get status "response"
            match response with
            | :? Data as responseData ->
                let valid =
                    get responseData "status" = box "ok"
                    && [ "job_id"; "selected_node"; "target_language" ]
                       |> List.forall (fun field -> get responseData field = get original field)
                    && (match stringValue (get responseData "code") with
                        | Some code -> not (String.IsNullOrWhiteSpace(code))
                        | None -> false)
                if not valid then
                    raise (TransportUnresolved("invalid translation result"))
                put entry "response" response
                put entry "status" (box "completed")
                save state
                log_diagnostics (get original "selected_node") response
                this.release(original, entry)
                response
            | _ -> raise (TransportUnresolved("invalid translation result"))
        | Some (("failed" | "unknown") as stateName) ->
            put entry "status" (box stateName)
            put entry "failure_reason" (box (failure_reason (status :> obj)))
            put entry "diagnostics" (safe_diagnostics (status :> obj) :> obj)
            if stateName = "failed" then
                put entry "failed_at" (box (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0))
            save state
            log_diagnostics (get original "selected_node") (status :> obj)
            if stateName = "failed" then this.release(original, entry)
            raise (TransportUnresolved("worker_" + stateName + ":" + string (get entry "failure_reason")))
        | _ -> raise (TransportUnresolved("attempt is unresolved"))

    member this.Call(job: Data) = this.Invoke(job)

    interface Func<Data, obj> with
        member this.Invoke(job) = this.Invoke(job)
