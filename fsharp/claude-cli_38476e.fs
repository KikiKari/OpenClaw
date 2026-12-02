// abstraction-provenance: {"artifact_sha256": "d5d4eeae0f684a12906a50266138c299491bb2666cc3721ff71024e7e69594cd", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "fsharp"}
// claude-cli.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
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
    | null | "" -> "claude-haiku-4-5"
    | model -> model

// Check API key
let API_KEY = 
    match Environment.GetEnvironmentVariable("ANTHROPIC_API_KEY") with
    | null | "" -> 
        Console.Error.WriteLine("Error: ANTHROPIC_API_KEY environment variable is required")
        exit 1
    | key -> key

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

let client = new HttpClient()

let createRequest prompt =
    let request = {
        model = MODEL
        max_tokens = 4096
        messages = [|{role = "user"; content = prompt}|]
    }
    JsonSerializer.Serialize(request)

let extractText (response: Response) =
    response.content
    |> Array.filter (fun c -> c.``type`` = "text")
    |> Array.map (fun c -> c.text)
    |> String.concat "\n"

let rec readStdin acc =
    async {
        let! line = Async.AwaitTask(Console.In.ReadLineAsync())
        match line with
        | null -> return acc
        | _ -> return! readStdin (acc + line + "\n")
    }

let parseArguments (args: string[]) =
    async {
        if (Array.contains "--file" args || Array.contains "-f" args) then
            let fileIndex = 
                args |> Array.findIndex (fun a -> a = "--file" || a = "-f")
            let filePath = 
                if fileIndex + 1 < args.Length then args.[fileIndex + 1]
                else 
                    Console.Error.WriteLine("Error: No file specified")
                    exit 1
            return File.ReadAllText(filePath)
        elif args.Length > 0 then
            return String.concat " " args
        elif not Console.IsInputRedirected then
            // Read from stdin
            return! readStdin ""
        else
            return ""
    }

[<EntryPoint>]
let main argv =
    let promptTask = parseArguments argv |> Async.StartAsTask
    let prompt = promptTask.Result
    
    if String.IsNullOrWhiteSpace(prompt) then
        Console.Error.WriteLine("Error: No prompt provided")
        Console.Error.WriteLine("Usage: claude-cli \"your question\"")
        exit 1
    
    try
        let requestJson = createRequest prompt
        let content = new StringContent(requestJson, Encoding.UTF8, "application/json")
        content.Headers.Add("x-api-key", API_KEY)
        content.Headers.Add("anthropic-version", "2023-06-01")
        
        let! response = client.PostAsync("https://api.anthropic.com/v1/messages", content)
        let! responseContent = response.Content.ReadAsStringAsync()
        
        if response.IsSuccessStatusCode then
            let responseObj = JsonSerializer.Deserialize<Response>(responseContent)
            let text = extractText responseObj
            Console.WriteLine(text)
        else
            Console.Error.WriteLine($"Error: {responseContent}")
            exit 1
    with
    | ex ->
        Console.Error.WriteLine($"Error: {ex.Message}")
        exit 1
