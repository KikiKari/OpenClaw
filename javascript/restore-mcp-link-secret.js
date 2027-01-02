#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "98afe165b0390933726473bc06c405f1205c9430a122dd7340df00397ee4e1fd", "source_sha256": "aa31ae8cc8a5aa6ced544764d8a64475eae7e0eccfa33249dc982b9b37da0470", "target_language": "javascript"}
// restore-mcp-link-secret.py — portiert nach javascript
// Quelle: python, Manager: restore-mcp-link-secret.py
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

/**
 * Import the credential-bearing Tavily MCP URL without displaying it.
 */
import { readFile } from "node:fs/promises";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { dirname, join, resolve } from "node:path";
import process from "node:process";

const homeDir = process.env.HOME || fileURLToPath(new URL(".", import.meta.url));
const envPath = resolve(homeDir, ".openclaw", ".env");

let link = "";

try {
  const { text } = await readFile(envPath, "utf8");
  for (const line of text.split(/\r?\n/)) {
    const match = line.match(/^\s*(?:export\s+)?TAVILY_MCP_LINK\s*=\s*(.*)$/);
    if (match && match[1].trim()) {
      link = match[1].trim();
      break;
    }
  }
} catch {
  // .env missing or unreadable: nothing to import
}

if (!link) {
  process.exit("Credential-bearing MCP link missing; nothing imported.");
}

try {
  execFileSync(
    "openclaw",
    ["secrets", "store", "import", "--from", "-", "--kind", "secret", "--yes"],
    { input: `TAVILY_MCP_LINK=${link}\n`, encoding: "utf8" },
  );
  console.log("Credential-bearing MCP link imported.");
} catch (error) {
  process.exit("Import failed; value withheld.");
}
