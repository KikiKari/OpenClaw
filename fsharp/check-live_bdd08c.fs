// abstraction-provenance: {"artifact_sha256": "f954f562f23dff40a6baa1c836fda754f124ff30f8fb6d85a141ed38330adb90", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "fsharp"}
// check-live.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// LEGACY PROTOTYPE: retained for history only.
// Use tiktok-monitor/tiktok_dispatch.py for operational checks.

open System
open FSharp.Data
open FSharp.Data.Http

type TikTokResponse = JsonProvider<"""{"isLive": false, "roomId": "", "viewerCount": 0}""">

let username = 
    match Array.length fsi.CommandLineArgs with
    | n when n > 1 -> fsi.CommandLineArgs.[1]
    | _ -> "example_creator"

let apiUrl = sprintf "https://www.tiktok.com/api/live/detail/?aid=1988&roomID=%s" username

let checkLiveStatus () =
    async {
        try
            let! response = Http.AsyncRequestString(apiUrl)
            let state = TikTokResponse.Parse(response)
            
            if state.IsLive then
                printfn $"✅ @{username} IST LIVE!"
                printfn $"Stream ID: {state.RoomId}"
                printfn $"Zuschauer: {if state.ViewerCount.HasValue then string state.ViewerCount.Value else "unbekannt"}"
                printfn $"Startzeit: {DateTime.Now.ToString("dd.MM.yyyy HH:mm:ss")}"
            else
                printfn $"❌ @{username} ist NICHT live."
                
            exit 0
        with
        | ex -> 
            eprintfn $"Fehler beim Prüfen des Status: {ex.Message}"
            exit 1
    }

checkLiveStatus () |> Async.RunSynchronously
