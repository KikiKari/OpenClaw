<?php
// abstraction-provenance: {"artifact_sha256": "937f6e64d8385cbd9e2d6e6594c579af9b139c71be26595af40c4e1988ae6026", "source_sha256": "b9f9f7d077816c22c00e1b63104179e775df75e2d0c7148a2b5af200ff8a17a6", "target_language": "php"}
// gateway-network-docker.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/gateway-network-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

$rootDir = realpath(__DIR__ . '/../../');
if ($rootDir === false) {
    fwrite(STDERR, "Unable to resolve repository root\n");
    exit(1);
}

$imageName = 'openclaw-gateway-network-e2e';
$port = '18789';
$token = 'e2e-' . time() . '-' . getmypid();
$netName = 'openclaw-net-e2e-' . getmypid();
$gwName = 'openclaw-gateway-e2e-' . getmypid();

function runCommand(
    array $command,
    ?string $stdin = null,
    string $stdoutMode = 'inherit',
    string $stderrMode = 'inherit'
): array {
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => $stdoutMode === 'capture' ? ['pipe', 'w'] : ($stdoutMode === 'discard' ? ['file', '/dev/null', 'w'] : ['file', 'php://stdout', 'w']),
        2 => $stderrMode === 'discard' ? ['file', '/dev/null', 'w'] : ['file', 'php://stderr', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes);
    if (!is_resource($process)) {
        return ['', 127];
    }

    if ($stdin !== null) {
        fwrite($pipes[0], $stdin);
    }
    fclose($pipes[0]);

    $output = '';
    if ($stdoutMode === 'capture') {
        $output = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
    }

    return [$output, proc_close($process)];
}

function runLogged(string $label, array $command, ?string $stdin = null): int
{
    return runCommand($command, $stdin)[1];
}

function runChecked(array $command, ?string $stdin = null, string $stdoutMode = 'inherit', string $stderrMode = 'inherit'): void
{
    [, $status] = runCommand($command, $stdin, $stdoutMode, $stderrMode);
    if ($status !== 0) {
        throw new RuntimeException('', $status);
    }
}

function inspectGateway(string $name): string
{
    [$output] = runCommand(
        ['docker', 'inspect', '-f', '{{.State.Running}}', $name],
        null,
        'capture',
        'discard'
    );

    return trim($output);
}

$cleanup = static function () use ($gwName, $netName): void {
    runCommand(['docker', 'rm', '-f', $gwName], null, 'discard', 'discard');
    runCommand(['docker', 'network', 'rm', $netName], null, 'discard', 'discard');
};

$exitCode = 0;

