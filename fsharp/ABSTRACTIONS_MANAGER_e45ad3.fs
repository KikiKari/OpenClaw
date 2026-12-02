// abstraction-provenance: {"artifact_sha256": "0634803547a879dd87e7cba3cce46bc39a7f13746e82aca94c5edfccfdc2e640", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "fsharp"}
// ABSTRACTIONS_MANAGER.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager.

open System
open System.IO

[<EntryPoint>]
let main argv =
    let KANONISCHER_MANAGER = Path.Combine("/", "home", "openclaw", ".openclaw", "workspace", "abstractions", "ABSTRACTIONS_MANAGER.py")
    
    if not (File.Exists(KANONISCHER_MANAGER)) then
        eprintfn "Kanonischer Abstractions Manager fehlt: %s" KANONISCHER_MANAGER
        1
    else
        // In F# gibt es keine direkte Entsprechung zu runpy.run_path
        // Wir fuehren das Python-Skript mit dem Python-Interpreter aus
        let psi = System.Diagnostics.ProcessStartInfo("python3", KANONISCHER_MANAGER)
        psi.UseShellExecute <- false
        let proc = System.Diagnostics.Process.Start(psi)
        proc.WaitForExit()
        proc.ExitCode
