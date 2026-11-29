// abstraction-provenance: {"artifact_sha256": "708369280a80afa2420a4090e98cbe5da7d33898c993b260daa2f0850ee2102d", "source_sha256": "2a9ca592fdc915cfb281aa77dde9f07ffd3de83ce5abb8d87c77d46668d75dd6", "target_language": "fsharp"}
// openclaw-maintenance.sh — portiert nach fsharp
// Quelle: shell, OpenClaw@gateway1:scripts/openclaw-maintenance.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// === 1. Service-/Config-Drift ===
openclaw doctor

// === 2. Plugin-Stage (aktive Varianten, NICHT plugins doctor) ===
openclaw plugins registry --refresh
openclaw plugins update --all

// === 3. Tasks ===
openclaw tasks maintenance --apply

// === 4. Sessions – alle Agents auf einmal ===
openclaw sessions cleanup --enforce --all-agents

// === 5. Memory – status/index decken alle Agents ab ===
openclaw memory status --deep --fix
openclaw memory index --force

// === 6. Memory promote – MUSS pro Agent ===
["main"; "knecht"; "docs"; "ops-hub"; "cron"]
|> List.iter (fun agent -> 
    openclaw memory promote --apply --agent agent)

// === 7. Secrets ===
openclaw secrets reload
