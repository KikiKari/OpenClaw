// abstraction-provenance: {"artifact_sha256": "9fdb82ca48b7384f09c1ee8666ce438dab1b3f2661211c49bce25da5b58e0bfa", "source_sha256": "fecaa7522aec9008996f5664c745893f7fb7a2a4a3134a9f2855acde7f79596c", "target_language": "fsharp"}
// extract-tiktok-streamlink.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway2:skills/tiktok-live-mon/scripts/extraction-methods/extract-tiktok-streamlink.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.Text.Json
open System.Text.RegularExpressions

let emitJson (success: string) (method_: string) (username: string) (url: string) (quality: string) (author: string) (title: string) (error: string) (timestamp: string) (status: string) =
    let payload = [
        ("success", if success.ToLower() = "true" then "true" else "false")
        ("method", method_)
        ("username", username)
        ("url", url)
        ("quality", quality)
        ("author", author)
        ("title", title)
        ("error", error)
        ("timestamp", timestamp)
        ("status", status)
    ] |> List.filter (fun (_, v) -> not (String.IsNullOrEmpty v))
    
    let dict = payload |> List.map (fun (k, v) -> k, box v) |> Map.ofList
    JsonSerializer.Serialize(dict)

let validateUsername (username: string) =
    Regex.IsMatch(username, @"^[A-Za-z0-9._]{1,24}$")

let validateQuality (quality: string) =
    ["best"; "worst"; "original"; "1080p60"; "720p60"; "720p"; "540p"; "360p"; "auto"]
    |> List.contains quality

let getLoadPerCpu () =
    let proc = new Process()
    proc.StartInfo.FileName <- "python3"
    proc.StartInfo.Arguments <- "-c \"import os; print(os.getloadavg()[0] / max(1, os.cpu_count() or 1))\""
    proc.StartInfo.UseShellExecute <- false
    proc.StartInfo.RedirectStandardOutput <- true
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd().Trim()
    proc.WaitForExit()
    float output

let runPythonScript (script: string) (args: string[]) =
    let proc = new Process()
    proc.StartInfo.FileName <- "python3"
    proc.StartInfo.Arguments <- $"-c \"{script}\" " + (String.concat " " args)
    proc.StartInfo.UseShellExecute <- false
    proc.StartInfo.RedirectStandardOutput <- true
    proc.StartInfo.RedirectStandardError <- true
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd().Trim()
    let error = proc.StandardError.ReadToEnd().Trim()
    proc.WaitForExit()
    (proc.ExitCode, output, error)

let runStreamlink (args: string[]) =
    let proc = new Process()
    proc.StartInfo.FileName <- "streamlink"
    proc.StartInfo.Arguments <- String.Join(" ", args)
    proc.StartInfo.UseShellExecute <- false
    proc.StartInfo.RedirectStandardOutput <- true
    proc.StartInfo.RedirectStandardError <- true
    proc.Start() |> ignore
    let output = proc.StandardOutput.ReadToEnd().Trim()
    let error = proc.StandardError.ReadToEnd().Trim()
    proc.WaitForExit()
    (proc.ExitCode, output, error)

