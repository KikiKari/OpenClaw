<?php
// abstraction-provenance: {"artifact_sha256": "2e81cd9f5671e59778a9339bb93e152bdb8ce4b42dcbf8bae79850b511003383", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "php"}
// batch_coordinator.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Resume a validated Actions batch without changing node identity on retry.
 */

require_once 'batch_executor.php';
require_once 'batch_preparer.php';
require_once 'batch_state.php';
require_once 'dependabot_monitor.php';
require_once 'observation_queue.php';
require_once 'github_actions_inbox.php';

$_last_rebalance = [];

function rebalance_pending($run_id, $attempt, &$records, $transport, $blocked) {
    global $_last_rebalance;
    
    $now = microtime(true);
    $key = "$run_id/$attempt";
    
    if ($now - ($_last_rebalance[$key] ?? -INF) < 60) return;
    
    $_last_rebalance[$key] = $now;
    
    $pending = array_filter(array_values($records), function($record) {
        return $record['status'] === 'pending';
    });
    
    if (!$pending) return;
    
    try {
        $availability = $transport->available();
        $node_ids = $availability['node_ids'] ?? [];
        
        $manager = load_manager();
        $free = $manager->node_speicherstatus();
        
        $supported = array_filter(['node1','node2','node3','node4','node5','node6'], function($n) use ($blocked, $availability, $node_ids, $manager, $free) {
            return !in_array($n, $blocked) 
                && ($availability[$n] ?? false) === true 
                && isset($node_ids[$n]) 
                && is_string($node_ids[$n]) 
                && $node_ids[$n] 
                && $manager->node_hat_reserve($n, $node_ids[$n], $free);
        });
        
        if (!$supported) {
            health('gateway_batch', "$run_id/$attempt", 'node_pending_no_eligible_target');
            return;
        }
        
        $counts = [];
        foreach ($supported as $node) {
            $counts[$node] = 0;
            foreach ($records as $record) {
                if ($record['status'] === 'pending' && ($record['job']['selected_node'] ?? null) === $node) {
                    $counts[$node]++;
                }
            }
        }
        
        $source_counts = [];
        foreach ($records as $record) {
            $job = $record['job'] ?? [];
            $sha = $job['source_sha256'] ?? null;
            if ($sha) {
                $source_counts[$sha] = ($source_counts[$sha] ?? 0) + 1;
            }
        }
        
        foreach ($pending as &$record) {
            $job = $record['job'];
            $old = $job['selected_node'] ?? null;
            $text = $job['source_text'] ?? null;
            
            if (!is_string($text)) continue;
            
            $weight = strlen(utf8_encode($text)) * ($source_counts[$job['source_sha256'] ?? ''] ?? 1);
            $choices = ['node1','node2','node3','node4','node5','node6'];
            
            $eligible = array_filter($choices, function($node) use ($supported, $job) {
                return in_array($node, $supported) 
                    && (($job['source_contract_version'] ?? 0) != 2 || in_array($node, ['node2','node3','node4','node6']));
            });
            
            if (!$eligible) continue;
            
            $target = array_reduce($eligible, function($a, $b) use ($counts) {
                return $counts[$a] <= $counts[$b] ? $a : $b;
            }, reset($eligible));
            
            $current_valid = $old && in_array($old, $eligible) && ($job['selected_device_id'] ?? null) === ($node_ids[$old] ?? null);
            
            if ($current_valid && ($target === $old || $counts[$old] <= $counts[$target] + 1)) continue;
            
            $moved = reassign_pending($run_id, $attempt, $job['job_id'], $target, $node_ids[$target]);
            
            if ($moved) {
                if (isset($counts[$old])) $counts[$old]--;
                $counts[$target]++;
                $record['job'] = $moved;
            }
        }
    } catch (Exception $e) {
        health('gateway_batch', "$run_id/$attempt", 'node_pending_rebalance_unavailable');
        return;
    }
}

