#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "592b9db80d7c53f4912ef2f4d89a4bc5fe91fcfd7cbf94eb7710d5f8de5be1d1", "source_sha256": "771d81481c6b305e1f29455d0048f3f9344be1c146587aa657b608ae160a0beb", "target_language": "javascript"}
// restore-missing-three-secrets.py — portiert nach javascript
// Quelle: python, Manager: restore-missing-three-secrets.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Imports three previously omitted credentials without displaying values.
 */
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";

const expected = new Set(["NOTION_PAT", "DOCKER_PAT", "PASSPHRASE"]);
const home = process.env.HOME ?? fileURLToPath(new URL(".", import.meta.url));
const envPath = `${home}/.openclaw/.env`;

const entries = {};
try {
  const text = await readFile(envPath, "utf8");
  for (const line of text.split(/\r?\n/)) {
    const match = line.match(/^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*)$/);
    if (match && expected.has(match[1]) && match[2].trim()) {
      entries[match[1]] = match[2];
    }
  }
} catch {
  // .env may be absent; treated as missing credentials below.
}

if (new Set(Object.keys(entries)).size !== expected.size || [...new Set(Object.keys(entries))].some((k) => !expected.has(k))) {
  process.exit("Missing or empty source credential; nothing imported.");
}

const payload = Object.entries(entries)
  .sort(([a], [b]) => a.localeCompare(b))
  .map(([k, v]) => `${k}=${v}`)
  .join("\n") + "\n";

const result = execFileSync("openclaw", ["secrets", "store", "import", "--from", "-", "--kind", "secret", "--yes"], {
  input: payload,
  encoding: "utf8",
  maxBuffer: 1 << 20,
});

if (result.returncode) {
  process.exit("Import failed; values withheld.");
}

console.log("Three omitted credentials imported.");
