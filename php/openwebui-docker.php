<?php
// abstraction-provenance: {"artifact_sha256": "7a5dcf64fb076b50663389a6c7844b4a00505aacf8577eb5720b62b5944f82ca", "source_sha256": "279637fdec65d44b47dadcca38750281eeb9b47498494d8f0420116e5c87a124", "target_language": "php"}
// openwebui-docker.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/openwebui-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

$ROOT_DIR = realpath(__DIR__ . '/../../');
require_once $ROOT_DIR . '/scripts/lib/docker-e2e-logs.php';

$IMAGE_NAME = "openclaw-openwebui-e2e";
$OPENWEBUI_IMAGE = getenv('OPENWEBUI_IMAGE') ?: 'ghcr.io/open-webui/open-webui:v0.8.10';

// Keep the default on a broadly available non-reasoning OpenAI model for
// Open WebUI compatibility smoke. Callers can still override this explicitly.
$MODEL = getenv('OPENCLAW_OPENWEBUI_MODEL') ?: 'openai/gpt-4.1-mini';

$PROMPT_NONCE = "OPENWEBUI_DOCKER_E2E_" . time() . "_" . getmypid();
$PROMPT = getenv('OPENCLAW_OPENWEBUI_PROMPT') ?: "Reply with exactly this token and nothing else: {$PROMPT_NONCE}";
$PORT = (int)(getenv('OPENCLAW_OPENWEBUI_GATEWAY_PORT') ?: '18789');
$WEBUI_PORT = (int)(getenv('OPENCLAW_OPENWEBUI_PORT') ?: '8080');
$TOKEN = "openwebui-e2e-" . time() . "-" . getmypid();
$ADMIN_EMAIL = getenv('OPENCLAW_OPENWEBUI_ADMIN_EMAIL') ?: "openwebui-e2e@example.com";
$ADMIN_PASSWORD = getenv('OPENCLAW_OPENWEBUI_ADMIN_PASSWORD') ?: "OpenWebUI-E2E-Password-" . time() . "-" . getmypid();
$NET_NAME = "openclaw-openwebui-e2e-" . getmypid();
$GW_NAME = "openclaw-openwebui-gateway-" . getmypid();
$OW_NAME = "openclaw-openwebui-" . getmypid();

$OPENAI_API_KEY_VALUE = getenv('OPENAI_API_KEY') ?: '';
if ($OPENAI_API_KEY_VALUE === 'undefined' || $OPENAI_API_KEY_VALUE === 'null') {
    $OPENAI_API_KEY_VALUE = '';
}
$OPENAI_BASE_URL_VALUE = getenv('OPENAI_BASE_URL') ?: '';
if ($OPENAI_BASE_URL_VALUE === 'undefined' || $OPENAI_BASE_URL_VALUE === 'null') {
    $OPENAI_BASE_URL_VALUE = '';
}
if ($OPENAI_API_KEY_VALUE === '') {
    fwrite(STDERR, "OPENAI_API_KEY is required for the Open WebUI Docker smoke.\n");
    exit(2);
}

function cleanup(): void
{
    global $OW_NAME, $GW_NAME, $NET_NAME;
    exec("docker rm -f \"$OW_NAME\" 2>/dev/null || true");
    exec("docker rm -f \"$GW_NAME\" 2>/dev/null || true");
    exec("docker network rm \"$NET_NAME\" 2>/dev/null || true");
}

register_shutdown_function('cleanup');

echo "Building Docker image...\n";
run_logged("openwebui-build", "docker build -t \"$IMAGE_NAME\" -f \"$ROOT_DIR/scripts/e2e/Dockerfile\" \"$ROOT_DIR\"");

echo "Pulling Open WebUI image: $OPENWEBUI_IMAGE\n";
exec("docker pull \"$OPENWEBUI_IMAGE\" >/dev/null");

echo "Creating Docker network...\n";
exec("docker network create \"$NET_NAME\" >/dev/null");

echo "Starting gateway container...\n";

// Build the gateway startup script
$gatewayScript = <<<BASH
set -euo pipefail
entry=dist/index.mjs
[ -f "\$entry" ] || entry=dist/index.js

openai_api_key="\${OPENAI_API_KEY:?OPENAI_API_KEY required}"
batch_file="\$(mktemp /tmp/openclaw-openwebui-config.XXXXXX.json)"
OPENCLAW_CONFIG_BATCH_PATH="\$batch_file" node - <<'NODE'
const fs = require("node:fs");

