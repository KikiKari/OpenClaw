<?php
// abstraction-provenance: {"artifact_sha256": "18dc23c06b5684ea67edefeb5df9f408ea7ea9990fa9b5564c8b190424624d72", "source_sha256": "d475c1091b4c0b52fc4d92df5232840a9ac8501d3e5681b72da1ef0670a8a5fe", "target_language": "php"}
// mcp-channels-docker.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/mcp-channels-docker.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

$rootDir = dirname(__DIR__, 2);
require_once $rootDir . '/scripts/lib/docker-e2e-logs.php';

$imageName = getenv('OPENCLAW_IMAGE') ?: 'openclaw-mcp-channels-e2e';
$port = '18789';
$token = 'mcp-e2e-' . time() . '-' . getmypid();
$containerName = 'openclaw-mcp-e2e-' . getmypid();
$clientLog = tempnam(sys_get_temp_dir(), 'openclaw-mcp-client-log-');

// Cleanup function
$cleanup = function () use ($containerName, $clientLog): void {
    exec("docker rm -f '$containerName' >/dev/null 2>&1 || true");
    if (file_exists($clientLog)) {
        @unlink($clientLog);
    }
};
register_shutdown_function($cleanup);

echo "Building Docker image...\n";
run_logged('mcp-channels-build', "docker build -t '$imageName' -f '$rootDir/scripts/e2e/Dockerfile' '$rootDir'");

echo "Running in-container gateway + MCP smoke...\n";

$dockerCmd = [
    'docker', 'run', '--rm',
    '--name', escapeshellarg($containerName),
    '-e', 'OPENCLAW_GATEWAY_TOKEN=' . escapeshellarg($token),
    '-e', 'OPENCLAW_SKIP_CHANNELS=1',
    '-e', 'OPENCLAW_SKIP_GMAIL_WATCHER=1',
    '-e', 'OPENCLAW_SKIP_CRON=1',
    '-e', 'OPENCLAW_SKIP_CANVAS_HOST=1',
    '-e', 'OPENCLAW_STATE_DIR=/tmp/openclaw-state',
    '-e', 'OPENCLAW_CONFIG_PATH=/tmp/openclaw-state/openclaw.json',
    '-e', 'GW_URL=ws://127.0.0.1:' . $port,
    '-e', 'GW_TOKEN=' . escapeshellarg($token),
    '-e', 'OPENCLAW_ALLOW_INSECURE_PRIVATE_WS=1',
    escapeshellarg($imageName),
    'bash', '-lc', '
set -euo pipefail
entry=dist/index.mjs
[ -f "$entry" ] || entry=dist/index.js
node --import tsx scripts/e2e/mcp-channels-seed.ts >/tmp/mcp-channels-seed.log
node "$entry" gateway --port ' . $port . ' --bind loopback --allow-unconfigured >/tmp/mcp-channels-gateway.log 2>&1 &
gateway_pid=$!
cleanup_inner() {
  kill "$gateway_pid" >/dev/null 2>&1 || true
  wait "$gateway_pid" >/dev/null 2>&1 || true
}
dump_gateway_log_on_error() {
  status=$?
  if [ "$status" -ne 0 ]; then
    tail -n 80 /tmp/mcp-channels-gateway.log 2>/dev/null || true
  fi
  cleanup_inner
  exit "$status"
}
trap cleanup_inner EXIT
trap dump_gateway_log_on_error ERR
for _ in $(seq 1 80); do
  if node --input-type=module -e "
    import net from \"node:net\";
    const socket = net.createConnection({ host: \"127.0.0.1\", port: ' . $port . ' });
    const timeout = setTimeout(() => {
      socket.destroy();
      process.exit(1);
    }, 400);
    socket.on(\"connect\", () => {
      clearTimeout(timeout);
      socket.end();
      process.exit(0);
    });
    socket.on(\"error\", () => {
      clearTimeout(timeout);
      process.exit(1);
    });
  " >/dev/null 2>&1; then
    break
  fi
  sleep 0.25
done
node --import tsx scripts/e2e/mcp-channels-docker-client.ts
'
];

$descriptorspec = [
    0 => ['pipe', 'r'],
    1 => ['file', $clientLog, 'a'],
    2 => ['file', $clientLog, 'a'],
];

$process = proc_open($dockerCmd, $descriptorspec, $pipes);
if (is_resource($process)) {
    fclose($pipes[0]);
    $status = proc_close($process);
} else {
    $status = -1;
}

if ($status !== 0) {
    echo "Docker MCP smoke failed\n";
    readfile($clientLog);
    exit($status);
}

echo "OK\n";
