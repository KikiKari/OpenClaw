// abstraction-provenance: {"artifact_sha256": "e5b236f2f9ba7e4b757ea6bdaabe2c8d8538ea2e77b0a372a8778262d8ac0f32", "source_sha256": "dd115a5287b5db772bd4af098a6620a66b294c0e327633048101753a48a3976b", "target_language": "fsharp"}
// openclaw-node-autostart-termux.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-node-autostart-termux.sh
// auch in: OpenClaw@gateway2:scripts/openclaw-node-autostart-termux.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// OpenClaw Node Mode Autostart für Termux (Node 5 - Redmi Note 11)
// Installiert nach: ~/.termux/boot/openclaw-node.sh
// Getestet mit: Termux + Android + OpenClaw

open System
open System.Diagnostics
open System.IO
open System.Threading

let SESSION = "openclaw-node"
let LOGFILE = Path.Combine(Environment.GetEnvironmentVariable("HOME"), ".openclaw", "node.log")
let GATEWAY = "10.10.0.1"
let PORT = "18789"

// Log-Verzeichnis erstellen
let logDir = Path.GetDirectoryName(LOGFILE)
if not (Directory.Exists(logDir)) then
    Directory.CreateDirectory(logDir) |> ignore

// Hilfsfunktion zum Schreiben ins Log
let logMessage (message: string) =
    let timestamp = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
    let logEntry = $"[{timestamp}] {message}"
    File.AppendAllText(LOGFILE, logEntry + Environment.NewLine)

// Prüfen ob tmux Session bereits läuft
let isTmuxSessionRunning () =
    try
        let psi = ProcessStartInfo("tmux", $"has-session -t {SESSION}")
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        let proc = Process.Start(psi)
        proc.WaitForExit()
        proc.ExitCode = 0
    with
    | _ -> false

// Ping-Funktion
let pingGateway (gateway: string) =
    try
        let psi = ProcessStartInfo("ping", $"-c 1 -W 3 {gateway}")
        psi.UseShellExecute <- false
        psi.RedirectStandardOutput <- true
        psi.RedirectStandardError <- true
        let proc = Process.Start(psi)
        proc.WaitForExit()
        proc.ExitCode = 0
    with
    | _ -> false

// OpenClaw Node starten
let startOpenClawNode () =
    let psi = ProcessStartInfo("openclaw", $"node run --host {GATEWAY} --port {PORT}")
    psi.UseShellExecute <- false
    psi.RedirectStandardOutput <- true
    psi.RedirectStandardError <- true
    let proc = Process.Start(psi)
    
    // Output und Error in Log schreiben
    proc.OutputDataReceived.Add(fun args -> 
        if not (String.IsNullOrEmpty(args.Data)) then
            logMessage args.Data)
    proc.ErrorDataReceived.Add(fun args -> 
        if not (String.IsNullOrEmpty(args.Data)) then
            logMessage $"ERROR: {args.Data}")
    
    proc.BeginOutputReadLine()
    proc.BeginErrorReadLine()
    
    proc.WaitForExit()

// Hauptlogik
if isTmuxSessionRunning() then
    logMessage $"OpenClaw Node läuft bereits in tmux Session '{SESSION}'"
    0
else
    // Neue Session Logik direkt in F# umgesetzt (ohne tmux)
    logMessage "Starting OpenClaw Node Mode..."
    
    let rec runLoop () =
        async {
            try
                // Prüfe WireGuard Verbindung
                let! pingResult = pingGateway GATEWAY |> Async.AwaitTask
                if not pingResult then
                    logMessage $"FEHLER: WireGuard Gateway {GATEWAY} nicht erreichbar!"
                    logMessage "Warte 10 Sekunden..."
                    do! Async.Sleep 10000
                    return! runLoop()
                else
                    // OpenClaw Node Mode starten
                    logMessage "Starting OpenClaw Node Mode..."
                    startOpenClawNode()
                    
                    // Wenn der Prozess endet, warte und neustarten
                    logMessage "OpenClaw beendet. Neustart in 5 Sekunden..."
                    do! Async.Sleep 5000
                    return! runLoop()
            with
            | ex -> 
                logMessage $"Exception: {ex.Message}"
                do! Async.Sleep 5000
                return! runLoop()
        }
    
    logMessage $"OpenClaw Node Autostart aktiviert (Session: {SESSION})"
    
    // Starte den Loop
    Async.RunSynchronously(runLoop())
    
    0
