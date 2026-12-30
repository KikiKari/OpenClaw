<?php
// abstraction-provenance: {"artifact_sha256": "4cdb2578d79cc454cd36d88b1383c710b5424e836816fa078058df311fd5fcb6", "source_sha256": "52d6d1d4069d14384532b4ca2506e00e112ec0ca541ea1bfc373d6236bb45acf", "target_language": "php"}
// gateway_transport.py — portiert nach php
// Quelle: python, Manager: gateway_transport.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
/**
 * Transport authentifié par Gateway avec des tentatives gérées par le manager.
 *
 * Une tentative est enregistrée avant sa soumission. Si son résultat est incertain,
 * les appels suivants interrogent le même nœud et la même tentative sans la soumettre
 * de nouveau.
 */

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
        $code = $item['error_code'] ?? 'unknown';
        $codeKind = is_int($code) ? 'integer' : 'string';

        error_log(sprintf(
            'provider_detail node=%s model=%s provider=%s reason=%s http=%s code=%s error_type=%s code_kind=%s',
            $node,
            $item['model'],
            $item['provider'],
            $item['reason'],
            $item['http_status'] ?? 0,
            (string) $code,
            $item['error_type'] ?? 'unknown',
            $codeKind
        ));
    }
}

function gateway_token(): string
{
    /** Use the local Gateway credential without changing its configuration. */
    $token = trim((string) (getenv('OPENCLAW_GATEWAY_TOKEN') ?: ''));
    if ($token !== '') {
        return $token;
    }

    $configuredPath = getenv('OPENCLAW_CONFIG_PATH');
    $path = $configuredPath !== false && $configuredPath !== ''
        ? $configuredPath
        : rtrim((string) (getenv('HOME') ?: ''), DIRECTORY_SEPARATOR)
            . DIRECTORY_SEPARATOR . '.openclaw' . DIRECTORY_SEPARATOR . 'openclaw.json';

    try {
        $contents = @file_get_contents($path);
        if ($contents === false) {
            return '';
        }

        $config = json_decode($contents, true, 512, JSON_THROW_ON_ERROR);
        $token = $config['gateway']['auth']['token'] ?? null;
    } catch (Throwable $error) {
        return '';
    }

    return is_string($token) && !str_starts_with($token, '${')
        ? trim($token)
        : '';
}

class GatewayTransport
{
    public array $state;
    private $save;
    private string $url;
    private string $token;
    private float $timeout;
    private float $interval;
    private $opener;
    private $clock;
    private $sleep;
    private array $_cursor = [];

    public function __construct(
        array $state,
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
        $host = is_array($parsed) ? ($parsed['host'] ?? null) : null;

        if (!in_array($scheme, ['http', 'https'], true) || !$host) {
            throw new InvalidArgumentException('invalid Gateway URL');
        }
        if (
            $scheme === 'http'
            && !in_array(strtolower(trim($host, '[]')), ['127.0.0.1', 'localhost', '::1'], true)
        ) {
            throw new InvalidArgumentException('unencrypted Gateway must use loopback');
        }
        if (trim($token) === '' || $timeout <= 0 || $interval <= 0) {
            throw new InvalidArgumentException('Gateway token and positive timeouts required');
        }

        $this->state = $state;
        $this->save = $save;
        $this->url = $url;
        $this->token = trim($token);
        $this->timeout = $timeout;
        $this->interval = $interval;
        $this->opener = $opener;
        $this->clock = $clock ?? static fn (): float => microtime(true);
        $this->sleep = $sleep ?? static function (float $seconds): void {
            usleep((int) ($seconds * 1_000_000));
        };
    }

    private function saveState(): void
    {
        ($this->save)($this->state);
    }

