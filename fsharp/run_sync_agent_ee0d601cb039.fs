// abstraction-provenance: {"artifact_sha256": "1bbb1170ce88aa3753c667e42880d5d06afa52fac5728c08bdbf585c4305509d", "source_sha256": "c372bc97113533b0ca2400d318d3cd0e8cd55cea37f0cc563ab714990cc9efb6", "target_language": "fsharp"}
// run_sync_agent.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:scripts/run_sync_agent.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

open System
open System.IO

// Sandbox-Wrapper für sync_agent.py: mappt hartcodierte Host-Pfade auf /workspace.
let currentScriptDir = Path.GetDirectoryName(Uri(System.Reflection.Assembly.GetExecutingAssembly().CodeBase).LocalPath)
let workspaceDir = Path.GetFullPath("/workspace")

// Füge Pfade zur Skriptsuche hinzu (simuliert sys.path.insert)
let scriptsPath1 = Path.Combine(workspaceDir, "scripts")
let scriptsPath2 = Path.Combine(workspaceDir, "skills", "clawhub-git-sync-agent", "scripts")

// Stelle sicher, dass die benötigten Module geladen werden können
// Da F# keine dynamische Pfadsuche wie Python hat, müssen wir annehmen,
// dass sync_agent als .fs oder .dll zur Verfügung steht und referenziert ist.

// Annahme: sync_agent ist als separater Namespace/Modul verfugbar
// Setze die globalen Pfade im sync_agent Modul
do
    let clawhubDir = Path.Combine(workspaceDir, "skills") |> Path
    let gitDir = Path.Combine(workspaceDir, "git", "skills") |> Path
    let stateFile = Path.Combine(workspaceDir, "db", "sync_state.json") |> Path

    SyncAgent.CLAWHUB_DIR <- clawhubDir
    SyncAgent.GIT_DIR <- gitDir
    SyncAgent.STATE_FILE <- stateFile

[<EntryPoint>]
let main argv =
    SyncAgent.main()
    0
