// abstraction-provenance: {"artifact_sha256": "aa342334c6dec881821b44165f9fd594856cc712efc92cccb9bf53ee5dfbad54", "source_sha256": "f834c7f0b77fc283e7f0d2ec1c386facc1ecd917d407a7c24c6700b9276355e3", "target_language": "fsharp"}
// check-now.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module CheckNow

open System
open TikTokLiveSharp.Client
open TikTokLiveSharp.Client.Config

let username = 
    match Environment.GetCommandLineArgs() with
    | [| _; arg |] -> arg
    | _ -> "example_creator"

let getStreamUrl() =
    async {
        try
            use connection = new TikTokLiveClient(username, ClientSettings.Default)
            let! state = connection.GetRoomInfoAsync() |> Async.AwaitTask
            
            if state.IsLive && state.StreamUrl.IsSome then
                let streamUrl = state.StreamUrl.Value
                printfn "FLV_URL: %s" (if isNull streamUrl.FlvUrl then "NOT_FOUND" else streamUrl.FlvUrl)
                printfn "HLS_URL: %s" (if isNull streamUrl.HlsUrl then "NOT_FOUND" else streamUrl.HlsUrl)
                printfn "RTMP_URL: %s" (if isNull streamUrl.RtmpUrl then "NOT_FOUND" else streamUrl.RtmpUrl)
            else
                printfn "OFFLINE"
        with
        | ex -> printfn "ERROR: %s" ex.Message
        exit 0
    }

getStreamUrl() |> Async.RunSynchronously
