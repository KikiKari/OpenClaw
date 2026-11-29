// abstraction-provenance: {"artifact_sha256": "b71e08cb9fe21178034adb8780dfd9f867e5d329c6f7dc827c5ed5380bfda6cd", "source_sha256": "b00f64d55d344bbcc351ae7ade12137f0d9293b556aa0881ede43bef5bcb778b", "target_language": "fsharp"}
// extract-tiktok-yt-dlp.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-yt-dlp.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

module ExtractTikTokYtDlp

open System
open System.IO
open System.Text.Json
open System.Text.RegularExpressions
open System.Diagnostics

let private emitJson (args: string[]) =
    let keys = [| "success"; "method"; "username"; "url"; "format"; "error"; "timestamp"; "status" |]
    let payload = 
        keys 
        |> Array.zip args
        |> Array.filter (fun (_, v) -> v <> "")
        |> Array.map (fun (k, v) -> 
            if k = "success" then
                k, (if v.ToLower() = "true" then "true" else "false")
            else
                k, v)
        |> dict
    
    let options = JsonSerializerOptions()
    options.Encoder <- System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    JsonSerializer.Serialize(payload, options)

let private runCommand (cmd: string) (args: string) =
    let startInfo = ProcessStartInfo(cmd, args)
    startInfo.RedirectStandardOutput <- true
    startInfo.RedirectStandardError <- true
    startInfo.UseShellExecute <- false
    startInfo.CreateNoWindow <- true
    
    use proc = Process.Start(startInfo)
    let stdout = proc.StandardOutput.ReadToEnd()
    let stderr = proc.StandardError.ReadToEnd()
    proc.WaitForExit()
    stdout, stderr, proc.ExitCode

let private getLoadPerCpu () =
    // Simplified load average calculation - on Windows this would need WMI or PerformanceCounters
    // For cross-platform compatibility, we'll return a safe default
    try
        let stdout, _, _ = runCommand "uptime" ""
        let parts = stdout.Split([|','|], StringSplitOptions.RemoveEmptyEntries)
        if parts.Length >= 1 then
            let loadPart = parts[parts.Length - 1].Trim()
            if Double.TryParse(loadPart) then
                Double.Parse(loadPart) / float Environment.ProcessorCount
            else 0.0
        else 0.0
    with _ -> 0.0

[<EntryPoint>]
let main argv =
    let timestamp = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
    
    if argv.Length < 1 then
        eprintf "Invalid TikTok username\n"
        exit 64
    
    let username = if argv.[0].StartsWith("@") then argv.[0].Substring(1) else argv.[0]
    let format = if argv.Length > 1 && argv.[1] <> "" then argv.[1] else "best"
    let jsonFlag = if argv.Length > 2 then argv.[2] else ""
    
    // Validate username
    let usernameRegex = Regex(@"^[A-Za-z0-9._]{1,24}$")
    if not (usernameRegex.IsMatch(username)) then
        eprintf "Invalid TikTok username\n"
        exit 64
    
    // Validate format
    let validFormats = [
        "hls-origin/hls-pull/hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-origin/flv-hd/flv-ld"
        "hls-uhd_60/hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld"
        "hls-hd_60/hls-hd/hls-sd/hls-ld/flv-hd/flv-ld"
        "hls-hd/hls-sd/hls-ld/flv-hd/flv-sd/flv-ld"
        "hls-sd/hls-ld/flv-sd/flv-ld"
        "hls-ld/flv-ld"
        "hls-origin/hls-hd/hls-sd/hls-ld/hls-pull/flv-origin/flv-hd/flv-ld"
    ]
    
    if not (validFormats |> List.contains format) then
        eprintf "Invalid yt-dlp format\n"
        exit 64
    
    // Check system load
    let loadPerCpu = getLoadPerCpu()
    let maxLoad = match Environment.GetEnvironmentVariable("TIKTOK_MAX_LOAD_PER_CPU") with
                  | null -> 1.5
                  | value -> try float value with _ -> 1.5
    
    if loadPerCpu > maxLoad then
        eprintf "%s\n" (emitJson [| "false"; "yt-dlp"; username; ""; format; "host overloaded"; timestamp; "overloaded" |])
        exit 75
    
    // Check if yt-dlp exists
    try
        Process.Start("yt-dlp", "--version") |> ignore
    with
    | _ ->
        eprintf "%s\n" (emitJson [| "false"; "yt-dlp"; username; ""; format; "yt-dlp not installed"; timestamp; "dependency_missing" |])
        exit 2
    
    // Create temp directory
    let tmpDir = Path.Combine(Path.GetTempPath(), Path.GetRandomFileName())
    Directory.CreateDirectory(tmpDir) |> ignore
    
    let cleanup () =
        if Directory.Exists(tmpDir) then
            Directory.Delete(tmpDir, true)
    
    try
        let liveUrl = sprintf "https://www.tiktok.com/@%s/live" username
        let ytDlpArgs = sprintf "--no-warnings --dump-single-json --skip-download --format \"%s\" \"%s\"" format liveUrl
        
        let stdout, stderr, exitCode = runCommand "yt-dlp" ytDlpArgs
        
        File.WriteAllText(Path.Combine(tmpDir, "stdout.json"), stdout)
        File.WriteAllText(Path.Combine(tmpDir, "stderr.log"), stderr)
        
        if exitCode <> 0 then
            let status, code =
                if stderr.ToLower().Contains("not currently live") || 
                   stderr.ToLower().Contains("no live cdn found") || 
                   stderr.ToLower().Contains("not available") || 
                   stderr.ToLower().Contains("private video") then
                    "offline", 1
                else
                    "technical_error", 2
            
            let errorText = if stderr.Length > 1000 then stderr.Substring(0, 1000) else stderr
            eprintf "%s\n" (emitJson [| "false"; "yt-dlp"; username; ""; format; errorText; timestamp; status |])
            exit code
        
        // Extract URL from JSON
        let url = 
            try
                use stream = new FileStream(Path.Combine(tmpDir, "stdout.json"), FileMode.Open)
                let doc = JsonDocument.Parse(stream)
                let root = doc.RootElement
                
                let candidates = ResizeArray<string>()
                
                match root.TryGetProperty("url", &_) with
                | true when root.GetProperty("url").ValueKind = JsonValueKind.String ->
                    candidates.Add(root.GetProperty("url").GetString())
                | _ -> ()
                
                match root.TryGetProperty("formats", &_) with
                | true ->
                    let formats = root.GetProperty("formats")
                    if formats.ValueKind = JsonValueKind.Array then
                        for item in formats.EnumerateArray() do
                            match item.TryGetProperty("url", &_) with
                            | true when item.GetProperty("url").ValueKind = JsonValueKind.String ->
                                candidates.Add(item.GetProperty("url").GetString())
                            | _ -> ()
                | _ -> ()
                
                candidates
                |> Seq.tryFind (fun value ->
                    value.StartsWith("https://") && 
                    (value.ToLower().Contains(".m3u8") || value.ToLower().Contains(".flv")) &&
                    not (value.Contains("only_audio=1")))
            with _ -> None
        
        match url with
        | None ->
            eprintf "%s\n" (emitJson [| "false"; "yt-dlp"; username; ""; format; "could not extract HTTPS video URL"; timestamp; "offline" |])
            exit 1
        | Some u ->
            if jsonFlag = "--json" then
                printf "%s\n" (emitJson [| "true"; "yt-dlp"; username; u; format; ""; timestamp; "live" |])
            else
                printf "%s\n" u
            0
    finally
        cleanup()
