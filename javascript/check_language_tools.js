#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "6905beb23af948dbb423e9f539a7bc34c9d11236839a0db730b219a23bc7906c", "source_sha256": "d98778a027f2c2941bd267f4559b018f2bc745d7899d716557a18afa79e609a4", "target_language": "javascript"}
// check_language_tools.py — portiert nach javascript
// Quelle: python, Manager: check_language_tools.py
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

import { execFileSync } from "node:child_process";
import { mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { tmpdir as tmpdirPath } from "node:os";

const cases = {
  javascript: ["node", "--check"],
  perl5: ["perl", "-c"],
  python: ["python3", "-m", "py_compile"],
  shell: ["bash", "-n"],
  perl6: ["raku", "-c"],
  ruby: ["ruby", "-c"],
  lua: ["luac", "-p"],
  go: ["gofmt", "-e"],
};

const d = mkdtempSync(join(tmpdirPath(), "check-language-tools-"));

for (const [name, [command, code]] of Object.entries(cases)) {
  const p = join(d, name);
  writeFileSync(p, code);
  let r;
  try {
    r = execFileSync(command.concat([p]), {
      stdio: ["ignore", "pipe", "pipe"],
      encoding: "utf8",
      env: { ...process.env, PYTHONDONTWRITEBYTECODE: "1" },
    });
  } catch (e) {
    r = { returncode: e.status ?? 1, stderr: String(e.stderr ?? "").slice(0, 200) };
  }
  console.log(name, r.returncode === 0 ? "ok" : `FAILED: ${r.stderr.slice(0, 200)}`);
  if (r.returncode) process.exit(1);
}

const p = join(d, "test.ps1");
writeFileSync(p, "Write-Output 1\n");
const pwsh = execFileSync(
  "pwsh",
  ["-NoProfile", "-Command", `$null = [ScriptBlock]::Create((Get-Content -Raw '${p}'))`],
  { stdio: ["ignore", "pipe", "pipe"], encoding: "utf8" }
);
console.log("powershell", pwsh.status === 0 ? "ok" : "FAILED");
if (pwsh.status) process.exit(1);

const tcl = execFileSync("tclsh", ["/dev/stdin"], {
  input: "if {![info complete {set x 1}]} {exit 1}\n",
  stdio: ["ignore", "pipe", "pipe"],
  encoding: "utf8",
});
console.log("tcl", tcl.status === 0 ? "ok" : "FAILED");
if (tcl.status) process.exit(1);

rmSync(d, { recursive: true, force: true });
