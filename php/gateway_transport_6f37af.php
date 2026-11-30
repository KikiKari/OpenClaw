<?php
// abstraction-provenance: {"artifact_sha256": "1e9cc6264656250f27e63b0ac157a110e7ef13b47e0ca6a44b8cc1587892d6e9", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "php"}
// gateway_transport.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py
/**
 * Gateway-authenticated transport with manager-owned attempt records.
 *
 * An attempt is saved before submission. If its outcome is uncertain, subsequent
 * calls only query the same node and attempt; they do not submit it again.
 */

class TransportUnresolved extends RuntimeException {}

define('FAILURE_REASONS', [
    'provider_billing', 'provider_authentication', 'provider_permission',
    'provider_rate_limit', 'provider_invalid_request', 'provider_model_unavailable', 'provider_server_error',
    'provider_timeout', 'provider_transport', 'provider_invalid_response', 'provider_http_error',
    'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields',
    'provider_incomplete_finish', 'provider_empty_content', 'provider_usage_limit',
    'worker_failed', 'worker_input_or_system', 'worker_invalid_job', 'worker_node_mismatch',
    'worker_credential_missing', 'worker_invalid_settings', 'worker_response_too_large', 'worker_exit_nonzero',
    'worker_unavailable', 'worker_job_already_admitted', 'worker_capacity', 'node_process_restarted',
    'worker_invalid_response', 'source_correction_unsupported', 'source_correction_source_hash_mismatch',
    'source_correction_corrected_hash_mismatch', 'source_correction_rejected'
]);

function failure_reason($status) {
    $reason = is_array($status) ? ($status['reason'] ?? null) : null;
    return (is_string($reason) && in_array($reason, FAILURE_REASONS)) ? $reason : 'unspecified';
}

function safe_diagnostics($status) {
    $raw = is_array($status) ? ($status['diagnostics'] ?? []) : [];
    if (!is_array($raw)) return [];
    $result = [];
    foreach (array_slice($raw, 0, 48) as $item) {
        if (!is_array($item)) continue;
        $model = $item['model'] ?? null;
        $provider = $item['provider'] ?? null;
        $reason = $item['reason'] ?? null;
        if (!is_string($model) || !preg_match('/^[A-Za-z0-9_.:\/-]{1,160}$/', $model) ||
            !in_array($provider, ['openai', 'openrouter', 'ollama', 'docker']) || 
            !in_array($reason, FAILURE_REASONS)) {
            continue;
        }
        $detail = ['model' => $model, 'provider' => $provider, 'reason' => $reason];
        $code = $item['http_status'] ?? null;
        if (is_int($code) && $code >= 100 && $code <= 599) {
            $detail['http_status'] = $code;
        }
        $result[] = $detail;
    }
    return $result;
}

function log_diagnostics($node, $status) {
    if (!in_array($node, ['node1', 'node2', 'node3', 'node4', 'node5', 'node6'])) return;
    foreach (safe_diagnostics($status) as $item) {
        error_log(sprintf(
            'provider_detail node=%s model=%s provider=%s reason=%s http=%s',
            $node,
            $item['model'],
            $item['provider'],
            $item['reason'],
            $item['http_status'] ?? 0
        ));
    }
}

function gateway_token() {
    $token = trim($_ENV['OPENCLAW_GATEWAY_TOKEN'] ?? '');
    if ($token) {
        return $token;
    }
    
    $configPath = $_ENV['OPENCLAW_CONFIG_PATH'] ?? null;
    if (!$configPath) {
        $home = $_SERVER['HOME'] ?? ($_SERVER['USERPROFILE'] ?? '/tmp');
        $configPath = $home . '/.openclaw/openclaw.json';
    }
    
    if (!file_exists($configPath)) {
        return '';
    }
    
    try {
        $content = file_get_contents($configPath);
        if ($content === false) return '';
        $config = json_decode($content, true);
        if (!is_array($config)) return '';
        $token = $config['gateway']['auth']['token'] ?? '';
    } catch (Exception $e) {
        return '';
    }
    
    return is_string($token) && !str_starts_with($token, '${') ? trim($token) : '';
}

class GatewayTransport {
    private $state;
    private $save;
    private $url;
    private $token;
    private $timeout;
    private $interval;
    private $opener;
    private $clock;
    private $sleep;

    public function __construct($state, $save, $url, $token, $options = []) {
        $timeout = $options['timeout'] ?? 3900;
        $interval = $options['interval'] ?? 3;
        $this->opener = $options['opener'] ?? null;
        $this->clock = $options['clock'] ?? function() { return microtime(true); };
        $this->sleep = $options['sleep'] ?? function($seconds) { sleep($seconds); };

        $parsed = parse_url($url);
        if (!isset($parsed['scheme']) || !isset($parsed['host']) || 
            !in_array($parsed['scheme'], ['http', 'https'])) {
            throw new InvalidArgumentException('invalid Gateway URL');
        }
        if ($parsed['scheme'] === 'http' && !in_array($parsed['host'], ['127.0.0.1', 'localhost', '::1'])) {
            throw new InvalidArgumentException('unencrypted Gateway must use loopback');
        }
        if (!trim($token) || $timeout <= 0 || $interval <= 0) {
            throw new InvalidArgumentException('Gateway token and positive timeouts required');
        }
        
        $this->state = $state;
        $this->save = $save;
        $this->url = $url;
        $this->token = trim($token);
        $this->timeout = $timeout;
        $this->interval = $interval;
    }

