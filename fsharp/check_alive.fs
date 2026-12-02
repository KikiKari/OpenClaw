// abstraction-provenance: {"artifact_sha256": "240dae6f9bdde8f24fa04b72874e4cb086c7508afbd07e0ae0968050cdb11135", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "fsharp"}
// check_alive.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module CheckAlive

open System
open System.Net
open System.Text.Json
open System.Text.Json.Nodes

// ---------------------------------------------------------------------------
// Constants — match tt_live.py's values, intentionally duplicated to keep
// this tool standalone. If tt_live.py's constants change, mirror them here.
// ---------------------------------------------------------------------------

let REQUEST_TIMEOUT_SEC = 15
let TT_AID = "1988" // TikTok webcast app id

let USER_AGENT =
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// UTC ISO 8601 with trailing Z, second precision.
let nowIso () =
    DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")

/// GET a URL via .NET HttpClient. Returns (status, body_bytes).
/// Returns (0, [||]) on URL/network/timeout errors.
let httpGet (url: string) =
    use client = new WebClient()
    client.Headers.Add("User-Agent", USER_AGENT)
    client.Headers.Add("Accept", "text/html,application/json,*/*")
    client.Headers.Add("Accept-Language", "en-US,en;q=0.9")
    client.Headers.Add("Referer", "https://www.tiktok.com/")
    
    try
        let body = client.DownloadData(url)
        (200, body)
    with
    | :? WebException as ex ->
        let statusCode = 
            match ex.Response with
            | :? HttpWebResponse as response -> int response.StatusCode
            | _ -> 0
        let body = 
            try
                use stream = ex.Response.GetResponseStream()
                use reader = new System.IO.BinaryReader(stream)
                reader.ReadBytes(1024 * 1024) // Read up to 1MB
            with _ -> [||]
        (statusCode, body)
    | _ -> (0, [||])

/// Call webcast/room/check_alive for a single room_id.
///
/// Endpoint:
///   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
///
/// Response shape:
///   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
///
/// Returns:
///   true   if data[0].alive is truthy
///   false  if data[0] exists and alive is falsy
///   null   on any failure (non-200, JSON decode error, empty data array)
let checkAlive (roomId: string) =
    let url = $"https://webcast.tiktok.com/webcast/room/check_alive/?aid={TT_AID}&room_ids={roomId}"
    let (status, body) = httpGet url
    
    if status <> 200 || body.Length = 0 then
        None
    else
        try
            let json = Text.Encoding.UTF8.GetString(body)
            let doc = JsonDocument.Parse(json)
            let data = doc.RootElement.GetProperty("data")
            
            if data.GetArrayLength() > 0 then
                let first = data.[0]
                let alive = first.GetProperty("alive").GetBoolean()
                Some alive
            else
                None
        with _ -> None

// ---------------------------------------------------------------------------
// main
// ---------------------------------------------------------------------------

let main (argv: string[]) =
    if argv.Length <> 2 then
        Console.Error.WriteLine("usage: check_alive.py <room_id>")
        2
    else
        let roomId = argv.[1].Trim()
        
        if String.IsNullOrEmpty(roomId) || not (System.Text.RegularExpressions.Regex.IsMatch(roomId, @"^\d+$")) then
            Console.Error.WriteLine($"error: invalid room_id (must be numeric): {argv.[1]}")
            2
        else
            match checkAlive roomId with
            | None ->
                Console.Error.WriteLine($"error: failed to check room_id {roomId} (HTTP, parse, or empty response)")
                2
            | Some alive ->
                let result = {| 
                    room_id = roomId
                    alive = alive
                    checked_at = nowIso()
                |}
                
                let options = JsonSerializerOptions()
                options.WriteIndented <- true
                options.Encoder <- System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping
                
                Console.WriteLine(JsonSerializer.Serialize(result, options))
                if alive then 0 else 1

[<EntryPoint>]
let entryPoint argv =
    main argv
