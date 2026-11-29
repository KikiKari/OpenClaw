// abstraction-provenance: {"artifact_sha256": "441fd63527fee448e44bac694eeecd422fa45c04bd6133afac25ac0331914e57", "source_sha256": "9411ee01f75190a7b3bf9f276fc6bb624d2c943629885c1ddfc9f71a0039070e", "target_language": "fsharp"}
// gemini-ask.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:scripts/gemini-ask.js
// auch in: OpenClaw@gateway2:scripts/gemini-ask.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

namespace GeminiAsk

open System
open System.IO
open System.Net.Http
open System.Text
open System.Text.Json
open System.Threading.Tasks

module Program =
    let DEFAULT_MODEL = 
        match Environment.GetEnvironmentVariable("GEMINI_MODEL") with
        | null | "" -> "gemini-pro"
        | model -> model

    type GenerationConfig = {
        maxOutputTokens: int
        temperature: float
        topP: float
    }

    type ContentPart = {
        text: string
    }

    type Content = {
        role: string
        parts: ContentPart array
    }

    type GenerateContentRequest = {
        contents: Content array
        generationConfig: GenerationConfig
    }

    type Candidate = {
        content: Content
    }

    type GenerateContentResponse = {
        candidates: Candidate array
    }

    type ChatMessage = {
        role: string
        parts: ContentPart array
    }

    type ChatRequest = {
        generationConfig: GenerationConfig
        history: ChatMessage array
    }

    type ChatResponse = {
        candidates: Candidate array
    }

    let parseArgs (args: string array) =
        let mutable modelName = DEFAULT_MODEL
        let mutable systemPrompt = ""
        let mutable prompt = ""
        let mutable filePath = ""
        let mutable remainingArgs = args |> List.ofArray

        // Process --model/-m flag
        let modelFlagIndex = remainingArgs |> List.tryFindIndex (fun a -> a = "--model" || a = "-m")
        match modelFlagIndex with
        | Some index when index + 1 < remainingArgs.Length ->
            modelName <- remainingArgs.[index + 1]
            remainingArgs <- remainingArgs |> List.removeAt (index + 1) |> List.removeAt index
        | _ -> ()

        // Process --system/-s flag
        let systemFlagIndex = remainingArgs |> List.tryFindIndex (fun a -> a = "--system" || a = "-s")
        match systemFlagIndex with
        | Some index when index + 1 < remainingArgs.Length ->
            systemPrompt <- remainingArgs.[index + 1]
            remainingArgs <- remainingArgs |> List.removeAt (index + 1) |> List.removeAt index
        | _ -> ()

        // Process --file/-f flag
        let fileFlagIndex = remainingArgs |> List.tryFindIndex (fun a -> a = "--file" || a = "-f")
        match fileFlagIndex with
        | Some index when index + 1 < remainingArgs.Length ->
            filePath <- remainingArgs.[index + 1]
            remainingArgs <- remainingArgs |> List.removeAt (index + 1) |> List.removeAt index
        | _ -> ()

        if filePath <> "" then
            prompt <- File.ReadAllText(filePath)
        elif remainingArgs.Length > 0 then
            prompt <- String.Join(" ", remainingArgs)
        
        (modelName, systemPrompt, prompt)

    let readStdin () =
        async {
            use reader = new StreamReader(Console.OpenStandardInput())
            return! reader.ReadToEndAsync() |> Async.AwaitTask
        }

    let generateContent (apiKey: string) (modelName: string) (prompt: string) (generationConfig: GenerationConfig) =
        async {
            use client = new HttpClient()
            let url = $"https://generativelanguage.googleapis.com/v1beta/models/{modelName}:generateContent?key={apiKey}"
            
            let request = {
                contents = [| { role = "user"; parts = [| { text = prompt } |] } |]
                generationConfig = generationConfig
            }
            
            let json = JsonSerializer.Serialize(request)
            let content = new StringContent(json, Encoding.UTF8, "application/json")
            
            let! response = client.PostAsync(url, content) |> Async.AwaitTask
            let! responseText = response.Content.ReadAsStringAsync() |> Async.AwaitTask
            
            if response.IsSuccessStatusCode then
                let result = JsonSerializer.Deserialize<GenerateContentResponse>(responseText)
                return Ok (result.candidates.[0].content.parts.[0].text)
            else
                return Error responseText
        }

    let startChat (apiKey: string) (modelName: string) (systemPrompt: string) (prompt: string) (generationConfig: GenerationConfig) =
        async {
            use client = new HttpClient()
            let url = $"https://generativelanguage.googleapis.com/v1beta/models/{modelName}:generateContent?key={apiKey}"
            
            let history = [|
                { role = "user"; parts = [| { text = systemPrompt } |] }
                { role = "model"; parts = [| { text = "Understood. I will follow that instruction." } |] }
            |]
            
            let request = {
                contents = [| { role = "user"; parts = [| { text = prompt } |] } |]
                generationConfig = generationConfig
            }
            
            let json = JsonSerializer.Serialize(request)
            let content = new StringContent(json, Encoding.UTF8, "application/json")
            
            let! response = client.PostAsync(url, content) |> Async.AwaitTask
            let! responseText = response.Content.ReadAsStringAsync() |> Async.AwaitTask
            
            if response.IsSuccessStatusCode then
                let result = JsonSerializer.Deserialize<GenerateContentResponse>(responseText)
                return Ok (result.candidates.[0].content.parts.[0].text)
            else
                return Error responseText
        }

    [<EntryPoint>]
    let main argv =
        async {
            let apiKey = Environment.GetEnvironmentVariable("GEMINI_API_KEY")
            if String.IsNullOrEmpty(apiKey) then
                Console.Error.WriteLine("Error: GEMINI_API_KEY environment variable is required")
                return 1
            else
                let (modelName, systemPrompt, prompt) = parseArgs argv
                
                let promptToUse = 
                    if prompt.Trim() = "" && Console.IsInputRedirected then
                        readStdin() |> Async.RunSynchronously
                    else
                        prompt
                
                if promptToUse.Trim() = "" then
                    Console.Error.WriteLine("Error: No prompt provided")
                    Console.Error.WriteLine("Usage: gemini-ask \"your question\"")
                    Console.Error.WriteLine("       gemini-ask --model gemini-pro \"your question\"")
                    Console.Error.WriteLine("       echo \"your question\" | gemini-ask")
                    return 1
                else
                    let generationConfig = {
                        maxOutputTokens = 8192
                        temperature = 0.7
                        topP = 0.95
                    }
                    
                    let! result = 
                        if systemPrompt <> "" then
                            startChat apiKey modelName systemPrompt promptToUse generationConfig
                        else
                            generateContent apiKey modelName promptToUse generationConfig
                    
                    match result with
                    | Ok text -> 
                        Console.WriteLine(text)
                        return 0
                    | Error error -> 
                        Console.Error.WriteLine($"Error: {error}")
                        if error.Contains("API key") then
                            Console.Error.WriteLine("Make sure GEMINI_API_KEY is set correctly")
                        return 1
        } |> Async.RunSynchronously