function process($manifest, $token, $transport) {
    validate_jobs($manifest["jobs"], $manifest["count"]);
    register_batch($manifest);
    
    $run_id = $manifest["run_id"];
    $attempt = $manifest["run_attempt"];
    $existing = [];
    $new_items = [];
    
    foreach ($manifest["jobs"] as $item) {
        $record = get_job($run_id, $attempt, $item["job_id"]);
        if ($record === null) {
            $new_items[] = $item;
        } else {
            $original = $record["job"];
            $excluded_reason = $original["excluded_reason"] ?? null;
            if (in_array($excluded_reason, ["source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty"])) {
                health("gateway_worker", "$run_id/$attempt/{$item['job_id']}", $excluded_reason);
            }
            
            $mismatch = false;
            foreach (["source_sha256", "source_language", "target_language"] as $key) {
                if (($original[$key] ?? null) !== ($item[$key] ?? null)) {
                    $mismatch = true;
                    break;
                }
            }
            
            if ($mismatch) {
                throw new Exception("persisted job does not match request");
            }
            
            $existing[$item["job_id"]] = $original;
        }
    }
    
    if ($new_items) {
        $new_manifest = array_merge($manifest, ["jobs" => $new_items]);
        foreach (prepare($new_manifest, $token, $transport) as $job) {
            $excluded_reason = $job["excluded_reason"] ?? null;
            if (in_array($excluded_reason, ["source_contains_credentials", "source_too_large", "source_invalid_utf8", "source_target_ineligible", "source_empty"])) {
                register_excluded($run_id, $attempt, $job);
                health("gateway_worker", "$run_id/$attempt/{$job['job_id']}", $excluded_reason);
            } else {
                register_job($run_id, $attempt, $job);
            }
            $existing[$job["job_id"]] = $job;
        }
    }
    
    $records = [];
    foreach ($manifest["jobs"] as $item) {
        $records[$item["job_id"]] = get_job($run_id, $attempt, $item["job_id"]);
    }
    
    $db = connect();
    init($db);
    
    $failures = $db->query("SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE '$run_id/$attempt/%'")->fetchAll();
    $credit = $db->query("SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'")->fetch();
    
    $blocked = [];
    $billing_latest = [];
    
    foreach ($failures as $failure) {
        list($scope, $reason, $updated_at) = $failure;
        $parts = explode('/', $scope);
        $jid = end($parts);
        
        if (!isset($records[$jid]) || $records[$jid]['status'] !== 'failed') continue;
        
        $node = $records[$jid]['job']['selected_node'] ?? null;
        if (in_array($reason, ['provider_authentication','provider_permission'])) {
            $blocked[] = $node;
        } elseif ($reason === 'provider_billing') {
            $billing_latest[$node] = max($billing_latest[$node] ?? 0, $updated_at ?: 0);
        }
    }
    
    $now = time();
    $credit_fresh = $credit && $credit[0] === 'ok' && 0 <= $now-$credit[1] && $now-$credit[1] <= 900;
    $recovering = [];
    
    foreach ($billing_latest as $node => $stamp) {
        if ($credit_fresh && $credit[1] > $stamp && !in_array($node, $blocked)) {
            $recovering[] = $node;
        }
    }
    
    $temp_blocked = [];
    foreach ($billing_latest as $node => $stamp) {
        if (!in_array($node, $recovering)) {
            $temp_blocked[] = $node;
        }
    }
    $blocked = array_unique(array_merge($blocked, $temp_blocked));
    
    if ($recovering) {
        try {
            $recovery_availability = $transport->available();
            $recovery_ids = $recovery_availability['node_ids'] ?? [];
            $manager = load_manager();
            $recovery_space = $manager->node_speicherstatus();
            
            foreach ($recovering as $node) {
                $device = $recovery_ids[$node] ?? null;
                $has_invalid_pending = false;
                
                foreach ($records as $record) {
                    if ($record['status'] === 'pending' 
                        && ($record['job']['selected_node'] ?? null) === $node 
                        && ($record['job']['selected_device_id'] ?? null) !== $device) {
                        $has_invalid_pending = true;
                        break;
                    }
                }
                
                if (($recovery_availability[$node] ?? false) !== true 
                    || !is_string($device) 
                    || !$device 
                    || $has_invalid_pending 
                    || !$manager->node_hat_reserve($node, $device, $recovery_space)) {
                    $blocked[] = $node;
                }
            }
        } catch (Exception $e) {
            $blocked = array_unique(array_merge($blocked, $recovering));
        }
    }
    
    if ($blocked) {
        try {
            $availability = $transport->available();
            $node_ids = $availability['node_ids'] ?? [];
            $manager = load_manager();
            $free = $manager->node_speicherstatus();
            
            $candidates = array_filter(['node1','node2','node3','node4','node5','node6'], function($n) use ($blocked, $availability, $node_ids, $manager, $free) {
                return !in_array($n, $blocked) 
                    && ($availability[$n] ?? false) === true 
                    && isset($node_ids[$n]) 
                    && is_string($node_ids[$n]) 
                    && $node_ids[$n] 
                    && $manager->node_hat_reserve($n, $node_ids[$n], $free);
            });
            
            $load = [];
            foreach ($candidates as $node) {
                $load[$node] = 0;
                foreach ($records as $record) {
                    if ($record['status'] === 'pending' && ($record['job']['selected_node'] ?? null) === $node) {
                        $load[$node]++;
                    }
                }
            }
            
            $has_blocked_pending = false;
            foreach ($records as $record) {
                if ($record['status'] === 'pending' && in_array($record['job']['selected_node'] ?? null, $blocked)) {
                    $has_blocked_pending = true;
                    break;
                }
            }
            
            if (!$candidates && $has_blocked_pending) {
                health('gateway_batch', "$run_id/$attempt", 'node_pending_no_eligible_target');
            }
            
            foreach ($manifest['jobs'] as $item) {
                $jid = $item['job_id'];
                $record = $records[$jid];
                
                if ($record['status'] !== 'pending' || !in_array($record['job']['selected_node'] ?? null, $blocked)) continue;
                
                $supported = array_filter($candidates, function($node) use ($record) {
                    return ($record['job']['source_contract_version'] ?? 0) != 2 || in_array($node, ['node2','node3','node4','node6']);
                });
                
                if (!$supported) continue;
                
                $node = array_reduce($supported, function($a, $b) use ($load) {
                    return $load[$a] <= $load[$b] ? $a : $b;
                }, reset($supported));
                
                $changed = reassign_pending($run_id, $attempt, $jid, $node, $node_ids[$node]);
                
                if ($changed) {
                    $existing[$jid] = $changed;
                    $records[$jid] = array_merge($record, ['job' => $changed]);
                    $load[$node]++;
                }
            }
        } catch (Exception $e) {
            // Keep blocked pending jobs and retry after the next health check.
        }
    }
    
    rebalance_pending($run_id, $attempt, $records, $transport, $blocked);
    
    foreach ($records as $jid => $record) {
        if ($record['status'] === 'pending') {
            $existing[$jid] = $record['job'];
        }
    }
    
    $groups = [];
    foreach ($manifest["jobs"] as $item) {
        $jid = $item["job_id"];
        if ($records[$jid]["status"] !== "pending" && 
            !(in_array($records[$jid]["status"], ["completed", "failed"]) && !$records[$jid]["released"])) {
            $node = $records[$jid]["job"]["selected_node"];
            if (!isset($groups[$node])) {
                $groups[$node] = [];
            }
            $groups[$node][] = $jid;
        }
    }
    
    if ($groups) {
        foreach ($groups as $ids) {
            foreach ($ids as $jid) {
                $records[$jid] = execute_or_resume($run_id, $attempt, $existing[$jid], $transport);
            }
        }
    }
    
    $busy = $blocked;
    foreach ($records as $record) {
        if (in_array($record["status"], ["submitted", "unknown"]) || 
            (in_array($record["status"], ["completed", "failed"]) && !$record["released"])) {
            $busy[] = $record["job"]["selected_node"];
        }
    }
    $busy = array_unique($busy);
    
    $candidates = [];
    foreach ($manifest["jobs"] as $item) {
        $jid = $item["job_id"];
        if ($records[$jid]["status"] !== "pending") {
            continue;
        }
        $node = $records[$jid]["job"]["selected_node"];
        if (in_array($node, $busy)) {
            continue;
        }
        $busy[] = $node;
        $candidates[] = $jid;
    }
    
    if ($candidates) {
        foreach ($candidates as $jid) {
            $records[$jid] = execute_or_resume($run_id, $attempt, $existing[$jid], $transport);
        }
    }
    
    $result = [];
    foreach ($manifest["jobs"] as $item) {
        $result[] = $records[$item["job_id"]];
    }
    
    return $result;
}

?>
