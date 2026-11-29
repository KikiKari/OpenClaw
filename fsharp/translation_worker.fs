// abstraction-provenance: {"artifact_sha256": "ce1ce01fc113cac7fd2f9cb4b0814e555b29094ad885d04b7d690fe63bd623f1", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "fsharp"}
// translation_worker.py — portiert nach fsharp
// Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace TranslationWorker

open System
open System.IO
open System.Net
open System.Text
open System.Text.Json
open System.Text.Json.Serialization
open System.Collections.Generic
open System.Diagnostics
open System.Threading.Tasks

module Constants =
    let API_URL = "https://openrouter.ai/api/v1/chat/completions"
    let MODELS = [|
        "qwen/qwen3-coder"; "deepseek/deepseek-chat-v3.1"; "z-ai/glm-4.6"
        "mistralai/codestral-2508"; "qwen/qwen-2.5-coder-32b-instruct"
    |]
    let ATTEMPTS = 3
    let MODEL_TIMEOUT = 240
    let MAX_REQUEST_BYTES = 1024 * 1024 // 1MB
    let MAX_RESPONSE_BYTES = 1024 * 1024 // 1MB

module ReconstructedTransport =
    let IDENTITY = [| "job_id"; "source_name"; "source_language"; "target_description" |]
    let INPUTS = [| "system_prompt"; "source_text" |]

type TranslationFailure(category: string) =
    inherit Exception(category)
    member val Category = category with get

type ModelSettings = {
    [<JsonPropertyName("models")>]
    Models: string array option
    [<JsonPropertyName("attempts")>]
    Attempts: int option
    [<JsonPropertyName("timeout_seconds")>]
    TimeoutSeconds: int option
}

type Job = {
    [<JsonPropertyName("job_id")>]
    JobId: string
    [<JsonPropertyName("source_name")>]
    SourceName: string
    [<JsonPropertyName("source_language")>]
    SourceLanguage: string
    [<JsonPropertyName("target_description")>]
    TargetDescription: string
    [<JsonPropertyName("selected_node")>]
    SelectedNode: string
    [<JsonPropertyName("markup_hint")>]
    MarkupHint: string option
    [<JsonPropertyName("system_prompt")>]
    SystemPrompt: string
    [<JsonPropertyName("source_text")>]
    SourceText: string
    [<JsonPropertyName("model_settings")>]
    ModelSettings: ModelSettings option
}

type Response = {
    [<JsonPropertyName("job_id")>]
    JobId: string
    [<JsonPropertyName("source_name")>]
    SourceName: string
    [<JsonPropertyName("source_language")>]
    SourceLanguage: string
    [<JsonPropertyName("target_description")>]
    TargetDescription: string
    [<JsonPropertyName("status")>]
    Status: string
    [<JsonPropertyName("code")>]
    Code: string option
    [<JsonPropertyName("reason")>]
    Reason: string option
    [<JsonPropertyName("diagnostic_contract")>]
    DiagnosticContract: string
}

module ModelProvider =
    let resolveModel (model: string) (api_key: string) =
        // Simplified implementation - would need to be expanded based on actual logic
        let url = Constants.API_URL
        let provider_model = model
        let credential = api_key
        let provider = if model.Contains("openai") then "openai" elif model.Contains("openrouter") then "openrouter" else "unknown"
        (url, provider_model, credential, provider)

