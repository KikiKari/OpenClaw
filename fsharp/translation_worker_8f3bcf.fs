// abstraction-provenance: {"artifact_sha256": "0f1feffa9608b43f19129f6b4654d6008fec6be5f70704828b626eda0abae085", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "fsharp"}
// translation_worker.py — portiert nach fsharp
// Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module TranslationWorker

open System
open System.IO
open System.Net
open System.Text
open System.Text.Json
open ReconstructedTransport

let API_URL = "https://openrouter.ai/api/v1/chat/completions"

let MODELS = [|
    "qwen/qwen3-coder"; "deepseek/deepseek-chat-v3.1"; "z-ai/glm-4.6"
    "mistralai/codestral-2508"; "qwen/qwen-2.5-coder-32b-instruct"
|]

let ATTEMPTS = 3
let MODEL_TIMEOUT = 240

type ModelSettings = {
    Models: string array
    Attempts: int
    TimeoutSeconds: int
}

type Job = {
    SourceName: string
    SourceLanguage: string
    TargetDescription: string
    SourceText: string
    SelectedNode: string
    SystemPrompt: string
    MarkupHint: string option
    ModelSettings: ModelSettings option
}

type Response = {
    Status: string
    Code: string
}

let validateJob (job: Job) =
    if String.IsNullOrWhiteSpace(job.SourceName) ||
       String.IsNullOrWhiteSpace(job.SourceLanguage) ||
       String.IsNullOrWhiteSpace(job.TargetDescription) ||
       String.IsNullOrWhiteSpace(job.SourceText) ||
       String.IsNullOrWhiteSpace(job.SelectedNode) ||
       String.IsNullOrWhiteSpace(job.SystemPrompt) then
        failwith "invalid job"
    
    match job.MarkupHint with
    | Some hint when not (hint |> String.IsNullOrEmpty) -> ()
    | _ -> ()

let translate (job: Job) (node: string) (apiKey: string) =
    validateJob job
    
    if job.SelectedNode <> node then
        failwith "job does not match configured node"
    
    if String.IsNullOrWhiteSpace apiKey then
        failwith "OPENROUTER_API_KEY is missing"
    
    let hint = defaultArg job.MarkupHint ""
    
    let prompt = 
        sprintf "Portiere die folgende Datei %s von %s nach %s.\n%s\n\n----- Beginn %s -----\n%s\n----- Ende %s -----" 
            job.SourceName job.SourceLanguage job.TargetDescription 
            (if hint <> "" then hint + "\n" else "") 
            job.SourceName job.SourceText job.SourceName
    
    let models, attempts, modelTimeout = 
        match job.ModelSettings with
        | None ->
            let overrideModel = Environment.GetEnvironmentVariable("ABSTRACTIONS_MODELL")
            (if String.IsNullOrEmpty(overrideModel) then MODELS else [|overrideModel|]), ATTEMPTS, MODEL_TIMEOUT
        | Some settings ->
            if settings.Models.Length = 0 || settings.Models.Length > 10 ||
               settings.Models |> Array.exists (fun m -> String.IsNullOrWhiteSpace m) ||
               settings.Attempts < 1 || settings.Attempts > 3 ||
               settings.TimeoutSeconds < 1 || settings.TimeoutSeconds > MODEL_TIMEOUT then
                failwith "invalid model settings"
            settings.Models, settings.Attempts, settings.TimeoutSeconds
    
    let mutable lastException = None
    
    for model in models do
        for attempt in 1..attempts do
            let payload = {| 
                model = model
                messages = [|
                    {| role = "system"; content = job.SystemPrompt |}
                    {| role = "user"; content = prompt |}
                |]
                temperature = 0.1
                max_tokens = 8000
            |}
            
            let jsonPayload = JsonSerializer.Serialize(payload)
            let request = WebRequest.Create(API_URL) :?> HttpWebRequest
            request.Method <- "POST"
            request.ContentType <- "application/json"
            request.Headers.Add("Authorization", "Bearer " + apiKey.Trim())
            request.Headers.Add("HTTP-Referer", "https://github.com/KikiKari/Projects")
            request.Headers.Add("X-Title", "Abstractions Manager")
            request.Timeout <- modelTimeout * 1000
            
            try
                use streamWriter = new StreamWriter(request.GetRequestStream(), Encoding.UTF8)
                streamWriter.Write(jsonPayload)
                
                use response = request.GetResponse() :?> HttpWebResponse
                use streamReader = new StreamReader(response.GetResponseStream(), Encoding.UTF8)
                let raw = streamReader.ReadToEnd()
                
                if raw.Length > MAX_RESPONSE_BYTES then
                    failwith "model response exceeds limit"
                
                let doc = JsonDocument.Parse(raw)
                let choices = doc.RootElement.GetProperty("choices").EnumerateArray() |> Seq.toArray
                let choice = choices.[0]
                let code = choice.GetProperty("message").GetProperty("content").GetString()
                let finishReason = choice.GetProperty("finish_reason").GetString()
                
                if finishReason <> "stop" || String.IsNullOrWhiteSpace code then
                    failwith "model response incomplete"
                
                { Status = "ok"; Code = code }
                |> Some
                |> ignore // Return successful result
                
            with
            | :? WebException as ex ->
                lastException <- Some ex
                match ex.Response with
                | :? HttpWebResponse as httpResponse ->
                    let statusCode = int httpResponse.StatusCode
                    httpResponse.Close()
                    if statusCode = 400 || statusCode = 401 || statusCode = 402 || statusCode = 404 then
                        () // Break inner loop
                | _ -> ()
                System.Threading.Thread.Sleep(min (pown 2 attempt) 20 * 1000)
            | ex ->
                lastException <- Some ex
                System.Threading.Thread.Sleep(min (pown 2 attempt) 20 * 1000)
    
    match lastException with
    | Some ex -> failwith "no model returned a complete response"
    | None -> failwith "no model returned a complete response"

let main (argv: string[]) =
    try
        let node = 
            match argv with
            | [| "--node"; n |] -> n
            | _ -> failwith "missing --node argument"
        
        use stdin = Console.OpenStandardInput()
        let buffer = Array.zeroCreate<byte> (MAX_REQUEST_BYTES + 1)
        let bytesRead = stdin.Read(buffer, 0, MAX_REQUEST_BYTES + 1)
        
        if bytesRead > MAX_REQUEST_BYTES then
            failwith "request exceeds limit"
        
        let json = Encoding.UTF8.GetString(buffer, 0, bytesRead)
        let job = JsonSerializer.Deserialize<Job>(json)
        let apiKey = defaultArg (Environment.GetEnvironmentVariable("OPENROUTER_API_KEY")) ""
        
        let response = translate job node apiKey
        let responseJson = JsonSerializer.Serialize(response, JsonSerializerOptions(Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping))
        let responseBytes = Encoding.UTF8.GetBytes(responseJson + "\n")
        
        if responseBytes.Length > MAX_RESPONSE_BYTES then
            failwith "response exceeds limit"
        
        Console.OpenStandardOutput().Write(responseBytes, 0, responseBytes.Length)
        0
        
    with
    | ex ->
        Console.Error.WriteLine("translation worker failed")
        1

[<EntryPoint>]
let entryPoint argv =
    main argv