const openaiApiKey = process.argv[2];
const batchPath = process.env.OPENCLAW_CONFIG_BATCH_PATH;
const entries = [
  { path: "models.providers.openai.apiKey", value: openaiApiKey },
  {
    path: "models.providers.openai.baseUrl",
    value: (process.env.OPENAI_BASE_URL || "https://api.openai.com/v1").trim(),
  },
  { path: "models.providers.openai.models", value: [] },
  { path: "gateway.controlUi.enabled", value: false },
  { path: "gateway.mode", value: "local" },
  { path: "gateway.bind", value: "lan" },
  { path: "gateway.auth.mode", value: "token" },
  { path: "gateway.auth.token", value: process.env.OPENCLAW_GATEWAY_TOKEN },
  { path: "gateway.http.endpoints.chatCompletions.enabled", value: true },
  { path: "agents.defaults.model.primary", value: process.env.OPENCLAW_OPENWEBUI_MODEL },
];
fs.writeFileSync(batchPath, \`\${JSON.stringify(entries, null, 2)}\n\`, "utf8");
NODE
node "\$entry" config set --batch-file "\$batch_file" >/dev/null
rm -f "\$batch_file"

exec node "\$entry" gateway --port $PORT --bind lan --allow-unconfigured > /tmp/openwebui-gateway.log 2>&1
BASH;

$gatewayCmd = "docker run -d " .
    "--name \"$GW_NAME\" " .
    "--network \"$NET_NAME\" " .
    "-e \"OPENCLAW_GATEWAY_TOKEN=$TOKEN\" " .
    "-e \"OPENCLAW_OPENWEBUI_MODEL=$MODEL\" " .
    "-e OPENAI_API_KEY " .
    ($OPENAI_BASE_URL_VALUE !== '' ? "-e OPENAI_BASE_URL " : "") .
    "\"$IMAGE_NAME\" " .
    "bash -lc '" . str_replace("'", "'\"'\"'", $gatewayScript) . "' >/dev/null";

exec($gatewayCmd);

echo "Waiting for gateway HTTP surface...\n";
$gateway_ready = 0;
for ($i = 0; $i < 60; $i++) {
    $status = trim(shell_exec("docker inspect -f '{{.State.Running}}' \"$GW_NAME\" 2>/dev/null") ?: 'false');
    if ($status !== 'true') {
        break;
    }

    $checkCmd = "docker exec \"$GW_NAME\" bash -lc \"node --input-type=module -e 'const res = await fetch(\\\"http://127.0.0.1:$PORT/v1/models\\\", { headers: { authorization: \\\"Bearer $TOKEN\\\" }, }).catch(() => null); process.exit(res?.status === 200 ? 0 : 1);' >/dev/null 2>&1\"";
    if (exec($checkCmd) === '') {
        $gateway_ready = 1;
        break;
    }
    sleep(1);
}

if ($gateway_ready !== 1) {
    echo "Gateway failed to start\n";
    echo shell_exec("docker logs \"$GW_NAME\" 2>&1 | tail -n 200") ?: '';
    exit(1);
}

echo "Starting Open WebUI container...\n";
$owCmd = "docker run -d " .
    "--name \"$OW_NAME\" " .
    "--network \"$NET_NAME\" " .
    "-e ENV=prod " .
    "-e WEBUI_NAME=\"OpenClaw E2E\" " .
    "-e WEBUI_SECRET_KEY=\"openclaw-openwebui-e2e-secret\" " .
    "-e OFFLINE_MODE=True " .
    "-e ENABLE_VERSION_UPDATE_CHECK=False " .
    "-e ENABLE_PERSISTENT_CONFIG=False " .
    "-e ENABLE_OLLAMA_API=False " .
    "-e ENABLE_OPENAI_API=True " .
    "-e OPENAI_API_BASE_URLS=\"http://$GW_NAME:$PORT/v1\" " .
    "-e OPENAI_API_KEY=\"$TOKEN\" " .
    "-e OPENAI_API_KEYS=\"$TOKEN\" " .
    "-e RAG_EMBEDDING_MODEL_AUTO_UPDATE=False " .
    "-e RAG_RERANKING_MODEL_AUTO_UPDATE=False " .
    "-e WEBUI_ADMIN_EMAIL=\"$ADMIN_EMAIL\" " .
    "-e WEBUI_ADMIN_PASSWORD=\"$ADMIN_PASSWORD\" " .
    "-e WEBUI_ADMIN_NAME=\"OpenClaw E2E\" " .
    "-e ENABLE_SIGNUP=False " .
    "-e DEFAULT_MODELS=\"openclaw/default\" " .
    "\"$OPENWEBUI_IMAGE\" >/dev/null";

exec($owCmd);

echo "Waiting for Open WebUI...\n";
$ow_ready = 0;
for ($i = 0; $i < 90; $i++) {
    $status = trim(shell_exec("docker inspect -f '{{.State.Running}}' \"$OW_NAME\" 2>/dev/null") ?: 'false');
    if ($status !== 'true') {
        break;
    }

    $checkCmd = "docker exec \"$GW_NAME\" bash -lc \"node --input-type=module -e 'const res = await fetch(\\\"http://$OW_NAME:$WEBUI_PORT/\\\").catch(() => null); process.exit(res && res.status < 500 ? 0 : 1);' >/dev/null 2>&1\"";
    if (exec($checkCmd) === '') {
        $ow_ready = 1;
        break;
    }
    sleep(1);
}

if ($ow_ready !== 1) {
    echo "Open WebUI failed to start\n";
    echo shell_exec("docker logs \"$OW_NAME\" 2>&1 | tail -n 200") ?: '';
    exit(1);
}

echo "Running Open WebUI -> OpenClaw smoke...\n";

$probeCmd = "docker exec " .
    "-e \"OPENWEBUI_BASE_URL=http://$OW_NAME:$WEBUI_PORT\" " .
    "-e \"OPENWEBUI_ADMIN_EMAIL=$ADMIN_EMAIL\" " .
    "-e \"OPENWEBUI_ADMIN_PASSWORD=$ADMIN_PASSWORD\" " .
    "-e \"OPENWEBUI_EXPECTED_NONCE=$PROMPT_NONCE\" " .
    "-e \"OPENWEBUI_PROMPT=$PROMPT\" " .
    "\"$GW_NAME\" " .
    "node /app/scripts/e2e/openwebui-probe.mjs >/tmp/openwebui-probe.log 2>&1";

exec($probeCmd, $output, $returnVar);

if ($returnVar !== 0) {
    echo file_get_contents('/tmp/openwebui-probe.log') ?: '';
    echo "Open WebUI probe failed; gateway log tail:\n";
    echo shell_exec("docker exec \"$GW_NAME\" bash -lc 'tail -n 200 /tmp/openwebui-gateway.log'") ?: '';
    echo "Open WebUI container logs:\n";
    echo shell_exec("docker logs \"$OW_NAME\" 2>&1 | tail -n 200") ?: '';
    exit(1);
}

echo "OK\n";
