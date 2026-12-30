// abstraction-provenance: {"artifact_sha256": "deb02f33aa99ec89de317495fde47f0deb604963aa0880ecbdf53bc1f5412187", "source_sha256": "52d6d1d4069d14384532b4ca2506e00e112ec0ca541ea1bfc373d6236bb45acf", "target_language": "fsharp"}
// gateway_transport.py — portiert nach fsharp
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

open System
open System.Collections.Generic
open System.IO
open System.Net
open System.Net.Http
open System.Text
open System.Text.Json
open System.Text.RegularExpressions
open System.Threading
open System.Threading.Tasks

exception TransportUnresolved of string

module GatewayTransport =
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

    let private asDictionary (value: obj) =
        match value with
        | :? IDictionary<string, obj> as dictionary -> Some dictionary
        | _ -> None

    let private get (dictionary: IDictionary<string, obj>) key =
        match dictionary.TryGetValue(key) with
        | true, value -> value
        | _ -> null

    let private has (dictionary: IDictionary<string, obj>) key =
        dictionary.ContainsKey(key)

    let private set (dictionary: IDictionary<string, obj>) key value =
        dictionary.[key] <- value

    let private dict (pairs: seq<string * obj>) =
        let result = Dictionary<string, obj>(StringComparer.Ordinal)
        for key, value in pairs do
            result.[key] <- value
        result

    let private stringValue (value: obj) =
        match value with
        | :? string as text -> Some text
        | _ -> None

    let private asList (value: obj) =
        match value with
        | :? (obj list) as items -> Some items
        | :? (obj array) as items -> Some (Array.toList items)
        | :? IList<obj> as items -> Some (items |> Seq.toList)
        | _ -> None

    let private isInteger (value: obj) =
        match value with
        | :? bool -> false
        | :? sbyte | :? byte | :? int16 | :? uint16 | :? int | :? uint32
        | :? int64 | :? uint64 -> true
        | _ -> false

    let private tryInt64 (value: obj) =
        try
            match value with
            | :? int as v -> Some(int64 v)
            | :? int64 as v -> Some v
            | :? uint32 as v -> Some(int64 v)
            | :? uint64 as v when v <= uint64 Int64.MaxValue -> Some(int64 v)
            | :? int16 as v -> Some(int64 v)
            | :? uint16 as v -> Some(int64 v)
            | :? sbyte as v -> Some(int64 v)
            | :? byte as v -> Some(int64 v)
            | _ -> None
        with _ -> None

    let private jsonValue (element: JsonElement) : obj =
        match element.ValueKind with
        | JsonValueKind.Object ->
            let result = Dictionary<string, obj>(StringComparer.Ordinal)
            for property in element.EnumerateObject() do
                result.[property.Name] <- jsonValue property.Value
            result
        | JsonValueKind.Array ->
            element.EnumerateArray() |> Seq.map jsonValue |> Seq.toList
        | JsonValueKind.String -> box (element.GetString())
        | JsonValueKind.Number ->
            match element.TryGetInt64() with
            | true, value -> box value
            | _ -> box (element.GetDouble())
        | JsonValueKind.True -> box true
        | JsonValueKind.False -> box false
        | _ -> null

    let private parseJson (bytes: byte array) =
        use document = JsonDocument.Parse(bytes)
        jsonValue document.RootElement

    let private jsonBytes (value: obj) =
        JsonSerializer.SerializeToUtf8Bytes(value)

    let failure_reason (status: obj) =
        match asDictionary status with
        | Some dictionary ->
            match stringValue (get dictionary "reason") with
            | Some reason when failureReasons.Contains reason -> reason
            | _ -> "unspecified"
        | None -> "unspecified"

    let private safeErrorCodePattern =
        Regex(@"^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$", RegexOptions.CultureInvariant)

    let private secretPrefixPattern =
        Regex(@"^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)", RegexOptions.IgnoreCase ||| RegexOptions.CultureInvariant)

    let private safeCode (value: obj) =
        match stringValue value with
        | Some text when safeErrorCodePattern.IsMatch(text) && not (secretPrefixPattern.IsMatch(text)) ->
            Some text
        | _ -> None

    let safe_diagnostics (status: obj) : obj list =
        let raw =
            match asDictionary status with
            | Some dictionary -> get dictionary "diagnostics"
            | None -> null

        match asList raw with
        | None -> []
        | Some items ->
            items
            |> List.truncate 48
            |> List.choose (fun item ->
                match asDictionary item with
                | None -> None
                | Some detail ->
                    let model = stringValue (get detail "model")
                    let provider = stringValue (get detail "provider")
                    let reason = stringValue (get detail "reason")
                    match model, provider, reason with
                    | Some model, Some provider, Some reason
                        when Regex.IsMatch(model, @"^[A-Za-z0-9_.:/-]{1,160}$", RegexOptions.CultureInvariant)
                             && Set.contains provider (set [ "openai"; "openrouter"; "ollama"; "docker" ])
                             && failureReasons.Contains reason ->
                        let result = dict [ "model", box model; "provider", box provider; "reason", box reason ]
                        let code = get detail "http_status"
                        match tryInt64 code with
                        | Some number when number >= 100L && number <= 599L ->
                            set result "http_status" (box (int number))
                        | _ -> ()
                        let errorCode = get detail "error_code"
                        if isInteger errorCode then
                            match tryInt64 errorCode with
                            | Some number when number >= -2147483648L && number <= 2147483647L ->
                                set result "error_code" (box (int number))
                            | _ -> ()
                        else
                            match safeCode errorCode with
                            | Some text -> set result "error_code" (box text)
                            | None -> ()
                        match safeCode (get detail "error_type") with
                        | Some text -> set result "error_type" (box text)
                        | None -> ()
                        Some (box result)
                    | _ -> None)

    let log_diagnostics node status =
        if Set.contains node (set [ "node1"; "node2"; "node3"; "node4"; "node5"; "node6" ]) then
            for item in safe_diagnostics status do
                let detail = asDictionary item |> Option.get
                let code = get detail "error_code"
                let codeKind = if isInteger code then "integer" else "string"
                let http =
                    match get detail "http_status" with
                    | null -> box 0
                    | value -> value
                let errorCode =
                    match get detail "error_code" with
                    | null -> box "unknown"
                    | value -> value
                let errorType =
                    match get detail "error_type" with
                    | null -> box "unknown"
                    | value -> value
                let message =
                    sprintf
                        "provider_detail node=%s model=%s provider=%s reason=%s http=%O code=%O error_type=%O code_kind=%s"
                        node (get detail "model") (get detail "provider") (get detail "reason")
                        http errorCode errorType codeKind
                let logger = Microsoft.Extensions.Logging.LoggerFactory.Create(fun builder -> builder.AddConsole() |> ignore)
                logger.CreateLogger("abstractions").LogWarning("{Message}", message)
                logger.Dispose()

    let gateway_token () =
        let environmentToken = Environment.GetEnvironmentVariable("OPENCLAW_GATEWAY_TOKEN")
        let token = if isNull environmentToken then "" else environmentToken.Trim()
        if token <> "" then token
        else
            let configuredPath = Environment.GetEnvironmentVariable("OPENCLAW_CONFIG_PATH")
            let path =
                if not (String.IsNullOrEmpty configuredPath) then configuredPath
                else Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".openclaw", "openclaw.json")
            try
                let content = File.ReadAllBytes(path)
                match parseJson content |> asDictionary with
                | Some config ->
                    match asDictionary (get config "gateway") with
                    | Some gateway ->
                        match asDictionary (get gateway "auth") with
                        | Some auth ->
                            match stringValue (get auth "token") with
                            | Some value when not (value.StartsWith("${", StringComparison.Ordinal)) -> value.Trim()
                            | _ -> ""
                        | None -> ""
                    | None -> ""
                | None -> ""
            with
            | :? IOException
            | :? UnauthorizedAccessException
            | :? JsonException
            | :? ArgumentException
            | :? InvalidOperationException -> ""

    let private defaultOpener (url: string, payload: byte array, authorization: string, timeout: float) =
        use client = new HttpClient()
        use request = new HttpRequestMessage(HttpMethod.Post, url)
        request.Headers.Authorization <- Net.Http.Headers.AuthenticationHeaderValue("Bearer", authorization)
        request.Content <- new ByteArrayContent(payload)
        request.Content.Headers.ContentType <- Net.Http.Headers.MediaTypeHeaderValue("application/json")
        use cancellation = new CancellationTokenSource(TimeSpan.FromSeconds(timeout))
        use response = client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellation.Token).GetAwaiter().GetResult()
        response.EnsureSuccessStatusCode() |> ignore
        use stream = response.Content.ReadAsStream(cancellation.Token)
        use memory = new MemoryStream()
        let buffer = Array.zeroCreate<byte> 8192
        let mutable total = 0
        let mutable reading = true
        while reading && total <= 4_000_000 do
            let count = stream.Read(buffer, 0, min buffer.Length (4_000_001 - total))
            if count = 0 then reading <- false
            else
                memory.Write(buffer, 0, count)
                total <- total + count
        memory.ToArray()

