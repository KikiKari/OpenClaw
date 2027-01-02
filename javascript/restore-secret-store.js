#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "ea19fa8a4ca3e8b5a25a27385fd7e07f01d9cbca6da4609fdc5fe432feeead58", "source_sha256": "cc2da0dc7340b1b1f3f8a0ef4b7bf16766a7d7311b4508ac163898b9ab934cf1", "target_language": "javascript"}
// restore-secret-store.py — portiert nach javascript
// Quelle: python, Manager: restore-secret-store.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Imports credential variables without printing their values or replacing LINEAR_API.
 */
import { readFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import { execFileSync } from "node:child_process";

const source = join(homedir(), ".openclaw", ".env");

const pattern = /(?:KEY|TOKEN|SECRET|PASSWORD|CREDENTIAL|API)/i;

const entries = new Map();

for (const line of (await readFile(source, "utf8")).split("\n")) {
  const match = line.match(/^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/);
  if (!match) continue;

  const [name, raw] = match.slice(1);
  if (pattern.test(name) && name !== "LINEAR_API" && raw.trim()) {
    entries.set(name, raw);
  }
}

for (const name of ["GITHUB_TOKEN", "GITHUB_ENTERPRISE_TOKEN", "GH_ENTERPRISE_TOKEN"]) {
  const value = process.env[name];
  if (!entries.has(name) && value) {
    entries.set(name, JSON.stringify(value));
  }
}

if (entries.size === 0) {
  console.error("No eligible secret entries found; nothing imported.");
  process.exit(1);
}

const payload = [...entries.entries()]
  .sort(([name]) => name)
  .map(([name, value]) => `${name}=${value}`)
  .join("\n") + "\n";

execFileSync("openclaw", ["secrets", "store", "import", "--from", "-", "--kind", "secret", "--yes"], {
  input: payload,
  encoding: "utf8",
});

console.log(`Import command succeeded for ${entries.size} credential entries; LINEAR_API excluded.`);
