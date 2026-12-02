// abstraction-provenance: {"artifact_sha256": "32c9a1aa7bdd38e1c3c5ade36c9fb6c9d572fe67f5232a3a4cde49a3e423dbb6", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "fsharp"}
// check-now.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// @deprecated Legacy API probe. Not a canonical Live-status signal.
// See /home/openclaw/.workspace/TIKTOK-CURRENT.md.
open System
open FSharp.Data

type TikTokApi = JsonProvider<"https://www.tiktok.com/@example_creator"> // Placeholder - would need actual API endpoint

let username = 
    match Environment.GetCommandLineArgs() with
    | [|_; arg|] -> arg.Replace("@", "")
    | _ -> "example_creator"

let getStreamUrl() =
    async {
        try
            // Note: This is a simplified representation as there's no direct F# equivalent to tiktok-live-connector
            // In practice, you'd need to implement the HTTP requests and parsing manually or use a .NET library
            let! state = TikTokApi.AsyncLoad(sprintf "https://www.tiktok.com/@%s" username)
            
            match state with
            | state when state?isLive = true && state?streamUrl <> null ->
                printfn "FLV_URL: %s" (if state?streamUrl?flv_url <> null then string state?streamUrl?flv_url else "NOT_FOUND")
                printfn "HLS_URL: %s" (if state?streamUrl?hls_url <> null then string state?streamUrl?hls_url else "NOT_FOUND")
                printfn "RTMP_URL: %s" (if state?streamUrl?rtmp_url <> null then string state?streamUrl?rtmp_url else "NOT_FOUND")
            | _ ->
                printfn "OFFLINE"
        with
        | e -> printfn "ERROR: %s" e.Message
        
        exit 0
    }

Async.RunSynchronously(getStreamUrl())
