<?php
// abstraction-provenance: {"artifact_sha256": "a81256c1ac542ed4ae7df93b87e6e4b415b2d1789336d6d9d5eff6967d34c991", "source_sha256": "dee073b71ed62ff77e8afb8d91e3d2effd830203f22544571f4242b1d3f226ff", "target_language": "php"}
// gateway_transport.py — portiert nach php
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
class TransportUnresolved extends RuntimeException
{
}

const FAILURE_REASONS = [
    'provider_billing',
    'provider_authentication',
    'provider_permission',
    'provider_rate_limit',
    'provider_invalid_request',
    'provider_model_unavailable',
    'provider_server_error',
    'provider_timeout',
    'provider_transport',
    'provider_invalid_response',
    'provider_http_error',
    'provider_response_too_large',
    'provider_invalid_json',
    'provider_missing_fields',
    'provider_incomplete_finish',
    'provider_empty_content',
    'provider_usage_limit',
    'worker_failed',
    'worker_input_or_system',
    'worker_invalid_job',
    'worker_node_mismatch',
    'worker_credential_missing',
    'worker_invalid_settings',
    'worker_response_too_large',
    'worker_exit_nonzero',
    'worker_unavailable',
    'worker_job_already_admitted',
    'worker_capacity',
    'node_process_restarted',
    'worker_invalid_response',
    'source_correction_unsupported',
    'source_correction_source_hash_mismatch',
    'source_correction_corrected_hash_mismatch',
    'source_correction_rejected',
];

function failure_reason($status): string
{
    $reason = is_array($status) ? ($status['reason'] ?? null) : null;
    return is_string($reason) && in_array($reason, FAILURE_REASONS, true)
        ? $reason
        : 'unspecified';
}

function safe_diagnostics($status): array
{
    $raw = is_array($status) ? ($status['diagnostics'] ?? []) : [];
    if (!is_array($raw)) {
        return [];
    }

    $result = [];
    foreach (array_slice($raw, 0, 48) as $item) {
        if (!is_array($item)) {
            continue;
        }

        $model = $item['model'] ?? null;
        $provider = $item['provider'] ?? null;
        $reason = $item['reason'] ?? null;

        if (
            !is_string($model)
            || preg_match('/\A[A-Za-z0-9_.:\/-]{1,160}\z/', $model) !== 1
            || !in_array($provider, ['openai', 'openrouter', 'ollama', 'docker'], true)
            || !in_array($reason, FAILURE_REASONS, true)
        ) {
            continue;
        }

        $detail = [
            'model' => $model,
            'provider' => $provider,
            'reason' => $reason,
        ];

        $code = $item['http_status'] ?? null;
        if (is_int($code) && $code >= 100 && $code <= 599) {
            $detail['http_status'] = $code;
        }

        $errorCode = $item['error_code'] ?? null;
        if (is_int($errorCode) && $errorCode >= -2147483648 && $errorCode <= 2147483647) {
            $detail['error_code'] = $errorCode;
        } elseif (
            is_string($errorCode)
            && preg_match('/\A[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}\z/', $errorCode) === 1
            && preg_match('/\A(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i', $errorCode) !== 1
        ) {
            $detail['error_code'] = $errorCode;
        }

        $errorType = $item['error_type'] ?? null;
        if (
            is_string($errorType)
            && preg_match('/\A[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}\z/', $errorType) === 1
            && preg_match('/\A(?:sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)/i', $errorType) !== 1
        ) {
            $detail['error_type'] = $errorType;
        }

        $result[] = $detail;
    }

    return $result;
}

function log_diagnostics($node, $status): void
{
    if (!in_array($node, ['node1', 'node2', 'node3', 'node4', 'node5', 'node6'], true)) {
        return;
    }

    foreach (safe_diagnostics($status) as $item) {
        $errorCode = $item['error_code'] ?? 'unknown';
        $errorType = $item['error_type'] ?? 'unknown';
        $codeKind = is_int($item['error_code'] ?? null) ? 'integer' : 'string';

        error_log(sprintf(
            'provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s',
            $node,
            $item['model'],
            $item['provider'],
            $item['reason'],
            $item['http_status'] ?? 0,
            (string) $errorCode,
            (string) $errorType,
            $codeKind
        ));
    }
}