    private function _request($node, $request, $device_id = null) {
        $payload_data = [
            'node' => $node,
            'device_id' => $device_id,
            'request' => $request
        ];
        $payload = json_encode($payload_data, JSON_UNESCAPED_UNICODE);
        
        $context_options = [
            'http' => [
                'method' => 'POST',
                'header' => [
                    'Authorization: Bearer ' . $this->token,
                    'Content-Type: application/json',
                    'Content-Length: ' . strlen($payload)
                ],
                'timeout' => ($node === 'node4') ? 150 : 40,
                'content' => $payload
            ]
        ];
        
        $context = stream_context_create($context_options);
        
        try {
            $raw = file_get_contents($this->url, false, $context);
            if ($raw === false) {
                throw new TransportUnresolved('Gateway request failed');
            }
            
            if (strlen($raw) > 4000000) {
                throw new InvalidArgumentException('response too large');
            }
            
            $data = json_decode($raw, true);
            if (!is_array($data) || !isset($data['result'])) {
                throw new InvalidArgumentException('invalid gateway response');
            }
            
            if ($device_id !== null && ($data['device_id'] ?? null) !== $device_id) {
                throw new InvalidArgumentException('gateway device identity mismatch');
            }
            
            return $data['result'];
        } catch (Exception $error) {
            throw new TransportUnresolved('Gateway request failed', 0, $error);
        }
    }

    public function available() {
        $result = $this->_request('node1', ['operation' => 'availability']);
        if (!is_array($result)) {
            throw new TransportUnresolved('invalid node availability');
        }
        return $result;
    }

    private function _release($original, &$entry) {
        if (!empty($entry['released'])) {
            return;
        }
        
        try {
            $result = $this->_request(
                $original['selected_node'], 
                [
                    'operation' => 'release',
                    'job_id' => $original['job_id'], 
                    'attempt_id' => $original['attempt_id']
                ], 
                $original['selected_device_id']
            );
        } catch (TransportUnresolved $e) {
            return; // Retry cleanup later; the result is durable in manager state.
        }
        
        if (is_array($result) && 
            ($result['status'] ?? null) === 'released' &&
            isset($result['job_id']) && $result['job_id'] === $original['job_id'] &&
            isset($result['attempt_id']) && $result['attempt_id'] === $original['attempt_id'] &&
            isset($result['selected_node']) && $result['selected_node'] === $original['selected_node'] &&
            isset($result['target_language']) && $result['target_language'] === $original['target_language']) {
            
            $entry['released'] = true;
            call_user_func($this->save, $this->state);
        }
    }

    public function release_pending() {
        $auftraege = $this->state['auftraege'] ?? [];
        foreach ($auftraege as &$entry) {
            if (is_array($entry) && 
                in_array($entry['status'] ?? '', ['completed', 'rejected', 'failed']) &&
                is_array($entry['job'] ?? null)) {
                $this->_release($entry['job'], $entry);
            }
        }
    }

    public function reject($job, $reason) {
        if (empty($job['source_sha256']) || empty($job['target_language'])) {
            return;
        }
        
        $key = $job['source_sha256'] . ':' . $job['target_language'];
        $entry = $this->state['auftraege'][$key] ?? null;
        
        if (!is_array($entry) || ($entry['status'] ?? null) !== 'completed') {
            return;
        }
        
        if (($entry['job']['attempt_id'] ?? null) !== ($job['attempt_id'] ?? null)) {
            throw new TransportUnresolved('rejected attempt identity mismatch');
        }
        
        $entry['status'] = 'rejected';
        $entry['validation_error'] = substr(strval($reason), 0, 500);
        call_user_func($this->save, $this->state);
    }