type GatewayTransport
    (
        state: Dictionary<string, obj>,
        save: Dictionary<string, obj> -> unit,
        url: string,
        token: string,
        ?timeout: float,
        ?interval: float,
        ?opener: (string * byte array * string * float -> byte array),
        ?clock: (unit -> float),
        ?sleep: (float -> unit)
    ) as this =

    let timeout = defaultArg timeout 3900.0
    let interval = defaultArg interval 3.0
    let opener = defaultArg opener GatewayTransport.defaultOpener
    let clock = defaultArg clock (fun () -> Diagnostics.Stopwatch.GetTimestamp() / float Diagnostics.Stopwatch.Frequency)
    let sleep = defaultArg sleep (fun seconds -> Thread.Sleep(TimeSpan.FromSeconds(seconds)))
    let mutable cursor = Dictionary<string, int>(StringComparer.Ordinal)

    do
        let parsed =
            match Uri.TryCreate(url, UriKind.Absolute) with
            | true, value -> value
            | _ -> raise (ArgumentException("invalid Gateway URL"))
        if parsed.Scheme <> Uri.UriSchemeHttp && parsed.Scheme <> Uri.UriSchemeHttps then
            raise (ArgumentException("invalid Gateway URL"))
        if String.IsNullOrEmpty parsed.Host then
            raise (ArgumentException("invalid Gateway URL"))
        if parsed.Scheme = Uri.UriSchemeHttp
           && not (Set.contains parsed.Host (set [ "127.0.0.1"; "localhost"; "::1" ])) then
            raise (ArgumentException("unencrypted Gateway must use loopback"))
        if String.IsNullOrWhiteSpace token || timeout <= 0.0 || interval <= 0.0 then
            raise (ArgumentException("Gateway token and positive timeouts required"))

    let token = token.Trim()

    let request node requestValue deviceId =
        let payload =
            box (
                dict [
                    "node", box node
                    "device_id", deviceId
                    "request", requestValue
                ])
            |> GatewayTransport.jsonBytes

        try
            let bytes = opener (url, payload, token, if node = "node4" then 150.0 else 40.0)
            if bytes.Length > 4_000_000 then raise (InvalidDataException("response too large"))
            let data = GatewayTransport.parseJson bytes
            match GatewayTransport.asDictionary data with
            | Some dictionary when GatewayTransport.has dictionary "result" ->
                if not (isNull deviceId) && get dictionary "device_id" <> deviceId then
                    raise (InvalidDataException("gateway device identity mismatch"))
                get dictionary "result"
            | _ -> raise (InvalidDataException("invalid gateway response"))
        with
        | TransportUnresolved _ as error -> raise error
        | :? IOException
        | :? WebException
        | :? HttpRequestException
        | :? JsonException
        | :? InvalidDataException
        | :? ArgumentException
        | :? OperationCanceledException ->
            raise (TransportUnresolved("Gateway request failed"))

    let release (original: IDictionary<string, obj>) (entry: IDictionary<string, obj>) =
        if get entry "released" <> box true then
            try
                let result =
                    request
                        (string (get original "selected_node"))
                        (box (dict [
                            "operation", box "release"
                            "job_id", get original "job_id"
                            "attempt_id", get original "attempt_id"
                        ]))
                        (get original "selected_device_id")
                match GatewayTransport.asDictionary result with
                | Some response
                    when get response "status" = box "released"
                         && [ "job_id"; "attempt_id"; "selected_node"; "target_language" ]
                            |> List.forall (fun key -> get response key = get original key) ->
                    set entry "released" (box true)
                    save state
                | _ -> ()
            with
            | TransportUnresolved _ -> ()

    let consumeTerminal (original: IDictionary<string, obj>) (entry: IDictionary<string, obj>) (status: IDictionary<string, obj>) =
        let stateValue = get status "status"
        if stateValue = box "completed" then
            let response = get status "response"
            match GatewayTransport.asDictionary response with
            | Some responseDictionary
                when get responseDictionary "status" = box "ok"
                     && [ "job_id"; "selected_node"; "target_language" ]
                        |> List.forall (fun key -> get responseDictionary key = get original key)
                     && (match GatewayTransport.stringValue (get responseDictionary "code") with
                         | Some code -> not (String.IsNullOrWhiteSpace code)
                         | None -> false) ->
                set entry "response" response
                set entry "status" (box "completed")
                save state
                GatewayTransport.log_diagnostics (string (get original "selected_node")) response
                release original entry
                response
            | _ -> raise (TransportUnresolved("invalid translation result"))
        elif stateValue = box "failed" || stateValue = box "unknown" then
            set entry "status" stateValue
            set entry "failure_reason" (box (GatewayTransport.failure_reason (box status)))
            set entry "diagnostics" (box (GatewayTransport.safe_diagnostics (box status)))
            if stateValue = box "failed" then
                set entry "failed_at" (box (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0))
            save state
            GatewayTransport.log_diagnostics (string (get original "selected_node")) (box status)
            if stateValue = box "failed" then release original entry
            raise (TransportUnresolved("worker_" + string stateValue + ":" + string (get entry "failure_reason")))
        else
            raise (TransportUnresolved("attempt is unresolved"))

    member _.Available() =
        let result = request "node1" (box (dict [ "operation", box "availability" ])) null
        match GatewayTransport.asDictionary result with
        | Some _ -> result
        | None -> raise (TransportUnresolved("invalid node availability"))

    member _.ReconcileNode(node: string, device: obj, ?budget: int) =
        let budget = defaultArg budget 8
        let entries =
            match GatewayTransport.asDictionary (get state "auftraege") with
            | Some value -> value
            | None -> dict [] :> IDictionary<string, obj>
        let candidates = ResizeArray<string * IDictionary<string, obj> * IDictionary<string, obj>>()
        for KeyValue(key, value) in entries do
            match GatewayTransport.asDictionary value with
            | None -> ()
            | Some entry when get entry "released" = box true -> ()
            | Some entry ->
                let jobValue = get entry "job"
                let job =
                    match GatewayTransport.asDictionary jobValue with
                    | Some value -> value
                    | None -> dict [] :> IDictionary<string, obj>
                let status = get entry "status"
                if get job "selected_node" = box node
                   && get job "selected_device_id" = device
                   && (status = box "submitted" || status = box "unknown" || status = box "completed"
                       || status = box "failed" || status = box "rejected") then
                    candidates.Add((key, entry, job))

        let ordered = candidates |> Seq.rev |> Seq.toArray
        let current =
            match GatewayTransport.asDictionary (get state "modellzyklus") with
            | Some cycle -> get cycle "start"
            | None -> null
        let ordered =
            if isNull current then ordered
            else
                ordered
                |> Array.sortBy (fun (_, _, job) -> get job "model_cycle" <> current)

        let first = ordered |> Array.truncate 4
        let old = ordered |> Array.skip (min 4 ordered.Length)
        let start =
            match cursor.TryGetValue(node) with
            | true, value when old.Length > 0 -> value % old.Length
            | _ -> 0
        cursor.[node] <- start + max 1 (budget - 4)
        let rotated =
            if old.Length = 0 then [||]
            else Array.append old.[start..] old.[..start - 1]
        let selected = Array.append first rotated |> Array.truncate (max 0 budget)
        let mutable busy = 0

        for key, entry, job in selected do
            let required = [ "source_sha256"; "target_language"; "attempt_id"; "job_id"; "selected_node" ]
            if required |> List.forall (fun name -> not (isNull (get job name)) && get job name <> box "") then
                let sourceHash = string (get job "source_sha256")
                let targetLanguage = string (get job "target_language")
                if key = sourceHash + ":" + targetLanguage then
                    let source =
                        match GatewayTransport.stringValue (get job "original_source_text") with
                        | Some text when text <> "" -> Some text
                        | _ -> GatewayTransport.stringValue (get job "source_text")
                    match source with
                    | Some text ->
                        let actualHash = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(Encoding.UTF8.GetBytes(text))).ToLowerInvariant()
                        if actualHash = sourceHash then
                            let status =
                                try
                                    request node
                                        (box (dict [
                                            "operation", box "status"
                                            "job_id", get job "job_id"
                                            "attempt_id", get job "attempt_id"
                                        ]))
                                        device
                                with
                                | TransportUnresolved _ -> raise (TransportUnresolved("reconcile interrupted"))

                            match GatewayTransport.asDictionary status with
                            | None -> ()
                            | Some statusDictionary ->
                                let identityMatches =
                                    required
                                    |> List.skip 1
                                    |> List.forall (fun name -> get statusDictionary name = get job name)
                                if identityMatches then
                                    let workerState = get statusDictionary "status"
                                    if workerState = box "running" then
                                        busy <- busy + 1
                                    elif workerState = box "released" then
                                        let entryStatus = get entry "status"
                                        if entryStatus = box "completed" || entryStatus = box "failed"
                                           || entryStatus = box "unknown" || entryStatus = box "rejected" then
                                            set entry "released" (box true)
                                            save state
                                    elif workerState = box "unknown"
                                         && get statusDictionary "reason" <> box "node_process_restarted" then
                                        busy <- busy + 1
                                    elif workerState = box "completed" || workerState = box "failed"
                                         || workerState = box "unknown" then
                                        let entryStatus = get entry "status"
                                        if entryStatus = box "submitted" || entryStatus = box "unknown" then
                                            try
                                                consumeTerminal job entry statusDictionary |> ignore
                                            with
                                            | TransportUnresolved _ ->
                                                if get entry "status" <> workerState then ()
                                        if workerState = box "unknown" then
                                            set entry "reconciliation"
                                                (box (dict [
                                                    "worker_status", box "unknown"
                                                    "reason", box "node_process_restarted"
                                                    "observed_at", box (DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0)
                                                ]))
                                            save state
                                        if get entry "status" = workerState
                                           || (workerState = box "completed" && get entry "status" = box "rejected") then
                                            release job entry
                    | None -> ()
        busy

    member _.ReleasePending() =
        match GatewayTransport.asDictionary (get state "auftraege") with
        | None -> ()
        | Some entries ->
            for KeyValue(_, value) in entries do
                match GatewayTransport.asDictionary value with
                | Some entry when
                    (get entry "status" = box "completed" || get entry "status" = box "rejected"
                     || get entry "status" = box "failed") ->
                    match GatewayTransport.asDictionary (get entry "job") with
                    | Some job -> release job entry
                    | None -> ()
                | _ -> ()

    member _.Reject(jobValue: IDictionary<string, obj>, reason: obj) =
        let key = string (get jobValue "source_sha256") + ":" + string (get jobValue "target_language")
        match GatewayTransport.asDictionary (get state "auftraege") with
        | None -> ()
        | Some entries ->
            match GatewayTransport.asDictionary (get entries key) with
            | Some entry when get entry "status" = box "completed" ->
                let original =
                    match GatewayTransport.asDictionary (get entry "job") with
                    | Some value -> value
                    | None -> dict [] :> IDictionary<string, obj>
                if get original "attempt_id" <> get jobValue "attempt_id" then
                    raise (TransportUnresolved("rejected attempt identity mismatch"))
                set entry "status" (box "rejected")
                let reasonText = if isNull reason then "None" else string reason
                set entry "validation_error" (box (reasonText.Substring(0, min 500 reasonText.Length)))
                save state
            | _ -> ()

    member _.Invoke(job: IDictionary<string, obj>) =
        if isNull (get job "source_sha256") || get job "source_sha256" = box ""
           || isNull (get job "target_language") || get job "target_language" = box ""
           || isNull (get job "selected_device_id") || get job "selected_device_id" = box "" then
            raise (ArgumentException("missing source identity"))

        let key = string (get job "source_sha256") + ":" + string (get job "target_language")
        let entries =
            match GatewayTransport.asDictionary (get state "auftraege") with
            | Some value -> value
            | None ->
                let value = dict []
                set state "auftraege" (box value)
                value :> IDictionary<string, obj>

        let mutable entry =
            match GatewayTransport.asDictionary (get entries key) with
            | Some value -> value
            | None -> null

        let nextPhase =
            ModelPhases.can_retry_failed (if isNull entry then null else box entry) (get job "model_phase")
        let authorizedMissing =
            not (isNull entry) && get entry "status" = box "retry_authorized_missing"
        let mutable fresh = false

        if not (isNull entry)
           && (get entry "status" = box "rejected" || nextPhase || authorizedMissing) then
            if not authorizedMissing then
                let previousJob = GatewayTransport.asDictionary (get entry "job") |> Option.get
                release previousJob entry
                if get entry "released" <> box true then
                    raise (TransportUnresolved("previous attempt release is unresolved"))
            let previous = entry
            let original = Dictionary<string, obj>(StringComparer.Ordinal)
            for KeyValue(name, value) in job do original.[name] <- value
            original.["attempt_id"] <- box (Guid.NewGuid().ToString())
            let previousAttempts =
                match GatewayTransport.asList (get previous "previous_attempts") with
                | Some values -> values
                | None -> []
            let previousJob = GatewayTransport.asDictionary (get previous "job") |> Option.get
            let historyItem =
                dict [
                    "job_id", get previousJob "job_id"
                    "attempt_id", get previousJob "attempt_id"
                    "selected_node", get previousJob "selected_node"
                    "status", get previous "status"
                    "model_phase", get previousJob "model_phase"
                    "validation_error", get previous "validation_error"
                    "reconciliation", get previous "reconciliation"
                ]
            entry <-
                dict [
                    "job", box original
                    "status", box "submitted"
                    "previous_attempts", box (previousAttempts @ [ box historyItem ])
                ]
            entries.[key] <- box entry
            save state
            fresh <- true
        else
            fresh <- isNull entry

        if isNull entry then
            let original = Dictionary<string, obj>(StringComparer.Ordinal)
            for KeyValue(name, value) in job do original.[name] <- value
            original.["attempt_id"] <- box (Guid.NewGuid().ToString())
            entry <- dict [ "job", box original; "status", box "submitted" ]
            entries.[key] <- box entry
            save state

        let original = GatewayTransport.asDictionary (get entry "job") |> Option.get
        for KeyValue(name, value) in original do job.[name] <- value

        if get entry "released" = box true && get entry "status" = box "unknown" then
            raise (TransportUnresolved("attempt requires reconciliation"))

        if not (isNull (get entry "response")) then
            release original entry
            get entry "response"
        elif get entry "status" = box "failed" then
            raise (TransportUnresolved("attempt requires reconciliation"))
        else
            let mutable status: obj = null
            if fresh then
                try
                    status <-
                        request (string (get original "selected_node"))
                            (box (dict [ "operation", box "execute"; "job", box original ]))
                            (get original "selected_device_id")
                with
                | TransportUnresolved _ -> ()

            let deadline = clock() + timeout
            let mutable finished = false
            let mutable response: obj = null
            while not finished do
                if isNull status then
                    status <-
                        request (string (get original "selected_node"))
                            (box (dict [
                                "operation", box "status"
                                "job_id", get original "job_id"
                                "attempt_id", get original "attempt_id"
                            ]))
                            (get original "selected_device_id")

                match GatewayTransport.asDictionary status with
                | None -> raise (TransportUnresolved("attempt is not known by the node"))
                | Some statusDictionary ->
                    if [ "job_id"; "attempt_id"; "selected_node"; "target_language" ]
                       |> List.exists (fun name -> get statusDictionary name <> get original name) then
                        raise (TransportUnresolved("status identity mismatch"))

                    let workerState = get statusDictionary "status"
                    if workerState = box "completed" || workerState = box "failed" || workerState = box "unknown" then
                        response <- consumeTerminal original entry statusDictionary
                        finished <- true
                    elif workerState <> box "running" || clock() >= deadline then
                        raise (TransportUnresolved("attempt is unresolved"))
                    else
                        sleep interval
                        status <- null
            response

    member this.Call(job: IDictionary<string, obj>) = this.Invoke(job)