function gateway_token(): string
{
    $token = trim(getenv('OPENCLAW_GATEWAY_TOKEN') ?: '');
    if ($token !== '') {
        return $token;
    }

    $configuredPath = getenv('OPENCLAW_CONFIG_PATH');
    $path = $configuredPath !== false && $configuredPath !== ''
        ? $configuredPath
        : rtrim(getenv('HOME') ?: '', DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . '.openclaw/openclaw.json';

    try {
        $contents = @file_get_contents($path);
        if ($contents === false) {
            return '';
        }

        $config = json_decode($contents, true, 512, JSON_THROW_ON_ERROR);
        $token = is_array($config)
            ? ($config['gateway']['auth']['token'] ?? null)
            : null;
    } catch (Throwable $error) {
        return '';
    }

    return is_string($token) && !str_starts_with($token, '${')
        ? trim($token)
        : '';
}

class GatewayTransport
{
    private array $state;
    private $save;
    private string $url;
    private string $token;
    private float $timeout;
    private float $interval;
    private $opener;
    private $clock;
    private $sleep;
    private array $cursor = [];

    public function __construct(
        array &$state,
        callable $save,
        string $url,
        string $token,
        float $timeout = 3900,
        float $interval = 3,
        ?callable $opener = null,
        ?callable $clock = null,
        ?callable $sleep = null
    ) {
        $parsed = parse_url($url);
        $scheme = is_array($parsed) ? ($parsed['scheme'] ?? null) : null;
        $hostname = is_array($parsed) ? ($parsed['host'] ?? null) : null;
        $normalizedHost = is_string($hostname) ? trim($hostname, '[]') : null;

        if (!in_array($scheme, ['http', 'https'], true) || !$hostname) {
            throw new InvalidArgumentException('invalid Gateway URL');
        }
        if (
            $scheme === 'http'
            && !in_array($normalizedHost, ['127.0.0.1', 'localhost', '::1'], true)
        ) {
            throw new InvalidArgumentException('unencrypted Gateway must use loopback');
        }
        if (trim($token) === '' || $timeout <= 0 || $interval <= 0) {
            throw new InvalidArgumentException('Gateway token and positive timeouts required');
        }

        $this->state =& $state;
        $this->save = $save;
        $this->url = $url;
        $this->token = trim($token);
        $this->timeout = $timeout;
        $this->interval = $interval;
        $this->opener = $opener;
        $this->clock = $clock ?? static fn() => hrtime(true) / 1_000_000_000;
        $this->sleep = $sleep ?? static fn($seconds) => usleep((int) ($seconds * 1_000_000));
    }

    private function saveState(): void
    {
        ($this->save)($this->state);
    }

    private function requestBytes(string $payload, int $timeout): string
    {
        $headers = [
            'Authorization: Bearer ' . $this->token,
            'Content-Type: application/json',
        ];

        if ($this->opener !== null) {
            $raw = ($this->opener)($this->url, $payload, $headers, $timeout);
            if (!is_string($raw)) {
                throw new RuntimeException('invalid response');
            }
            return $raw;
        }

        $context = stream_context_create([
            'http' => [
                'method' => 'POST',
                'header' => implode("\r\n", $headers),
                'content' => $payload,
                'timeout' => $timeout,
                'ignore_errors' => true,
            ],
        ]);

        $handle = @fopen($this->url, 'rb', false, $context);
        if ($handle === false) {
            throw new RuntimeException('request failed');
        }

        try {
            $raw = stream_get_contents($handle, 4_000_001);
        } finally {
            fclose($handle);
        }

        if ($raw === false) {
            throw new RuntimeException('request failed');
        }

        return $raw;
    }

    private function request(string $node, array $request, ?string $deviceId = null)
    {
        try {
            $payload = json_encode([
                'node' => $node,
                'device_id' => $deviceId,
                'request' => $request,
            ], JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR);

            $raw = $this->requestBytes($payload, $node === 'node4' ? 150 : 40);
            if (strlen($raw) > 4_000_000) {
                throw new RuntimeException('response too large');
            }

            $data = json_decode($raw, true, 512, JSON_THROW_ON_ERROR);
            if (!is_array($data) || !array_key_exists('result', $data)) {
                throw new RuntimeException('invalid gateway response');
            }
            if ($deviceId !== null && ($data['device_id'] ?? null) !== $deviceId) {
                throw new RuntimeException('gateway device identity mismatch');
            }

            return $data['result'];
        } catch (Throwable $error) {
            throw new TransportUnresolved('Gateway request failed', 0, $error);
        }
    }

    public function available(): array
    {
        $result = $this->request('node1', ['operation' => 'availability']);
        if (!is_array($result)) {
            throw new TransportUnresolved('invalid node availability');
        }
        return $result;
    }

    private function release(array $original, array &$entry): void
    {
        if (!empty($entry['released'])) {
            return;
        }

        try {
            $result = $this->request(
                $original['selected_node'],
                [
                    'operation' => 'release',
                    'job_id' => $original['job_id'],
                    'attempt_id' => $original['attempt_id'],
                ],
                $original['selected_device_id']
            );
        } catch (TransportUnresolved $error) {
            return; // Retry cleanup later; the result is durable in manager state.
        }

        if (
            is_array($result)
            && ($result['status'] ?? null) === 'released'
            && ($result['job_id'] ?? null) === ($original['job_id'] ?? null)
            && ($result['attempt_id'] ?? null) === ($original['attempt_id'] ?? null)
            && ($result['selected_node'] ?? null) === ($original['selected_node'] ?? null)
            && ($result['target_language'] ?? null) === ($original['target_language'] ?? null)
        ) {
            $entry['released'] = true;
            $this->saveState();
        }
    }

    public function reconcile_node(string $node, string $device, int $budget = 8): int
    {
        $candidates = [];
        foreach (($this->state['auftraege'] ?? []) as $key => $entry) {
            if (!is_array($entry) || !empty($entry['released'])) {
                continue;
            }

            $job = $entry['job'] ?? [];
            if (
                is_array($job)
                && ($job['selected_node'] ?? null) === $node
                && ($job['selected_device_id'] ?? null) === $device
                && in_array($entry['status'] ?? null, ['submitted', 'unknown', 'completed', 'failed', 'rejected'], true)
            ) {
                $candidates[] = [$key, $entry, $job];
            }
        }

        // Prefer current work, rotate older attempts without blocking dispatch.
        $candidates = array_reverse($candidates);
        $old = array_slice($candidates, 4);
        $start = count($old) > 0 ? ($this->cursor[$node] ?? 0) % count($old) : 0;
        $this->cursor[$node] = $start + max(1, $budget - 4);
        $rotatedOld = count($old) > 0
            ? array_merge(array_slice($old, $start), array_slice($old, 0, $start))
            : [];
        $work = array_slice(array_merge(array_slice($candidates, 0, 4), $rotatedOld), 0, $budget);

        $busy = 0;
        foreach ($work as [$key, $entry, $job]) {
            $required = ['source_sha256', 'target_language', 'attempt_id', 'job_id', 'selected_node'];
            $valid = true;
            foreach ($required as $requiredKey) {
                if (empty($job[$requiredKey])) {
                    $valid = false;
                    break;
                }
            }

            if (!$valid || $key !== $job['source_sha256'] . ':' . $job['target_language']) {
                continue;
            }

            $source = $job['original_source_text'] ?? ($job['source_text'] ?? null);
            if (
                !is_string($source)
                || hash('sha256', $source) !== $job['source_sha256']
            ) {
                continue;
            }

            try {
                $status = $this->request(
                    $node,
                    [
                        'operation' => 'status',
                        'job_id' => $job['job_id'],
                        'attempt_id' => $job['attempt_id'],
                    ],
                    $device
                );
            } catch (TransportUnresolved $error) {
                return 4;
            }

            if (!is_array($status)) {
                continue;
            }

            $identityMatches = true;
            foreach (array_slice($required, 1) as $requiredKey) {
                if (($status[$requiredKey] ?? null) !== $job[$requiredKey]) {
                    $identityMatches = false;
                    break;
                }
            }
            if (!$identityMatches) {
                continue;
            }

            $state = $status['status'] ?? null;
            if ($state === 'running') {
                $busy++;
                continue;
            }

            if ($state === 'released') {
                if (in_array($entry['status'] ?? null, ['completed', 'failed', 'unknown', 'rejected'], true)) {
                    $entry['released'] = true;
                    $this->state['auftraege'][$key] = $entry;
                    $this->saveState();
                }
                continue;
            }

            if ($state === 'unknown' && ($status['reason'] ?? null) !== 'node_process_restarted') {
                $busy++;
                continue;
            }

            if (!in_array($state, ['completed', 'failed', 'unknown'], true)) {
                continue;
            }

            if (in_array($entry['status'] ?? null, ['submitted', 'unknown'], true)) {
                try {
                    $this->consumeTerminal($job, $entry, $status);
                } catch (TransportUnresolved $error) {
                    if (($entry['status'] ?? null) !== $state) {
                        continue;
                    }
                }

                if ($state === 'unknown') {
                    $entry['reconciliation'] = [
                        'worker_status' => 'unknown',
                        'reason' => 'node_process_restarted',
                        'observed_at' => time(),
                    ];
                    $this->state['auftraege'][$key] = $entry;
                    $this->saveState();
                }
            }

            if (
                ($entry['status'] ?? null) === $state
                || ($state === 'completed' && ($entry['status'] ?? null) === 'rejected')
            ) {
                $this->release($job, $entry);
                $this->state['auftraege'][$key] = $entry;
            } else {
                $this->state['auftraege'][$key] = $entry;
            }
        }

        return $busy;
    }

    public function release_pending(): void
    {
        foreach (($this->state['auftraege'] ?? []) as $key => $entry) {
            if (
                is_array($entry)
                && in_array($entry['status'] ?? null, ['completed', 'rejected', 'failed'], true)
                && is_array($entry['job'] ?? null)
            ) {
                $this->release($entry['job'], $entry);
                $this->state['auftraege'][$key] = $entry;
            }
        }
    }

    public function reject(array $job, $reason): void
    {
        $key = $job['source_sha256'] . ':' . $job['target_language'];
        $entry = $this->state['auftraege'][$key] ?? null;
        if (!is_array($entry) || ($entry['status'] ?? null) !== 'completed') {
            return;
        }

        if (($entry['job']['attempt_id'] ?? null) !== ($job['attempt_id'] ?? null)) {
            throw new TransportUnresolved('rejected attempt identity mismatch');
        }

        $entry['status'] = 'rejected';
        $entry['validation_error'] = substr((string) $reason, 0, 500);
        $this->state['auftraege'][$key] = $entry;
        $this->saveState();
    }

    private function uuid4(): string
    {
        $bytes = random_bytes(16);
        $bytes[6] = chr((ord($bytes[6]) & 0x0f) | 0x40);
        $bytes[8] = chr((ord($bytes[8]) & 0x3f) | 0x80);
        $hex = bin2hex($bytes);

        return sprintf(
            '%s-%s-%s-%s-%s',
            substr($hex, 0, 8),
            substr($hex, 8, 4),
            substr($hex, 12, 4),
            substr($hex, 16, 4),
            substr($hex, 20, 12)
        );
    }

    public function __invoke(array &$job)
    {
        if (
            empty($job['source_sha256'])
            || empty($job['target_language'])
            || empty($job['selected_device_id'])
        ) {
            throw new InvalidArgumentException('missing source identity');
        }

        $key = $job['source_sha256'] . ':' . $job['target_language'];
        if (!isset($this->state['auftraege']) || !is_array($this->state['auftraege'])) {
            $this->state['auftraege'] = [];
        }

        $entries =& $this->state['auftraege'];
        $entry = $entries[$key] ?? null;

        // A terminal worker failure may advance to a different explicit
        // model phase after release. Unknown/in-flight attempts never do.
        $nextPhase = function_exists('can_retry_failed')
            ? can_retry_failed($entry, $job['model_phase'] ?? null)
            : false;
        $authorizedMissing = is_array($entry) && ($entry['status'] ?? null) === 'retry_authorized_missing';

        if (
            is_array($entry)
            && (($entry['status'] ?? null) === 'rejected' || $nextPhase || $authorizedMissing)
        ) {
            if (!$authorizedMissing) {
                $previousJob = $entry['job'];
                $this->release($previousJob, $entry);
                if (empty($entry['released'])) {
                    throw new TransportUnresolved('previous attempt release is unresolved');
                }
            }

            $previous = $entry;
            $original = array_merge($job, ['attempt_id' => $this->uuid4()]);
            $previousAttempts = $previous['previous_attempts'] ?? [];
            $previousAttempts[] = [
                'job_id' => $previous['job']['job_id'] ?? null,
                'attempt_id' => $previous['job']['attempt_id'] ?? null,
                'selected_node' => $previous['job']['selected_node'] ?? null,
                'status' => $previous['status'] ?? null,
                'model_phase' => $previous['job']['model_phase'] ?? null,
                'validation_error' => $previous['validation_error'] ?? null,
                'reconciliation' => $previous['reconciliation'] ?? null,
            ];
            $entry = [
                'job' => $original,
                'status' => 'submitted',
                'previous_attempts' => $previousAttempts,
            ];
            $entries[$key] = $entry;
            $this->saveState();
            $fresh = true;
        } else {
            $fresh = $entry === null;
        }

        if ($entry === null) {
            $original = array_merge($job, ['attempt_id' => $this->uuid4()]);
            $entry = [
                'job' => $original,
                'status' => 'submitted',
            ];
            $entries[$key] = $entry;
            // If this write fails there must be no remote submission.
            $this->saveState();
        }

        $original = $entry['job'];
        // The dispatcher verifies the job object after transport returns.
        $job = array_merge($job, $original);

        if (!empty($entry['released']) && ($entry['status'] ?? null) === 'unknown') {
            throw new TransportUnresolved('attempt requires reconciliation');
        }

        if (array_key_exists('response', $entry) && $entry['response'] !== null) {
            $this->release($original, $entry);
            $entries[$key] = $entry;
            return $entry['response'];
        }

        if (($entry['status'] ?? null) === 'failed') {
            throw new TransportUnresolved('attempt requires reconciliation');
        }

        $status = null;
        if ($fresh) {
            try {
                $status = $this->request(
                    $original['selected_node'],
                    ['operation' => 'execute', 'job' => $original],
                    $original['selected_device_id']
                );
            } catch (TransportUnresolved $error) {
                // The request may have been accepted. Query, never resend.
            }
        }

        $deadline = ($this->clock)() + $this->timeout;
        while (true) {
            if ($status === null) {
                $status = $this->request(
                    $original['selected_node'],
                    [
                        'operation' => 'status',
                        'job_id' => $original['job_id'],
                        'attempt_id' => $original['attempt_id'],
                    ],
                    $original['selected_device_id']
                );
            }

            if (!is_array($status)) {
                throw new TransportUnresolved('attempt is not known by the node');
            }

            foreach (['job_id', 'attempt_id', 'selected_node', 'target_language'] as $identityKey) {
                if (($status[$identityKey] ?? null) !== ($original[$identityKey] ?? null)) {
                    throw new TransportUnresolved('status identity mismatch');
                }
            }

            $state = $status['status'] ?? null;
            if (in_array($state, ['completed', 'failed', 'unknown'], true)) {
                $result = $this->consumeTerminal($original, $entry, $status);
                $entries[$key] = $entry;
                return $result;
            }

            if ($state !== 'running' || ($this->clock)() >= $deadline) {
                $entries[$key] = $entry;
                throw new TransportUnresolved('attempt is unresolved');
            }

            ($this->sleep)($this->interval);
            $status = null;
        }
    }

    private function consumeTerminal(array $original, array &$entry, array $status)
    {
        $state = $status['status'];

        if ($state === 'completed') {
            $response = $status['response'] ?? null;
            if (
                !is_array($response)
                || ($response['status'] ?? null) !== 'ok'
                || ($response['job_id'] ?? null) !== ($original['job_id'] ?? null)
                || ($response['selected_node'] ?? null) !== ($original['selected_node'] ?? null)
                || ($response['target_language'] ?? null) !== ($original['target_language'] ?? null)
                || !is_string($response['code'] ?? null)
                || trim($response['code']) === ''
            ) {
                throw new TransportUnresolved('invalid translation result');
            }

            $entry['response'] = $response;
            $entry['status'] = 'completed';
            $this->saveState();
            log_diagnostics($original['selected_node'], $response);
            $this->release($original, $entry);
            return $response;
        }

        if ($state === 'failed' || $state === 'unknown') {
            $entry['status'] = $state;
            $entry['failure_reason'] = failure_reason($status);
            $entry['diagnostics'] = safe_diagnostics($status);
            if ($state === 'failed') {
                $entry['failed_at'] = time();
            }

            $this->saveState();
            log_diagnostics($original['selected_node'], $status);

            if ($state === 'failed') {
                $this->release($original, $entry);
            }

            throw new TransportUnresolved('worker_' . $state . ':' . $entry['failure_reason']);
        }

        throw new TransportUnresolved('attempt is unresolved');
    }
}
