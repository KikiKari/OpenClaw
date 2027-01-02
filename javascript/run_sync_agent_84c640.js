#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "db27cfe05fc2c6f7f05a072204c26f796ae49e521f04d6c7a020ec9609543b10", "source_sha256": "84c640eed06a92ae0d822d3e5039dd4c726d2afb59b5868908c73d1c5f2e19ea", "target_language": "javascript"}
// run_sync_agent.rb — portiert nach javascript
// Quelle: ruby, Manager: run_sync_agent.rb
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// abstraction-provenance: {"artifact_sha256": "9bbde44eb679081fd286daa1170ae0c7ebfce23013e64563dee5ab5804c6e03c", "source_sha256": "f0a06da41ce49899ff38006fbb000208dc616b2b3aa7114e02d1872712549a43", "target_language": "javascript"}
// run_sync_agent.js — portiert nach javascript
// Quelle: python, gateway-workspace
// Erzeugt: 2026-11-15 durch ABSTRACTIONS_MANAGER.py

// Launcher: führt sync_agent.js mit Container-Pfaden (/workspace) aus.
const SRC = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.js";

// Füge /workspace/scripts zum Node-Pfad hinzu
process.env.NODE_PATH = "/workspace/scripts" + (process.env.NODE_PATH ? ":" + process.env.NODE_PATH : "");

// Lese den Code aus der Datei
let code = require("fs").readFileSync(SRC, "utf8").replace("/home/openclaw/.openclaw/workspace", "/workspace");

// Setze die Argumente: Ersetze das erste Argument durch den Skriptpfad
process.argv.unshift(SRC);

// Führe den JavaScript-Code aus
require(code);