module TranslationWorker =
    let validateJob (job: Job) =
        if String.IsNullOrWhiteSpace(job.JobId) ||
           String.IsNullOrWhiteSpace(job.SourceName) ||
           String.IsNullOrWhiteSpace(job.SourceLanguage) ||
           String.IsNullOrWhiteSpace(job.TargetDescription) ||
           String.IsNullOrWhiteSpace(job.SelectedNode) ||
           String.IsNullOrWhiteSpace(job.SystemPrompt) ||
           String.IsNullOrWhiteSpace(job.SourceText) then
            raise (TranslationFailure("worker_invalid_job"))

    let buildPrompt (job: Job) =
        let mutable prompt = $"Portiere die folgende Datei {job.SourceName} von {job.SourceLanguage} nach {job.TargetDescription}.\n"
        match job.MarkupHint with
        | Some hint when not (String.IsNullOrWhiteSpace(hint)) -> prompt <- prompt + hint + "\n"
        | _ -> ()
        prompt <- prompt + $"\n----- Beginn {job.SourceName} -----\n{job.SourceText}\n----- Ende {job.SourceName} -----"
        prompt

    let translate (job: Job) (node: string) (api_key: string) =
        validateJob job
        
        if job.SelectedNode <> node then
            raise (TranslationFailure("worker_node_mismatch"))
            
        let prompt = buildPrompt job
        
        let models, attempts, model_timeout = 
            match job.ModelSettings with
            | None ->
                let overrideModel = Environment.GetEnvironmentVariable("ABSTRACTIONS_MODELL")
                if not (String.IsNullOrEmpty(overrideModel)) then
                    ([|overrideModel|], Constants.ATTEMPTS, Constants.MODEL_TIMEOUT)
                else
                    (Constants.MODELS, Constants.ATTEMPTS, Constants.MODEL_TIMEOUT)
            | Some settings ->
                let models = defaultArg settings.Models Constants.MODELS
                let attempts = defaultArg settings.Attempts Constants.ATTEMPTS
                let timeout = defaultArg settings.TimeoutSeconds Constants.MODEL_TIMEOUT
                (models, attempts, timeout)
        
        let failures = HashSet<string>()
        
        for model in models do
            let url, provider_model, credential, provider = ModelProvider.resolveModel model api_key
            
            if (provider = "openai" || provider = "openrouter") && String.IsNullOrEmpty(credential) then
                failures.Add("provider_authentication") |> ignore
            else
                for attempt in 1..attempts do
                    try
                        let payload = {| 
                            model = provider_model
                            messages = [|
                                {| role = "system"; content = job.SystemPrompt |}
                                {| role = "user"; content = prompt |}
                            |]
                            temperature = 0.1
                            max_tokens = 8000
                        |}
                        
                        let jsonPayload = JsonSerializer.Serialize(payload)
                        let bytes = Encoding.UTF8.GetBytes(jsonPayload)
                        
                        let request = WebRequest.Create(url) :?> HttpWebRequest
                        request.Method <- "POST"
                        request.ContentType <- "application/json"
                        request.Timeout <- model_timeout * 1000
                        
                        if not (String.IsNullOrEmpty(credential)) && (provider = "openai" || provider = "openrouter") then
                            request.Headers.Add("Authorization", "Bearer " + credential)
                            
                        if provider = "openrouter" then
                            request.Headers.Add("HTTP-Referer", "https://github.com/KikiKari/Projects")
                            request.Headers.Add("X-Title", "Abstractions Manager")
                        
                        use stream = request.GetRequestStream()
                        stream.Write(bytes, 0, bytes.Length)
                        
                        use response = request.GetResponse()
                        use reader = new StreamReader(response.GetResponseStream())
                        let raw = reader.ReadToEnd()
                        
                        if raw.Length > Constants.MAX_RESPONSE_BYTES then
                            raise (TranslationFailure("provider_response_too_large"))
                            
                        let document = JsonDocument.Parse(raw)
                        let choices = document.RootElement.GetProperty("choices")
                        let choice = choices.[0]
                        let code = choice.GetProperty("message").GetProperty("content").GetString()
                        let finish = choice.GetProperty("finish_reason").GetString()
                        
                        if finish <> "stop" then
                            raise (TranslationFailure("provider_incomplete_finish"))
                            
                        if String.IsNullOrWhiteSpace(code) then
                            raise (TranslationFailure("provider_empty_content"))
                            
                        let result = {
                            JobId = job.JobId
                            SourceName = job.SourceName
                            SourceLanguage = job.SourceLanguage
                            TargetDescription = job.TargetDescription
                            Status = "ok"
                            Code = Some code
                            Reason = None
                            DiagnosticContract = "provider-errors-v2"
                        }
                        result
                    with
                    | :? WebException as ex ->
                        match ex.Response with
                        | null -> failures.Add("provider_transport") |> ignore
                        | response ->
                            let status = (response :?> HttpWebResponse).StatusCode
                            let message = 
                                try
                                    use reader = new StreamReader(response.GetResponseStream())
                                    reader.ReadToEnd().ToLowerInvariant()
                                with _ -> ""
                                
                            if message.Contains("usage limit exceeded") then
                                failures.Add("provider_usage_limit") |> ignore
                                
                            let errorType = 
                                match int status with
                                | 400 -> "provider_invalid_request"
                                | 401 -> "provider_authentication"
                                | 402 -> "provider_billing"
                                | 403 -> "provider_permission"
                                | 404 -> "provider_model_unavailable"
                                | 429 -> "provider_rate_limit"
                                | code when code >= 500 -> "provider_server_error"
                                | _ -> "provider_http_error"
                                
                            failures.Add(errorType) |> ignore
                    | :? TimeoutException ->
                        failures.Add("provider_timeout") |> ignore
                    | :? TranslationFailure as tf ->
                        failures.Add(tf.Category) |> ignore
                    | _ ->
                        failures.Add("provider_invalid_response") |> ignore
        
        // Deterministic precedence
        let precedence = [|
            "provider_usage_limit"; "provider_billing"; "provider_authentication"; "provider_permission"; "provider_rate_limit"
            "provider_invalid_request"; "provider_model_unavailable"; "provider_server_error"
            "provider_timeout"; "provider_transport"; "provider_response_too_larg"; "provider_invalid_json"
            "provider_missing_fields"; "provider_incomplete_finish"; "provider_empty_content"
            "provider_invalid_response"; "provider_http_error"
        |]
        
        let finalError = 
            precedence
            |> Seq.find (fun name -> failures.Contains(name))
            |> function Some name -> name | None -> "worker_failed"
            
        raise (TranslationFailure(finalError))

    let loadProviderEnvironment (path: string option) =
        let path = 
            match path with
            | Some p -> p
            | None ->
                let stateDir = Environment.GetEnvironmentVariable("OPENCLAW_STATE_DIR")
                if not (String.IsNullOrEmpty(stateDir)) then
                    Path.Combine(stateDir, ".env")
                else
                    Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".openclaw", ".env")
        
        if File.Exists(path) then
            try
                let lines = File.ReadAllLines(path)
                let allowed = Set.ofList ["OPENROUTER_API_KEY"; "OPENAI_API_KEY"; "OLLAMA_API_KEY";
                                         "ABSTRACTIONS_LOCAL_PROVIDER"; "ABSTRACTIONS_LOCAL_API_BASE"]
                
                for line in lines do
                    if not (line.TrimStart().StartsWith("#")) && line.Contains("=") then
                        let parts = line.Split([|'='|], 2)
                        if parts.Length = 2 then
                            let key = parts.[0].Trim()
                            let value = parts.[1].Trim()
                            if allowed.Contains(key) && not (String.IsNullOrEmpty(value)) then
                                Environment.SetEnvironmentVariable(key, value, EnvironmentVariableTarget.Process)
            with _ -> ()

    let main argv =
        try
            let node = 
                match Array.tryFindIndex (fun x -> x = "--node") argv with
                | Some i when i + 1 < argv.Length -> argv.[i + 1]
                | _ -> failwith "Missing --node argument"
            
            if node = "node5" && Environment.OSVersion.Platform = PlatformID.Win32NT then
                let localAppData = Environment.GetEnvironmentVariable("LOCALAPPDATA")
                if not (String.IsNullOrEmpty(localAppData)) then
                    let envPath = Path.Combine(localAppData, "OpenClawNode5Abstractions", ".env")
                    loadProviderEnvironment (Some envPath)
                else
                    loadProviderEnvironment None
            else
                loadProviderEnvironment None
            
            use stdin = Console.OpenStandardInput()
            let buffer = Array.zeroCreate<byte> (Constants.MAX_REQUEST_BYTES + 1)
            let bytesRead = stdin.Read(buffer, 0, buffer.Length)
            
            if bytesRead > Constants.MAX_REQUEST_BYTES then
                failwith "request exceeds limit"
                
            let json = Encoding.UTF8.GetString(buffer, 0, bytesRead)
            let job = JsonSerializer.Deserialize<Job>(json)
            let apiKey = defaultArg (Environment.GetEnvironmentVariable("OPENROUTER_API_KEY")) ""
            
            let response = translate job node apiKey
            let jsonResponse = JsonSerializer.Serialize(response) + "\n"
            let responseBytes = Encoding.UTF8.GetBytes(jsonResponse)
            
            if responseBytes.Length > Constants.MAX_RESPONSE_BYTES then
                failwith "response exceeds limit"
                
            Console.OpenStandardOutput().Write(responseBytes, 0, responseBytes.Length)
            0
        with
        | :? TranslationFailure as tf ->
            let errorResponse = {
                JobId = ""
                SourceName = ""
                SourceLanguage = ""
                TargetDescription = ""
                Status = "error"
                Code = None
                Reason = Some tf.Category
                DiagnosticContract = "provider-errors-v2"
            }
            Console.WriteLine(JsonSerializer.Serialize(errorResponse))
            1
        | _ ->
            let errorResponse = {
                JobId = ""
                SourceName = ""
                SourceLanguage = ""
                TargetDescription = ""
                Status = "error"
                Code = None
                Reason = Some "worker_input_or_system"
                DiagnosticContract = "provider-errors-v2"
            }
            Console.WriteLine(JsonSerializer.Serialize(errorResponse))
            1

[<EntryPoint>]
let entryPoint argv =
    TranslationWorker.main argv
