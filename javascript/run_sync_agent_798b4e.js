// abstraction-provenance: {"artifact_sha256": "bb3102002cdd4a9a7a2b4a8798a014467ce80d796f7aeaf62b757401719646f5", "source_sha256": "798b4e7a5cac0730fd574c00315844603ba1567a831b167368d86c9ceeba4b49", "target_language": "javascript"}
// run_sync_agent.go — portiert nach javascript
// Quelle: go, Manager: run_sync_agent.go
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const SRC = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py";

function replacePaths(content) {
  return content.replace("/home/openclaw/.openclaw/workspace", "/workspace");
}

function writeTempFile(code) {
  const tmpFile = `${process.cwd()}/.tmp_sync_agent_${process.pid}.py`;
  require("fs").writeFileSync(tmpFile, code);
  return tmpFile;
}

function main() {
  let content;
  try {
    content = require("fs").readFileSync(SRC, "utf8");
  } catch (err) {
    process.stderr.write(`Error reading file ${SRC}: ${err.message}\n`);
    process.exit(1);
  }

  const code = replacePaths(content);
  const tmpFile = writeTempFile(code);

  try {
    require("child_process").execFileSync(
      "python3",
      [tmpFile, ...process.argv.slice(2)],
      {
        stdio: "inherit",
      }
    );
  } catch (err) {
    if (err.status !== undefined && err.status !== null) {
      process.exit(err.status);
    }
    process.stderr.write(`Error executing script: ${err.message}\n`);
    process.exit(1);
  } finally {
    try {
      require("fs").unlinkSync(tmpFile);
    } catch {
      // ignore cleanup failure
    }
  }
}

main();
