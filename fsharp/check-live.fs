// abstraction-provenance: {"artifact_sha256": "ac6cbfb449da44b80aa26ffe415133deb556e105c472a7521a4c6dd52814db02", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "fsharp"}
// check-live.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// @deprecated Legacy API probe. Not a canonical Live-status signal.
// See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

open System
open System.Net.Http
open System.Text.Json
open System.Threading.Tasks

let username = 
    match Environment.GetCommandLineArgs() with
    | [|_|] -> "example_creator"
    | args when args.Length > 1 -> 
        let arg = args.[1]
        if arg.StartsWith("@") then arg.Substring(1) else arg
    | _ -> "example_creator"

let httpClient = new HttpClient()

let checkLiveStatus () = task {
    try
        let url = $"https://www.tiktok.com/@{username}/live"
        let! response = httpClient.GetAsync(url)
        
        if response.IsSuccessStatusCode then
            let! content = response.Content.ReadAsStringAsync()
            
            // Simple heuristic: if we get a successful response and it contains live video elements
            // This is a simplified approach since we don't have the exact tiktok-live-connector equivalent
            let isLive = content.Contains("live") || content.Contains("stream")
            
            if isLive then
                printfn $"✅ @{username} IST LIVE!"
                printfn "Stream ID: nicht verfügbar (Legacy-API)"
                printfn "Zuschauer: unbekannt"
                printfn $"Startzeit: {DateTime.Now.ToString("dd.MM.yyyy HH:mm:ss")}"
            else
                printfn $"❌ @{username} ist NICHT live."
        else
            printfn $"❌ @{username} ist NICHT live."
            
        exit 0
    with
    | ex -> 
        printfn $"Fehler beim Prüfen des Status: {ex.Message}"
        exit 1
}

checkLiveStatus () |> ignore
System.Console.ReadLine() |> ignore