    public function __invoke($job) {
        if (empty($job['source_sha256']) || empty($job['target_language']) || empty($job['selected_device_id'])) {
            throw new InvalidArgumentException('missing source identity');
        }
        
        $key = $job['source_sha256'] . ':' . $job['target_language'];
        if (!isset($this->state['auftraege'])) {
            $this->state['auftraege'] = [];
        }
        $entries = &$this->state['auftraege'];
        $entry = $entries[$key] ?? null;
        
        // A terminal worker failure may advance to a *different* explicit
        // model phase after release. Unknown/in-flight attempts never do.
        $next_phase = $this->can_retry_failed($entry, $job['model_phase'] ?? null);
        
        if (is_array($entry) && (($entry['status'] ?? null) === 'rejected' || $next_phase)) {
            $this->_release($entry['job'], $entry);
            if (empty($entry['released'])) {
                throw new TransportUnresolved('previous attempt release is unresolved');
            }
            
            $previous = $entry;
            $original = array_merge($job, ['attempt_id' => $this->generate_uuid()]);
            $entry = [
                'job' => $original,
                'status' => 'submitted',
                'previous_attempts' => array_merge(
                    $previous['previous_attempts'] ?? [],
                    [[
                        'job_id' => $previous['job']['job_id'] ?? null,
                        'attempt_id' => $previous['job']['attempt_id'] ?? null,
                        'selected_node' => $previous['job']['selected_node'] ?? null,
                        'status' => $previous['status'] ?? null,
                        'model_phase' => $previous['job']['model_phase'] ?? null,
                        'validation_error' => $previous['validation_error'] ?? null,
                    ]]
                )
            ];
            $entries[$key] = $entry;
            call_user_func($this->save, $this->state);
            $fresh = true;
        } else {
            $fresh = $entry === null;
        }
        
        if ($entry === null) {
            $original = array_merge($job, ['attempt_id' => $this->generate_uuid()]);
            $entry = ['job' => $original, 'status' => 'submitted'];
            $entries[$key] = $entry;
            // If this write fails there must be no remote submission.
            call_user_func($this->save, $this->state);
        }
        
        $original = $entry['job'];
        // The dispatcher verifies the job object after transport returns.
        $job = array_merge($job, $original);
        
        if (isset($entry['response'])) {
            $this->_release($original, $entry);
            return $entry['response'];
        }
        
        if (($entry['status'] ?? null) === 'failed') {
            throw new TransportUnresolved('attempt requires reconciliation');
        }
        
        $status = null;
        if ($fresh) {
            try {
                $status = $this->_request(
                    $original['selected_node'], 
                    ['operation' => 'execute', 'job' => $original],
                    $original['selected_device_id']
                );
            } catch (TransportUnresolved $e) {
                // The request may have been accepted. Query, never resend.
            }
        }
        
        $deadline = call_user_func($this->clock) + $this->timeout;
        while (true) {
            if ($status === null) {
                $status = $this->_request(
                    $original['selected_node'], 
                    [
                        'operation' => 'status',
                        'job_id' => $original['job_id'], 
                        'attempt_id' => $original['attempt_id']
                    ], 
                    $original['selected_device_id']
                );
            }
            
            if (!is_array($status)) {
                throw new TransportUnresolved('attempt is not known by the node');
            }
            
            if (($status['job_id'] ?? null) !== $original['job_id'] ||
                ($status['attempt_id'] ?? null) !== $original['attempt_id'] ||
                ($status['selected_node'] ?? null) !== $original['selected_node'] ||
                ($status['target_language'] ?? null) !== $original['target_language']) {
                throw new TransportUnresolved('status identity mismatch');
            }
            
            $state = $status['status'] ?? null;
            if ($state === 'completed') {
                $response = $status['response'] ?? null;
                if (!is_array($response) || 
                    ($response['status'] ?? null) !== 'ok' ||
                    ($response['job_id'] ?? null) !== $original['job_id'] ||
                    ($response['selected_node'] ?? null) !== $original['selected_node'] ||
                    ($response['target_language'] ?? null) !== $original['target_language'] ||
                    !is_string($response['code'] ?? null) || 
                    !trim($response['code'])) {
                    throw new TransportUnresolved('invalid translation result');
                }
                
                $entry['response'] = $response;
                $entry['status'] = 'completed';
                call_user_func($this->save, $this->state);
                log_diagnostics($original['selected_node'], $response);
                $this->_release($original, $entry);
                return $response;
            }
            
            if (in_array($state, ['failed', 'unknown'])) {
                $entry['status'] = $state;
                $entry['failure_reason'] = failure_reason($status);
                $entry['diagnostics'] = safe_diagnostics($status);
                if ($state === 'failed') {
                    $entry['failed_at'] = time();
                }
                call_user_func($this->save, $this->state);
                log_diagnostics($original['selected_node'], $status);
                if ($state === 'failed') {
                    $this->_release($original, $entry);
                }
                throw new TransportUnresolved('worker_' . $state . ':' . $entry['failure_reason']);
            }
            
            if ($state !== 'running' || call_user_func($this->clock) >= $deadline) {
                throw new TransportUnresolved('attempt is unresolved');
            }
            
            call_user_func($this->sleep, $this->interval);
            $status = null;
        }
    }

    private function can_retry_failed($entry, $model_phase) {
        // This would need to be implemented based on your model_phases logic
        // For now returning false as placeholder
        return false;
    }

    private function generate_uuid() {
        return sprintf('%04x%04x-%04x-%04x-%04x-%04x%04x%04x',
            mt_rand(0, 0xffff), mt_rand(0, 0xffff),
            mt_rand(0, 0xffff),
            mt_rand(0, 0x0fff) | 0x4000,
            mt_rand(0, 0x3fff) | 0x8000,
            mt_rand(0, 0xffff), mt_rand(0, 0xffff), mt_rand(0, 0xffff)
        );
    }
}
