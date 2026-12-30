<?php
// abstraction-provenance: {"artifact_sha256": "7f837d46e9318f84089625004c723da9a3d2668d3f21b90326ffe6434485c9c8", "source_sha256": "eb329c9ad90fe7f2c211dd5d35aed9557a4387c1092c4569ebb4e3f4db2d3557", "target_language": "php"}
// setup-secret-write.sh — portiert nach php
// Quelle: shell, workspace@local:scripts/setup-secret-write.sh
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
$secretsDir = '/secret-store';
$yamlPath = '/home/openclaw/.openclaw/workspace/memory/model-pools.yaml';

function runCommand(array $command, ?string $input = null, bool $discardStdout = false): string
{
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => $discardStdout ? ['file', '/dev/null', 'w'] : ['file', 'php://stdout', 'w'],
        2 => ['file', 'php://stderr', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes);
    if (!is_resource($process)) {
        exit(1);
    }

    if ($input !== null) {
        fwrite($pipes[0], $input);
    }
    fclose($pipes[0]);

    $status = proc_close($process);
    if ($status !== 0) {
        exit($status);
    }

    return '';
}

$sourceProcess = proc_open(
    [
        'bash',
        '-c',
        'set -euo pipefail; source /home/openclaw/.config/openclaw/env; printf "%s\\0%s\\0" "$OPENROUTER_API_KEY" "$OPENAI_API_KEY" >&3',
    ],
    [
        0 => ['file', '/dev/null', 'r'],
        1 => ['file', 'php://stdout', 'w'],
        2 => ['file', 'php://stderr', 'w'],
        3 => ['pipe', 'w'],
    ],
    $sourcePipes
);

if (!is_resource($sourceProcess)) {
    exit(1);
}

$secretsOutput = stream_get_contents($sourcePipes[3]);
fclose($sourcePipes[3]);

$sourceStatus = proc_close($sourceProcess);
if ($sourceStatus !== 0) {
    exit($sourceStatus);
}

$keys = explode("\0", $secretsOutput);
if (count($keys) < 3) {
    exit(1);
}

$openrouterApiKey = $keys[0];
$openaiApiKey = $keys[1];

runCommand(['sudo', 'mkdir', '-p', $secretsDir]);
runCommand(['sudo', 'chmod', '750', $secretsDir]);
runCommand(['sudo', 'chown', 'openclaw:openclaw', $secretsDir]);

runCommand(
    ['sudo', 'tee', $secretsDir . '/default-model.json'],
    '{ "provider": "openrouter", "token": "' . $openrouterApiKey . '" }' . "\n",
    true
);

runCommand(
    ['sudo', 'tee', $secretsDir . '/proxy-model.json'],
    '{ "provider": "openai", "token": "' . $openaiApiKey . '" }' . "\n",
    true
);

runCommand([
    'sudo',
    'chmod',
    '600',
    $secretsDir . '/default-model.json',
    $secretsDir . '/proxy-model.json',
]);

$yaml = <<<'YAMLCONTENT'
pools:
  - name: pool_default
    id: default
    model: openrouter/moonshotai/kimi-k3
    weight: 0.8
    secretsPath: /secret-store/default-model.json

  - name: pool_proxy
    id: proxy
    model: openrouter/auto
    weight: 0.2
    secretsPath: /secret-store/proxy-model.json

routing:
  - name: latency_and_error_based
    criteria:
      - latency_ms: "< 200"
      - error_rate_pct: "< 1"
    route_to: pool_default
  - name: fallback_if_issues
    criteria:
      - latency_ms: ">= 200"
      - error_rate_pct: ">= 1"
    route_to: pool_proxy

fallbacks:
  - model: openrouter/moonshotai/kimi-k3
  - model: openai/gpt-5.6-luna

logging:
  events:
    request_decisions: true
    memory_store_path: /memory/logs/model-routing.log
  retention_days: 14

security:
  secrets_encryption: true
  access_control:
    - role: model-operator
      allow: [read, write]
    - role: monitor
      allow: [read]
YAMLCONTENT;

if (file_put_contents($yamlPath, $yaml . "\n") === false) {
    exit(1);
}

echo "=== ERLEDIGT ===\n";
echo "Secrets:\n";
runCommand(['sudo', 'ls', '-la', $secretsDir . '/']);
echo "\n";
echo "YAML: $yamlPath\n";
runCommand(['ls', '-la', $yamlPath]);
