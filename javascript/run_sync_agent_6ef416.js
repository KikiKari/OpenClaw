#!/usr/bin/env node
// abstraction-provenance: {"artifact_sha256": "73a9f507fac439937eaa0a027adf06c83fd55d11e824bda1597eb38535a901ba", "source_sha256": "6ef416bd8f0212c186dc36bed14828101b2debd92e57b2d19afadd5b131581f0", "target_language": "javascript"}
// run_sync_agent.rb — portiert nach javascript
// Quelle: ruby, Manager: run_sync_agent.rb
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

const { spawn } = require('child_process');

// The downstream sync agent is Python; preserve its source path and arguments.
const launcher = `
import sys
src = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py"
sys.path.insert(0, "/workspace/scripts")
with open(src) as stream:
    code = stream.read().replace("/home/openclaw/.openclaw/workspace", "/workspace")
sys.argv = [src] + sys.argv[1:]
exec(compile(code, src, "exec"), {"__name__": "__main__", "__file__": src})
`;

// Collect arguments passed to the Node script (ARGV in Ruby)
const args = process.argv.slice(2);

// Execute the Python command
const pythonProcess = spawn('python3', ['-c', launcher], {
    stdio: 'inherit' // Inherit stdin, stdout, stderr
});

// Handle process exit
pythonProcess.on('close', (code) => {
    process.exit(code);
});

// Note: The original Ruby script uses exec('python3', '-c', launcher, *ARGV).
// When using spawn, we pass the arguments separately.
// Since the launcher string already contains the logic to handle sys.argv[1:]
// based on the original ARGV, we don't need to manually inject them into the
// Python execution context here, as the Python code itself is designed to
// receive the arguments passed to the 'python3 -c' command line.
// However, to perfectly mimic the Ruby behavior where *ARGV are passed to the
// Python script's execution context, we need to modify how we call python3.

// Re-implementing to pass ARGV correctly to the Python script execution:
const pythonProcessCorrected = spawn('python3', ['-c', launcher], {
    stdio: 'inherit'
});

// The original Ruby code passes *ARGV as arguments to the 'python3 -c ...' command.
// When using spawn, we need to pass these arguments after the command and arguments.
// Since the launcher string is complex and relies on sys.argv manipulation *inside* Python,
// the simplest way to replicate the behavior is to pass the arguments to the Python
// interpreter, and let the Python code handle them.

// Let's redefine the execution to pass ARGV as arguments to the Python script itself,
// which is what the original Ruby code effectively does by passing them to the 'python3 -c' call.

const pythonProcessFinal = spawn('python3', ['-c', launcher, ...args], {
    stdio: 'inherit'
});

pythonProcessFinal.on('close', (code) => {
    process.exit(code);
});