    private function request(string $node, array $request, ?string $deviceId = null)
    {
        $payload = json_encode(
            ['node' => $node, 'device_id' => $deviceId, 'request' => $request],
            JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR
        );

        try {
            $timeout = $node === 'node4' ? 150 : 40;
            $headers = [
                'Authorization: Bearer ' . $this->token,
                'Content-Type: application/json',
            ];

            if ($this->opener !== null) {
                $raw = ($this->opener)($this->url, $payload, $headers, $timeout);
                if (is_resource($raw)) {
                    $raw = stream_get_contents($raw, 4_000_001);
                } elseif (is_array($raw) && array_key_exists('body', $raw)) {
                    $raw = $raw['body'];
                }
            } else {
                $context = stream_context_create([
                    'http' => [
                        'method' => 'POST',
                        'header' => implode("\r\n", $headers),
                        'content' => $payload,
                        'timeout' => $timeout,
                        'ignore_errors' => false,
                    ],
                ]);

                $handle = @fopen($this->url, 'rb', false, $context);
                if ($handle === false) {
                    throw new RuntimeException('Gateway request failed');
                }
                try {
                    $raw = stream_get_contents($handle, 4_000_001);
                } finally {
                    fclose($handle);
                }
            }

            if (!is_string($raw)) {
                throw new RuntimeException('invalid Gateway response');
            }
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

        $matches = is_array($result) && ($result['status'] ?? null) === 'released';
        foreach (['job_id', 'attempt_id', 'selected_node', 'target_language'] as $key) {
            if (!$matches || ($result[$key] ?? null) != ($original[$key] ?? null)) {
                $matches = false;
                break;
            }
        }

        if ($matches) {
            $entry['released'] = true;
            $this->saveState();
        }
    }

    public function reconcile_node(string $node, string $device, int $budget = 8): int
    {
        /** Bounded status sweep. Never send execute during recovery. */
        $entries = $this->state['auftraege'] ?? [];
        $candidates = [];

        foreach ($entries as $key => $entry) {
            if (!is_array($entry) || !empty($entry['released'])) {
                continue;
            }

            $job = $entry['job'] ?? [];
            if (!is_array($job)) {
                $job = [];
            }

            if (
                ($job['selected_node'] ?? null) === $node
                && ($job['selected_device_id'] ?? null) === $device
                && in_array($entry['status'] ?? null, ['submitted', 'unknown', 'completed', 'failed', 'rejected'], true)
            ) {
                $candidates[] = ['key' => $key, 'job' => $job];
            }
        }

        // Prefer current work, rotate older attempts without blocking dispatch.
        $candidates = array_reverse($candidates);
        // A retry reuses an existing dictionary key. Its insertion order can be years old.
        $current = $this->state['modellzyklus']['start'] ?? null;
        if ($current !== null) {
            usort($candidates, static function (array $left, array $right) use ($current): int {
                $leftRank = (($left['job']['model_cycle'] ?? null) === $current) ? 0 : 1;
                $rightRank = (($right['job']['model_cycle'] ?? null) === $current) ? 0 : 1;
                return $leftRank <=> $rightRank;
            });
        }

        $old = array_slice($candidates, 4);
        $start = ($this->_cursor[$node] ?? 0) % max(1, count($old));
        $this->_cursor[$node] = $start + max(1, $budget - 4);
        $rotatedOld = count($old) > 0
            ? array_merge(array_slice($old, $start), array_slice($old, 0, $start))
            : [];
        $ordered = array_slice(array_merge(array_slice($candidates, 0, 4), $rotatedOld), 0, $budget);

        $busy = 0;
        foreach ($ordered as $candidate) {
            $key = $candidate['key'];
            $job = $candidate['job'];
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
            if (!is_string($source) || hash('sha256', $source) !== $job['source_sha256']) {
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

            $identityMatches = is_array($status);
            foreach (array_slice($required, 1) as $requiredKey) {
                if (!$identityMatches || ($status[$requiredKey] ?? null) != $job[$requiredKey]) {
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
                if (in_array($this->state['auftraege'][$key]['status'] ?? null, ['completed', 'failed', 'unknown', 'rejected'], true)) {
                    $this->state['auftraege'][$key]['released'] = true;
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

            $entryStatus = $this->state['auftraege'][$key]['status'] ?? null;
            if (in_array($entryStatus, ['submitted', 'unknown'], true)) {
                try {
                    $entry =& $this->state['auftraege'][$key];
                    $this->consume_terminal($job, $entry, $status);
                    unset($entry);
                } catch (TransportUnresolved $error) {
                    unset($entry);
                    if (($this->state['auftraege'][$key]['status'] ?? null) !== $state) {
                        continue;
                    }
                }

                if ($state === 'unknown') {
                    $this->state['auftraege'][$key]['reconciliation'] = [
                        'worker_status' => 'unknown',
                        'reason' => 'node_process_restarted',
                        'observed_at' => microtime(true),
                    ];
                    $this->saveState();
                }
            }

            $entryStatus = $this->state['auftraege'][$key]['status'] ?? null;
            if ($entryStatus === $state || ($state === 'completed' && $entryStatus === 'rejected')) {
                $entry =& $this->state['auftraege'][$key];
                $this->release($job, $entry);
                unset($entry);
            }
        }

        return $busy;
    }

    public function release_pending(): void
    {
        if (!isset($this->state['auftraege']) || !is_array($this->state['auftraege'])) {
            return;
        }

        foreach ($this->state['auftraege'] as &$entry) {
            if (
                is_array($entry)
                && in_array($entry['status'] ?? null, ['completed', 'rejected', 'failed'], true)
                && is_array($entry['job'] ?? null)
            ) {
                $this->release($entry['job'], $entry);
            }
        }
        unset($entry);
    }

    public function reject(array $job, $reason): void
    {
        /** Record a completed response rejected by validation, before retrying it. */
        $key = $job['source_sha256'] . ':' . $job['target_language'];
        if (!isset($this->state['auftraege'][$key]) || !is_array($this->state['auftraege'][$key])) {
            return;
        }

        if (($this->state['auftraege'][$key]['status'] ?? null) !== 'completed') {
            return;
        }
        if (($this->state['auftraege'][$key]['job']['attempt_id'] ?? null) !== ($job['attempt_id'] ?? null)) {
            throw new TransportUnresolved('rejected attempt identity mismatch');
        }

        $this->state['auftraege'][$key]['status'] = 'rejected';
        $this->state['auftraege'][$key]['validation_error'] = substr(self::stringify($reason), 0, 500);
        $this->saveState();
    }

    public function __invoke(array &$job)
    {
        if (empty($job['source_sha256']) || empty($job['target_language']) || empty($job['selected_device_id'])) {
            throw new InvalidArgumentException('missing source identity');
        }

        $key = $job['source_sha256'] . ':' . $job['target_language'];
        if (!isset($this->state['auftraege']) || !is_array($this->state['auftraege'])) {
            $this->state['auftraege'] = [];
        }

        $entryExists = array_key_exists($key, $this->state['auftraege']);
        $entry = $entryExists ? $this->state['auftraege'][$key] : null;
        $phase = $job['model_phase'] ?? null;

        // A terminal worker failure may advance to a different explicit model phase after release.
        // Unknown/in-flight attempts never do.
        $nextPhase = \can_retry_failed($entry, $phase);
        $authorizedMissing = is_array($entry) && ($entry['status'] ?? null) === 'retry_authorized_missing';
        $fresh = false;

        if (is_array($entry) && (
            ($entry['status'] ?? null) === 'rejected'
            || $nextPhase
            || $authorizedMissing
        )) {
            if (!$authorizedMissing) {
                $previousJob = $entry['job'] ?? [];
                if (!is_array($previousJob)) {
                    $previousJob = [];
                }
                $this->release($previousJob, $entry);
                if (empty($entry['released'])) {
                    throw new TransportUnresolved('previous attempt release is unresolved');
                }
            }

            $previous = $entry;
            $original = array_merge($job, ['attempt_id' => self::uuid()]);
            $previousAttempts = $previous['previous_attempts'] ?? [];
            if (!is_array($previousAttempts)) {
                $previousAttempts = [];
            }
            $previousJob = is_array($previous['job'] ?? null) ? $previous['job'] : [];

            $entry = [
                'job' => $original,
                'status' => 'submitted',
                'previous_attempts' => array_merge($previousAttempts, [[
                    'job_id' => $previousJob['job_id'] ?? null,
                    'attempt_id' => $previousJob['attempt_id'] ?? null,
                    'selected_node' => $previousJob['selected_node'] ?? null,
                    'status' => $previous['status'] ?? null,
                    'model_phase' => $previousJob['model_phase'] ?? null,
                    'validation_error' => $previous['validation_error'] ?? null,
                    'reconciliation' => $previous['reconciliation'] ?? null,
                ]]),
            ];
            $this->state['auftraege'][$key] = $entry;
            $this->saveState();
            $fresh = true;
        } else {
            $fresh = !$entryExists;
        }

        if (!is_array($entry)) {
            $original = array_merge($job, ['attempt_id' => self::uuid()]);
            $entry = ['job' => $original, 'status' => 'submitted'];
            $this->state['auftraege'][$key] = $entry;
            // If this write fails there must be no remote submission.
            $this->saveState();
        }

        $original = $this->state['auftraege'][$key]['job'];
        // The dispatcher verifies the job object after transport returns.
        $job = array_merge($job, $original);

        if (!empty($this->state['auftraege'][$key]['released']) && ($this->state['auftraege'][$key]['status'] ?? null) === 'unknown') {
            throw new TransportUnresolved('attempt requires reconciliation');
        }

        if (($this->state['auftraege'][$key]['response'] ?? null) !== null) {
            $entry =& $this->state['auftraege'][$key];
            $this->release($original, $entry);
            unset($entry);
            return $this->state['auftraege'][$key]['response'];
        }

        if (($this->state['auftraege'][$key]['status'] ?? null) === 'failed') {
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
                if (($status[$identityKey] ?? null) != ($original[$identityKey] ?? null)) {
                    throw new TransportUnresolved('status identity mismatch');
                }
            }

            $state = $status['status'] ?? null;
            if (in_array($state, ['completed', 'failed', 'unknown'], true)) {
                $entry =& $this->state['auftraege'][$key];
                $result = $this->consume_terminal($original, $entry, $status);
                unset($entry);
                return $result;
            }

            if ($state !== 'running' || ($this->clock)() >= $deadline) {
                throw new TransportUnresolved('attempt is unresolved');
            }

            ($this->sleep)($this->interval);
            $status = null;
        }
    }

    private function consume_terminal(array $original, array &$entry, array $status)
    {
        $state = $status['status'];

        if ($state === 'completed') {
            $response = $status['response'] ?? null;
            if (
                !is_array($response)
                || ($response['status'] ?? null) !== 'ok'
                || ($response['job_id'] ?? null) != ($original['job_id'] ?? null)
                || ($response['selected_node'] ?? null) != ($original['selected_node'] ?? null)
                || ($response['target_language'] ?? null) != ($original['target_language'] ?? null)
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
                $entry['failed_at'] = microtime(true);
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

    private static function stringify($value): string
    {
        if (is_string($value)) {
            return $value;
        }
        if (is_scalar($value) || $value === null) {
            return (string) $value;
        }
        return json_encode($value, JSON_UNESCAPED_UNICODE | JSON_PARTIAL_OUTPUT_ON_ERROR) ?: '';
    }

    private static function uuid(): string
    {
        $bytes = random_bytes(16);
        $bytes[6] = chr((ord($bytes[6]) & 0x0f) | 0x40);
        $bytes[8] = chr((ord($bytes[8]) & 0x3f) | 0x80);
        $hex = bin2hex($bytes);

        return substr($hex, 0, 8) . '-'
            . substr($hex, 8, 4) . '-'
            . substr($hex, 12, 4) . '-'
            . substr($hex, 16, 4) . '-'
            . substr($hex, 20, 12);
    }
}