try {
    echo "Building Docker image...\n";
    $status = runLogged('gateway-network-build', [
        'docker',
        'build',
        '-t',
        $imageName,
        '-f',
        $rootDir . '/scripts/e2e/Dockerfile',
        $rootDir,
    ]);
    if ($status !== 0) {
        throw new RuntimeException('', $status);
    }

    echo "Creating Docker network...\n";
    runChecked(['docker', 'network', 'create', $netName], null, 'discard');

    echo "Starting gateway container...\n";
    $gatewayCommand = 'set -euo pipefail; entry=dist/index.mjs; [ -f "$entry" ] || entry=dist/index.js; node "$entry" config set gateway.controlUi.enabled false >/dev/null; node "$entry" gateway --port '
        . $port
        . ' --bind lan --allow-unconfigured > /tmp/gateway-net-e2e.log 2>&1';
    runChecked([
        'docker',
        'run',
        '-d',
        '--name',
        $gwName,
        '--network',
        $netName,
        '-e',
        'OPENCLAW_GATEWAY_TOKEN=' . $token,
        '-e',
        'OPENCLAW_SKIP_CHANNELS=1',
        '-e',
        'OPENCLAW_SKIP_GMAIL_WATCHER=1',
        '-e',
        'OPENCLAW_SKIP_CRON=1',
        '-e',
        'OPENCLAW_SKIP_CANVAS_HOST=1',
        $imageName,
        'bash',
        '-lc',
        $gatewayCommand,
    ], null, 'discard');

    echo "Waiting for gateway to come up...\n";
    $ready = false;

    $probeCode = <<<'JS'
import net from "node:net";
const socket = net.createConnection({ host: "127.0.0.1", port: PORT_NUMBER });
const timeout = setTimeout(() => {
  socket.destroy();
  process.exit(1);
}, 400);
socket.on("connect", () => {
  clearTimeout(timeout);
  socket.end();
  process.exit(0);
});
socket.on("error", () => {
  clearTimeout(timeout);
  process.exit(1);
});
JS;
    $probeCode = str_replace('PORT_NUMBER', $port, $probeCode);

    for ($i = 0; $i < 40; $i++) {
        if (inspectGateway($gwName) !== 'true') {
            break;
        }

        [, $probeStatus] = runCommand([
            'docker',
            'exec',
            $gwName,
            'node',
            '--input-type=module',
            '-e',
            $probeCode,
        ], null, 'discard', 'discard');

        if ($probeStatus === 0) {
            $ready = true;
            break;
        }

        [, $grepStatus] = runCommand([
            'docker',
            'exec',
            $gwName,
            'bash',
            '-lc',
            'grep -q "listening on ws://" /tmp/gateway-net-e2e.log 2>/dev/null',
        ], null, 'discard', 'discard');

        if ($grepStatus === 0) {
            $ready = true;
            break;
        }

        usleep(500000);
    }

    if (!$ready) {
        echo "Gateway failed to start\n";
        if (inspectGateway($gwName) === 'true') {
            runCommand([
                'docker',
                'exec',
                $gwName,
                'bash',
                '-lc',
                'tail -n 80 /tmp/gateway-net-e2e.log',
            ]);
        } else {
            runCommand(['docker', 'logs', $gwName], null, 'inherit', 'inherit');
        }
        throw new RuntimeException('', 1);
    }

    echo "Running client container (connect + health)...\n";

    $clientScript = <<<'JS'
import { WebSocket } from "ws";
import { PROTOCOL_VERSION } from "./src/gateway/protocol/index.ts";

const url = process.env.GW_URL;
const token = process.env.GW_TOKEN;
if (!url || !token) throw new Error("missing GW_URL/GW_TOKEN");

const ws = new WebSocket(url);
await new Promise((resolve, reject) => {
  const t = setTimeout(() => reject(new Error("ws open timeout")), 5000);
  ws.once("open", () => {
    clearTimeout(t);
    resolve();
  });
});

function onceFrame(filter, timeoutMs = 5000) {
  return new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("timeout")), timeoutMs);
    const handler = (data) => {
      const obj = JSON.parse(String(data));
      if (!filter(obj)) return;
      clearTimeout(t);
      ws.off("message", handler);
      resolve(obj);
    };
    ws.on("message", handler);
  });
}

ws.send(
  JSON.stringify({
    type: "req",
    id: "c1",
    method: "connect",
    params: {
      minProtocol: PROTOCOL_VERSION,
      maxProtocol: PROTOCOL_VERSION,
      client: {
        id: "test",
        displayName: "docker-net-e2e",
        version: "dev",
        platform: process.platform,
        mode: "test",
      },
      caps: [],
      auth: { token },
    },
  }),
);
const connectRes = await onceFrame((o) => o?.type === "res" && o?.id === "c1");
if (!connectRes.ok) throw new Error("connect failed: " + (connectRes.error?.message ?? "unknown"));

ws.close();
console.log("ok");
JS;

    $clientCommand = [
        'docker',
        'run',
        '--rm',
        '--network',
        $netName,
        '-e',
        'GW_URL=ws://' . $gwName . ':' . $port,
        '-e',
        'GW_TOKEN=' . $token,
        $imageName,
        'bash',
        '-lc',
        'node --import tsx -',
    ];

    $status = runLogged('gateway-network-client', $clientCommand, $clientScript);
    if ($status !== 0) {
        throw new RuntimeException('', $status);
    }

    echo "OK\n";
} catch (Throwable $error) {
    $exitCode = $error->getCode();
    if (!is_int($exitCode) || $exitCode === 0) {
        $exitCode = 1;
    }
} finally {
    $cleanup();
}

exit($exitCode);
