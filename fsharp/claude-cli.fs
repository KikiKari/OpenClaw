// abstraction-provenance: {"artifact_sha256": "44cbcee7c742c221462f5adce7df51876db7a94d9c531a19920f6f9c33e52a1e", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "fsharp"}
// claude-cli.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Net.Http
open System.Text
open System.Text.Json
open System.Threading.Tasks

// Environment variables
let MODEL = 
    match Environment.GetEnvironmentVariable("CLAUDE_MODEL") with
    | null | "" -> "claude-fable-5"
    | model -> model

let API_KEY = 
    match Environment.GetEnvironmentVariable("ANTHROPIC_API_KEY") with
    | null | "" -> ""
    | key -> key

// Types for JSON serialization
type Message = {
    role: string
    content: string
}

type Request = {
    model: string
    max_tokens: int
    messages: Message[]
}

type Content = {
    ``type``: string
    text: string
}

type Response = {
    content: Content[]
}

// Helper functions
let readStdin () =
    task {
        use reader = new StreamReader(Console.OpenStandardInput())
        return! reader.ReadToEndAsync()
    }

let readFile filePath =
    try
        File.ReadAllText(filePath)
    with
    | ex -> 
        eprintfn "Error reading file: %s" ex.Message
        ""

let parseArguments (args: string[]) =
    let rec parse acc = function
        | "--file" :: filePath :: rest | "-f" :: filePath :: rest ->
            Some (readFile filePath), rest
        | arg :: rest ->
            parse (arg :: acc) rest
        | [] ->
            None, List.rev acc
    
    parse [] (List.ofArray args)

let createRequest prompt =
    JsonSerializer.Serialize({
        model = MODEL
        max_tokens = 4096
        messages = [| { role = "user"; content = prompt } |]
    })

let extractResponseText (json: string) =
    try
        let response = JsonSerializer.Deserialize<Response>(json)
        response.content
        |> Array.filter (fun c -> c.``type`` = "text")
        |> Array.map (fun c -> c.text)
        |> String.concat "\n"
    with
    | _ -> ""

let sendRequest (client: HttpClient) (requestBody: string) =
    task {
        client.DefaultRequestHeaders.Clear()
        client.DefaultRequestHeaders.Add("x-api-key", API_KEY)
        client.DefaultRequestHeaders.Add("anthropic-version", "2023-06-01")
        
        let content = new StringContent(requestBody, Encoding.UTF8, "application/json")
        let! response = client.PostAsync("https://api.anthropic.com/v1/messages", content)
        let! responseBody = response.Content.ReadAsStringAsync()
        return responseBody
    }

[<EntryPoint>]
let main argv =
    // Check API key
    if API_KEY = "" then
        eprintfn "Error: ANTHROPIC_API_KEY environment variable is required"
        exit 1

    let filePrompt, remainingArgs = parseArguments argv
    let promptTask = 
        match filePrompt with
        | Some p -> Task.FromResult(p)
        | None when remainingArgs.Length > 0 -> Task.FromResult(String.concat " " remainingArgs)
        | None when Console.IsInputRedirected -> readStdin()
        | _ -> Task.FromResult("")

    let prompt = promptTask.Result

    if String.IsNullOrWhiteSpace(prompt) then
        eprintfn "Error: No prompt provided"
        eprintfn "Usage: claude-cli \"your question\""
        exit 1

    try
        use client = new HttpClient()
        let requestBody = createRequest prompt
        let responseTask = sendRequest client requestBody
        let responseJson = responseTask.Result
        let text = extractResponseText responseJson
        printfn "%s" text
        0
    with
    | ex ->
        eprintfn "Error: %s" ex.Message
        exit 1
