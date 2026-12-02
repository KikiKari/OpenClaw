// abstraction-provenance: {"artifact_sha256": "6be150590b8ef865b1706a6a2ea267955ec8ac1e7b81d6b4633f7ce628f2c37d", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "fsharp"}
// check_alive.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

open System
open System.Net.Http
open System.Text.Json
open System.Text.Json.Serialization

// ----------------------------------------------------------------------------
// Constants — match tt_live.py's values, intentionally duplicated to keep
// this tool standalone. If tt_live.py's constants change, mirror them here.
// ----------------------------------------------------------------------------

let REQUEST_TIMEOUT_SEC = 15
let TT_AID = "1988" // TikTok webcast app id

let USER_AGENT =
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    + "(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

// ----------------------------------------------------------------------------
// Helpers
// ----------------------------------------------------------------------------

/// UTC ISO 8601 with trailing Z, second precision.
let now_iso () : string =
    DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")

/// GET a URL via HttpClient. Returns (status, body_bytes).
/// Returns (0, [||]) on URL/network/timeout errors.
let http_get (url: string) : Async<int * byte[]> =
    async {
        use client = new HttpClient()
        client.Timeout <- TimeSpan.FromSeconds(float REQUEST_TIMEOUT_SEC)
        client.DefaultRequestHeaders.Add("User-Agent", USER_AGENT)
        client.DefaultRequestHeaders.Add("Accept", "text/html,application/json,*/*")
        client.DefaultRequestHeaders.Add("Accept-Language", "en-US,en;q=0.9")
        client.DefaultRequestHeaders.Add("Referer", "https://www.tiktok.com/")
        
        try
            let! response = client.GetAsync(url) |> Async.AwaitTask
            let statusCode = int response.StatusCode
            if response.IsSuccessStatusCode then
                let! contentBytes = response.Content.ReadAsByteArrayAsync() |> Async.AwaitTask
                return (statusCode, contentBytes)
            else
                let! contentBytes = response.Content.ReadAsByteArrayAsync() |> Async.AwaitTask
                return (statusCode, contentBytes)
        with
        | :? TaskCanceledException -> // timeout
            return (0, [||])
        | _ ->
            return (0, [||])
    }

/// Call webcast/room/check_alive for a single room_id.
///
/// Endpoint:
///   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
///
/// Response shape:
///   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
///
/// Returns:
///   Some true   if data[0].alive is truthy
///   Some false  if data[0] exists and alive is falsy
///   None        on any failure (non-200, JSON decode error, empty data array)
let check_alive (room_id: string) : Async<bool option> =
    async {
        let url = sprintf "https://webcast.tiktok.com/webcast/room/check_alive/?aid=%s&room_ids=%s" TT_AID room_id
        let! (status, body) = http_get url
        if status <> 200 || body.Length = 0 then
            return None
        else
            try
                use stream = new IO.MemoryStream(body)
                let options = JsonSerializerOptions()
                options.PropertyNameCaseInsensitive <- true
                let! doc = JsonSerializer.DeserializeAsync<JsonElement>(stream, options) |> Async.AwaitTask
                match doc.GetProperty("data").EnumerateArray() |> Seq.tryHead with
                | Some item ->
                    match item.TryGetProperty("alive") with
                    | true, value -> 
                        match value.GetBoolean() with
                        | true -> return Some true
                        | false -> return Some false
                    | false, _ -> return Some false
                | None -> return None
            with
            | _ -> return None
    }

// ----------------------------------------------------------------------------
// main
// ----------------------------------------------------------------------------

let main (argv: string[]) : int =
    if argv.Length <> 2 then
        eprintfn "usage: check_alive.py <room_id>"
        2
    else
        let room_id = argv.[1].Trim()
        if String.IsNullOrEmpty(room_id) || not (Text.RegularExpressions.Regex.IsMatch(room_id, @"^\d+$")) then
            eprintfn $"error: invalid room_id (must be numeric): %A{argv.[1]}"
            2
        else
            let result = check_alive room_id |> Async.RunSynchronously
            match result with
            | None ->
                eprintfn $"error: failed to check room_id %s{room_id} (HTTP, parse, or empty response)"
                2
            | Some alive ->
                let output = {| 
                    room_id = room_id
                    alive = alive
                    checked_at = now_iso()
                |}
                let json = JsonSerializer.Serialize(output, JsonSerializerOptions(WriteIndented = true))
                printfn "%s" json
                if alive then 0 else 1

[<EntryPoint>]
let entryPoint argv =
    main argv