[<EntryPoint>]
let main argv =
    if argv.Length < 1 then
        eprintfn "Invalid TikTok username"
        exit 64

    let username = if argv.[0].StartsWith("@") then argv.[0].Substring(1) else argv.[0]
    let quality = if argv.Length > 1 then argv.[1] else "best"
    let jsonFlag = if argv.Length > 2 then argv.[2] else ""
    let timestamp = DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")

    if not (validateUsername username) then
        eprintfn "%s" (emitJson "false" "streamlink" username "" quality "" "" "Invalid TikTok username" timestamp "invalid_input")
        exit 64

    if not (validateQuality quality) then
        eprintfn "%s" (emitJson "false" "streamlink" username "" quality "" "" "Invalid stream quality" timestamp "invalid_input")
        exit 64

    let loadPerCpu = getLoadPerCpu ()
    let maxLoad = match Environment.GetEnvironmentVariable "TIKTOK_MAX_LOAD_PER_CPU" with
                  | null -> 1.5
                  | value -> float value

    if loadPerCpu > maxLoad then
        eprintfn "%s" (emitJson "false" "streamlink" username "" quality "" "" "host overloaded" timestamp "overloaded")
        exit 75

    let streamlinkExists = try
                                let proc = new Process()
                                proc.StartInfo.FileName <- "which"
                                proc.StartInfo.Arguments <- "streamlink"
                                proc.StartInfo.UseShellExecute <- false
                                proc.StartInfo.RedirectStandardOutput <- true
                                proc.Start() |> ignore
                                let _ = proc.StandardOutput.ReadToEnd()
                                proc.WaitForExit()
                                proc.ExitCode = 0
                            with _ -> false

    if not streamlinkExists then
        eprintfn "%s" (emitJson "false" "streamlink" username "" quality "" "" "streamlink not installed" timestamp "dependency_missing")
        exit 2

    let liveUrl = $"https://www.tiktok.com/@{username}/live"
    let selector = match quality with
                   | "original" -> "origin,uhd_60,hd_60,hd,sd,ld,best,worst"
                   | "auto" -> "best,origin,uhd_60,hd_60,hd,sd,ld,worst"
                   | "1080p60" -> "uhd_60,hd_60,hd,sd,ld,worst"
                   | "720p60" -> "hd_60,hd,sd,ld,worst"
                   | "720p" -> "hd,sd,ld,worst"
                   | "540p" -> "sd,ld,worst"
                   | "360p" -> "ld,worst"
                   | _ -> quality

    let (exitCode, output, _) = runStreamlink [| "--json"; liveUrl; selector |]

    if exitCode <> 0 || String.IsNullOrEmpty(output) then
        let (urlExitCode, urlOutput, _) = runStreamlink [| "--stream-url"; liveUrl; selector |]
        
        if urlExitCode <> 0 || String.IsNullOrEmpty(urlOutput) then
            eprintfn "%s" (emitJson "false" "streamlink" username "" quality "" "" "streamlink failed or no stream found" timestamp "offline")
            exit 1
        
        if jsonFlag = "--json" then
            printfn "%s" (emitJson "true" "streamlink" username urlOutput quality "" "" "" timestamp "live")
        else
            printfn "%s" urlOutput
        exit 0

    let parseScript = """
import json, sys
data = json.load(sys.stdin)
url = data.get("url", "")
streams = data.get("streams", {})
if not url and isinstance(streams, dict):
    for key in ("best", "worst", *streams.keys()):
        value = streams.get(key)
        if isinstance(value, dict) and value.get("url"):
            url = value["url"]
            break
metadata = data.get("metadata", {})
print(json.dumps({"url": url, "author": metadata.get("author", ""), "title": metadata.get("title", "")}))
"""

    let (_, parsedOutput, parseError) = runPythonScript parseScript [||]
    
    if not (String.IsNullOrEmpty parseError) then
        eprintfn "%s" (emitJson "false" "streamlink" username "" quality "" "" "invalid streamlink JSON" timestamp "technical_error")
        exit 2

    let fields = parsedOutput.Split('\n') |> Array.toList
    let url = if fields.Length > 0 then fields.[0] else ""
    let author = if fields.Length > 1 then fields.[1] else ""
    let title = if fields.Length > 2 then fields.[2] else ""

    if String.IsNullOrEmpty(url) then
        eprintfn "%s" (emitJson "false" "streamlink" username "" quality author title "could not extract stream URL" timestamp "offline")
        exit 1

    if jsonFlag = "--json" then
        printfn "%s" (emitJson "true" "streamlink" username url quality author title "" timestamp "live")
    else
        printfn "%s" url
    
    0
