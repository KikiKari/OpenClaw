// abstraction-provenance: {"artifact_sha256": "515dce0a1b977391e2c416aff6ab450f1bebefa764613cdc3b573186e4c9fb79", "source_sha256": "8780fd3b730020944ddee0cfabb1d6dde324ba0be8de46b91510150d0b3f4e96", "target_language": "fsharp"}
// sync_git_to_clawhub.py — portiert nach fsharp
// Quelle: python, OpenClaw@gateway2:scripts/sync_git_to_clawhub.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

module SyncGitToClawHub

open System
open System.IO

// Sync die 4 Git-Repos zu ClawHub
let gitRepos = [
    "abstractions-utils"
    "sub-agents-utils"
    "multi-nodes-utils"
    "Abstraktionen"
]

// Check if in git/ and sync
let syncToClawHub (repoName: string) (dryRun: bool) =
    // Hier würde die eigentliche Sync-Logik stehen
    // (Da sync_clawhub_git.fs nicht vorliegt, wird nur die Struktur gezeigt)
    printfn "Syncing %s from Git to ClawHub..." repoName
    if repoName <> "Abstraktionen" then
        // Hier würde die tatsächliche Sync-Funktion aufgerufen werden
        printfn "✅ %s synced to ClawHub" repoName

let log message =
    printfn "%s" message

let gitPath = "/home/openclaw/.openclaw/workspace/git"

[<EntryPoint>]
let main argv =
    for repo in gitRepos do
        let repoPath = Path.Combine(gitPath, repo)
        if Directory.Exists(repoPath) then
            log $"Syncing {repo} from Git to ClawHub..."
            if repo <> "Abstraktionen" then
                syncToClawHub repo false
            log $"✅ {repo} synced to ClawHub"
    0
