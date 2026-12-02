<?php
// abstraction-provenance: {"artifact_sha256": "ef2ba0ec864e1daa2b7e23af2b792758735be0d0a59e8cd91584ad09a0c4cf8e", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "php"}
// actions_batch_service.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Gateway-side handling of authenticated Projects Actions batches.
 */

require_once '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/batch_coordinator.php';
require_once '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/batch_results.php';
require_once '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/github_result_outbox.php';
require_once '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/secure_result_channel.php';

const SCRIPTS = '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts';
const SIGNING_KEY = '/home/openclaw/.ssh/id_ed25519_openclaw_admin';

function request_identity($manifest) {
    // artifact_id is assigned by GitHub after the runner wrote request.json.
    $request = [];
    foreach ($manifest as $key => $value) {
        if ($key !== 'artifact_id') {
            $request[$key] = $value;
        }
    }
    ksort($request);
    $encoded = json_encode($request, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    return [
        'run_id' => $manifest['run_id'],
        'run_attempt' => $manifest['run_attempt'],
        'workflow_sha' => $manifest['workflow_sha'],
        'request_sha256' => hash('sha256', $encoded)
    ];
}

function gateway_transport() {
    $autoloadPath = SCRIPTS . '/vendor/autoload.php';
    if (file_exists($autoloadPath)) {
        require_once $autoloadPath;
    }

    if (!class_exists('GatewayTransport')) {
        throw new Exception('GatewayTransport class not found');
    }

    $token = gateway_token();
    $url = getenv('ABSTRACTIONS_GATEWAY_URL') ?: 'http://127.0.0.1:18789/plugins/abstractions-transport';
    return new GatewayTransport([], function($state) {}, $url, $token);
}

function tick($manifest, $token, $transport = null, $signing_key = SIGNING_KEY, $deliver = 'github_result_outbox\\deliver') {
    /**
     * Advance a verified v2 batch; retry an already persisted result first.
     */
    if (!isset($manifest['runner_public_key'])) {
        throw new InvalidArgumentException('request lacks authenticated-result public key');
    }
    $run_id = $manifest['run_id'];
    $attempt = $manifest['run_attempt'];

    if (github_result_outbox\queued($run_id, $attempt)) {
        return $deliver($run_id, $attempt, $token) ? 'delivered' : 'delivery_pending';
    }

    if (!file_exists($signing_key)) {
        throw new InvalidArgumentException('gateway signing key unavailable');
    }

    $records = batch_coordinator\process($manifest, $token, $transport ?: gateway_transport());

    foreach ($records as $record) {
        if (!in_array($record['status'], ['completed', 'failed'])) {
            return 'running';
        }
    }

    foreach ($records as $record) {
        if (!$record['released']) {
            return 'cleanup_pending';
        }
    }

    $payload = batch_results\build($manifest, $records);
    $envelope = secure_result_channel\seal(
        $payload,
        $manifest['runner_public_key'],
        request_identity($manifest),
        $signing_key
    );

    github_result_outbox\put($run_id, $attempt, $manifest['workflow_sha'], $envelope);
    return $deliver($run_id, $attempt, $token) ? 'delivered' : 'delivery_pending';
}
