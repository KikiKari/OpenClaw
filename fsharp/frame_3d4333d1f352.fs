// abstraction-provenance: {"artifact_sha256": "d6c9bf81c6f42b11c810982755bdcb6a1e1f098751f7dc7d36c8255110343520", "source_sha256": "b339455e9e618c836ccf2e3732e4fec9897f079730d8814eadb716e2459df453", "target_language": "fsharp"}
// frame.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:skills/video-frames/scripts/frame.sh
// auch in: OpenClaw@gateway2:skills/video-frames/scripts/frame.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

let usage () =
    eprintfn "Usage:"
    eprintfn "  frame.sh <video-file> [--time HH:MM:SS] [--index N] --out /path/to/frame.jpg"
    eprintfn ""
    eprintfn "Examples:"
    eprintfn "  frame.sh video.mp4 --out /tmp/frame.jpg"
    eprintfn "  frame.sh video.mp4 --time 00:00:10 --out /tmp/frame-10s.jpg"
    eprintfn "  frame.sh video.mp4 --index 0 --out /tmp/frame0.png"
    Environment.Exit 2

let runFFmpeg args =
    let startInfo = ProcessStartInfo(
        FileName = "ffmpeg",
        Arguments = String.concat " " args,
        UseShellExecute = false,
        RedirectStandardError = true,
        RedirectStandardOutput = true
    )
    use proc = new Process()
    proc.StartInfo <- startInfo
    proc.Start() |> ignore
    proc.WaitForExit()
    if proc.ExitCode <> 0 then
        failwith "ffmpeg failed"

[<EntryPoint>]
let main argv =
    if Array.isEmpty argv || argv.[0] = "-h" || argv.[0] = "--help" then
        usage()

    let input = argv.[0]
    
    if not (File.Exists input) then
        eprintfn "File not found: %s" input
        Environment.Exit 1

    let mutable time = ""
    let mutable index = ""
    let mutable out = ""
    
    let args = argv.[1..]
    let mutable i = 0
    
    while i < args.Length do
        match args.[i] with
        | "--time" ->
            if i + 1 < args.Length then
                time <- args.[i + 1]
                i <- i + 2
            else
                usage()
        | "--index" ->
            if i + 1 < args.Length then
                index <- args.[i + 1]
                i <- i + 2
            else
                usage()
        | "--out" ->
            if i + 1 < args.Length then
                out <- args.[i + 1]
                i <- i + 2
            else
                usage()
        | _ ->
            eprintfn "Unknown arg: %s" args.[i]
            usage()
    
    if out = "" then
        eprintfn "Missing --out"
        usage()
    
    let outDir = Path.GetDirectoryName(out)
    if not (String.IsNullOrEmpty(outDir)) && not (Directory.Exists(outDir)) then
        Directory.CreateDirectory(outDir) |> ignore
    
    let commonArgs = [
        "-hide_banner"
        "-loglevel"; "error"
        "-y"
    ]
    
    if index <> "" then
        let selectFilter = sprintf "select=eq(n\\,%s)" index
        runFFmpeg (commonArgs @ ["-i"; input; "-vf"; selectFilter; "-vframes"; "1"; out])
    elif time <> "" then
        runFFmpeg (commonArgs @ ["-ss"; time; "-i"; input; "-frames:v"; "1"; out])
    else
        runFFmpeg (commonArgs @ ["-i"; input; "-vf"; "select=eq(n\\,0)"; "-vframes"; "1"; out])
    
    printfn "%s" out
    0
