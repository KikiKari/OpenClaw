// abstraction-provenance: {"artifact_sha256": "e870442b987c21aa79f41c050c20170745a8f2fec1b3cec63a0f05dfab8c36bc", "source_sha256": "da9f4a716d86edcd44ac04784224125d56fa0437e967c7e89953e14ef6bae22c", "target_language": "fsharp"}
// openclaw-node-autostart-termux.sh — portiert nach fsharp
// Quelle: shell, workspace@local:scripts/openclaw-node-autostart-termux.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

open System
open System.Diagnostics
open System.IO

[<EntryPoint>]
let main _ =
    // OpenClaw Node Mode Autostart für Termux (Node 4 - Redmi Note 11S)
    // Installiert nach: ~/.termux/boot/openclaw-node.sh
    // Getestet mit: Termux + Android + OpenClaw

    let session = "openclaw-node"
    let home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile)
    let logDir = Path.Combine(home, ".openclaw")
    let logFile = Path.Combine(logDir, "node.log")
    let gateway = "10.10.0.1"
    let port = "18789"

    // Log-Verzeichnis erstellen
    Directory.CreateDirectory(logDir) |> ignore

    // Prüfen ob tmux Session bereits läuft
    let tmuxProcessInfo = ProcessStartInfo()
    tmuxProcessInfo.FileName <- "tmux"
    tmuxProcessInfo.ArgumentList.Add("has-session")
    tmuxProcessInfo.ArgumentList.Add(session) |> ignore
    tmuxProcessInfo.RedirectStandardOutput <- true
    tmuxProcessInfo.RedirectStandardError <- true
    tmuxProcessInfo.UseShellExecute <- false
    tmuxProcessInfo.CreateNoWindow <- true

    use tmuxProcess = Process.Start(tmuxProcessInfo)
    tmuxProcess.WaitForExit()
    if tmuxProcess.ExitCode = 0 then
        File.AppendAllText(logFile, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] OpenClaw Node läuft bereits in tmux Session '{session}'\n")
        0 |> exit

    // Neue tmux Session erstellen und OpenClaw starten
    let startTmuxProcessInfo = ProcessStartInfo()
    startTmuxProcessInfo.FileName <- "tmux"
    startTmuxProcessInfo.ArgumentList.Add("new-session")
    startTmuxProcessInfo.ArgumentList.Add("-d")
    startTmuxProcessInfo.ArgumentList.Add("-s")
    startTmuxProcessInfo.ArgumentList.Add(session)
    startTmuxProcessInfo.ArgumentList.Add("-n")
    startTmuxProcessInfo.ArgumentList.Add("node")
    startTmuxProcessInfo.ArgumentList.Add(@"
while true; do
    echo '[$(date)] Starting OpenClaw Node Mode...' | tee -a '$logFile'
    
    # Prüfe WireGuard Verbindung
    if ! ping -c 1 -W 3 $gateway >/dev/null 2>&1; then
        echo '[$(date)] FEHLER: WireGuard Gateway $gateway nicht erreichbar!' | tee -a '$logFile'
        echo '[$(date)] Warte 10 Sekunden...' | tee -a '$logFile'
        sleep 10
        continue
    fi
    
    # OpenClaw Node Mode starten
    openclaw node run --host $gateway --port $port 2>&1 | tee -a '$logFile'
    
    # Wenn der Prozess endet, warte und neustarten
    echo '[$(date)] OpenClaw beendet. Neustart in 5 Sekunden...' | tee -a '$logFile'
    sleep 5
done
")
    startTmuxProcessInfo.UseShellExecute <- false
    startTmuxProcessInfo.CreateNoWindow <- true

    use _ = Process.Start(startTmuxProcessInfo)

    File.AppendAllText(logFile, $"[{DateTime.Now:yyyy-MM-dd HH:mm:ss}] OpenClaw Node Autostart aktiviert (tmux Session: {session})\n")

    // Optional: tmux attach Hinweis falls interaktiv gestartet
    if Console.IsOutputRedirected |> not then
        Console.WriteLine($"OpenClaw Node Mode gestartet in tmux Session '{session}'")
        Console.WriteLine($"Zum Anschauen: tmux attach -t {session}")
        Console.WriteLine($"Log-Datei: {logFile}")

    0
