// abstraction-provenance: {"artifact_sha256": "d24d0461f413da1a0257b1a5f6b4301b0f491172ef166278e7c5076ece4fe278", "source_sha256": "8621f6f7e524474de82b3d877ee62bbcbd9fa3b247b69c437b063b71fa995f5a", "target_language": "fsharp"}
// ops-hub-heartbeat.js — portiert nach fsharp
// Quelle: javascript, OpenClaw@gateway1:scripts/ops-hub-heartbeat.js
// auch in: OpenClaw@gateway2:scripts/ops-hub-heartbeat.js
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO
open System.Text.RegularExpressions

// Aktualisiere den Statusbericht mit aktueller Zeit
let statusPath = Path.Combine(__SOURCE_DIRECTORY__, "../docs/ops-hub/status.md")

let updateHeartbeat () =
    let content =
        try
            File.ReadAllText(statusPath)
        with
        | ex -> 
            eprintf "❌ Konnte status.md nicht lesen: %s\n" ex.Message
            Environment.Exit 1
            failwith "Unreachable"

    let now = DateTime.Now.ToString("d.M.yyyy HH:mm:ss", Globalization.CultureInfo.GetCultureInfo("de-DE"))
    let updated = Regex.Replace(content, @"(Letzter Heartbeat:) [^\n]*", sprintf "$1 %s" now)

    try
        File.WriteAllText(statusPath, updated)
        printfn "✅ Heartbeat aktualisiert: %s" now
    with
    | ex -> 
        eprintf "❌ Konnte status.md nicht schreiben: %s\n" ex.Message
        Environment.Exit 1

updateHeartbeat ()
