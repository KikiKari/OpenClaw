<?php
// abstraction-provenance: {"artifact_sha256": "bcdce55afa937a3d4a5ef533a2cedc5008b3f92a9f4c8d2087c3737574c66466", "source_sha256": "e843cb0fb721d8a2de8f646cc456a47b5220d369db6dfe06d65785cb0eb2f1a2", "target_language": "php"}
// actions_deadline_watchdog.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_deadline_watchdog.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Cancel only over-age Projects abstraction runs, including queued runs.
 */
const BASE = 'https://api.github.com/repos/KikiKari/Projects/actions';
const WORKFLOW = 'abstraktionen.yml';
const MAX_AGE_SECONDS = 5 * 60 * 60;
const ACTIVE = ['queued', 'in_progress', 'waiting', 'pending'];

function request_json($url, $token, $method = 'GET') {
    $context = stream_context_create([
        'http' => [
            'method' => $method,
            'header' => [
                'Authorization: Bearer ' . $token,
                'Accept: application/vnd.github+json',
                'User-Agent: openclaw-actions-deadline-watchdog'
            ],
            'timeout' => 20,
            'content' => $method === 'POST' ? '' : null
        ]
    ]);
    
    $response = file_get_contents($url, false, $context);
    if ($response === false) {
        throw new Exception('request_failed');
    }
    
    if (strlen($response) > 2000000) {
        throw new Exception('response_too_large');
    }
    
    $data = json_decode($response, true);
    return $data ?: [];
}

function poll($token, $now = null, $request_func = 'request_json') {
    if (!$token) {
        throw new Exception('github_credential_missing');
    }
    
    $now = $now ?: new DateTime('now', new DateTimeZone('UTC'));
    $seen = [];
    $outcomes = [];
    
    foreach (ACTIVE as $status) {
        for ($page = 1; $page <= 100; $page++) {
            $data = $request_func(BASE . "/workflows/" . WORKFLOW . "/runs?status=" . $status . "&per_page=100&page=" . $page, $token);
            $runs = is_array($data) && isset($data['workflow_runs']) ? $data['workflow_runs'] : null;
            
            if (!is_array($runs)) {
                throw new Exception('invalid_github_response');
            }
            
            foreach ($runs as $run) {
                $rid = $run['id'] ?? null;
                $created = $run['created_at'] ?? null;
                
                if (!is_int($rid) || !is_string($created) || in_array($rid, $seen)) {
                    continue;
                }
                
                $seen[] = $rid;
                
                try {
                    $started = new DateTime($created);
                    if ($started->getTimezone() === false) {
                        continue;
                    }
                } catch (Exception $e) {
                    continue;
                }
                
                $age = $now->getTimestamp() - $started->getTimestamp();
                
                if ($age < MAX_AGE_SECONDS) {
                    if (in_array($status, ['queued', 'waiting', 'pending']) && $age >= 3600) {
                        $outcomes[] = [$rid, 'workflow_queue_wait_long'];
                    }
                    
                    if ($status === 'in_progress') {
                        try {
                            for ($job_page = 1; $job_page <= 100; $job_page++) {
                                $response = $request_func(BASE . "/runs/" . $rid . "/jobs?per_page=100&page=" . $job_page, $token);
                                $jobs = is_array($response) && isset($response['jobs']) ? $response['jobs'] : null;
                                
                                if (!is_array($jobs)) {
                                    throw new Exception('invalid_github_response');
                                }
                                
                                foreach ($jobs as $job) {
                                    $steps = $job['steps'] ?? [];
                                    foreach ($steps as $step) {
                                        if (($step['status'] ?? '') !== 'in_progress' || !isset($step['started_at'])) {
                                            continue;
                                        }
                                        
                                        try {
                                            $when = new DateTime($step['started_at']);
                                            if ($when->getTimezone() === false || ($now->getTimestamp() - $when->getTimestamp()) < 1800) {
                                                continue;
                                            }
                                            
                                            if (($step['name'] ?? '') === 'Gateway-Auftrag vorbereiten') {
                                                $outcomes[] = [$rid, 'workflow_source_preparation_slow'];
                                            } elseif (($step['name'] ?? '') === 'Ergebnis empfangen und pruefen') {
                                                $outcomes[] = [$rid, 'workflow_gateway_result_wait_long'];
                                            }
                                        } catch (Exception $e) {
                                            continue;
                                        }
                                    }
                                }
                                
                                if (count($jobs) < 100) {
                                    break;
                                }
                            }
                        } catch (Exception $e) {
                            $outcomes[] = [$rid, 'watchdog_job_inspection_unavailable'];
                        }
                    }
                    continue;
                }
                
                try {
                    $request_func(BASE . "/runs/" . $rid . "/cancel", $token, 'POST');
                    $outcomes[] = [$rid, $status === 'in_progress' ? 'workflow_run_age_exceeded' : 'workflow_queue_delay_exceeded'];
                } catch (Exception $e) {
                    $outcomes[] = [$rid, strpos($e->getMessage(), 'HTTP/1.1 409') !== false ? 'already_terminal' : 'cancel_failed'];
                }
            }
            
            if (count($runs) < 100) {
                break;
            }
        }
        
        if ($page > 100) {
            throw new Exception('pagination_limit');
        }
    }
    
    return $outcomes;
}

function main() {
    $token = getenv('GITHUB_TOKEN') ?: getenv('GH_TOKEN') ?: getenv('GH_ACCESS_TOKEN') ?: '';
    
    try {
        $outcomes = poll($token);
        foreach ($outcomes as [$rid, $status]) {
            error_log("run=$rid status=$status");
            // dependabot_monitor.health('actions_watchdog', str(rid), status)
        }
        
        // Assuming actions_batch_wakeup.php exists and has a wake function
        if (file_exists('actions_batch_wakeup.php')) {
            include_once 'actions_batch_wakeup.php';
            // $result = wake($token);
            // error_log("batch_wakeup=" . $result);
        }
        
        // dependabot_monitor.health('actions_watchdog', 'global', 'ok')
        return 0;
    } catch (Exception $e) {
        $reason = $e->getMessage();
        if ($reason === 'github_credential_missing' || strpos($e->getMessage(), 'HTTP/1.1 401') !== false || strpos($e->getMessage(), 'HTTP/1.1 403') !== false) {
            $state = 'watchdog_github_auth_unavailable';
        } elseif ($reason === 'invalid_github_response') {
            $state = 'watchdog_github_response_invalid';
        } elseif ($reason === 'pagination_limit') {
            $state = 'watchdog_pagination_incomplete';
        } else {
            $state = 'watchdog_unavailable';
        }
        
        error_log("watchdog_failed state=$state type=" . get_class($e));
        
        try {
            // dependabot_monitor.health('actions_watchdog', 'global', $state)
        } catch (Exception $inner_e) {
            error_log('watchdog_health_unavailable');
        }
        
        return 1;
    }
}

exit(main());
