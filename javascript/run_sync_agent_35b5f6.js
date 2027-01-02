#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "10d86f43103cd7be629fc6a1939c33756b088ea955a0e2be2398dd5494239b2c", "source_sha256": "35b5f605feb96a27f6115783689b2e0e36d491bafcfff1cacda7024203c5ecc4", "target_language": "javascript"}
// run_sync_agent.sh — portiert nach javascript
// Quelle: shell, Manager: run_sync_agent.sh
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

// abstraction-provenance: {"artifact_sha256": "d6efb8090e7fb5af429f45c4df9c1ca10d0fc0c10aa154f5bbf8f52066528595", "source_sha256": "f0a06da41ce49899ff38006fbb000208dc616b2b3aa7114e02d1872712549a43", "target_language": "javascript"}
// run_sync_agent.py — portiert nach JavaScript
// Quelle: python, gateway-workspace
// Erzeugt: 2026-11-15 durch ABSTRACTIONS_MANAGER.py

// Shell-Launcher für den Python-Sync-Agenten in dessen Container-Workspace.
// Startet den Python-Code direkt aus dem Workspace-Verzeichnis.
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);

const __dirname = fileURLToPath(new URL(".", import.meta.url));
const src = fileURLToPath(new URL("skills/clawhub-git-sync-agent/scripts/sync_agent.py", import.meta.url));
const sysPath = fileURLToPath(new URL("../scripts", import.meta.url));

const code = await readFile(src, "utf8");
code = code.replace("/home/openclaw/.openclaw/workspace", "/workspace");

const module = new Module(src, module);
module.filename = src;
module.paths = require.resolve.paths("sync_agent.py");
module._compile(code, src);

module.exports = module;
