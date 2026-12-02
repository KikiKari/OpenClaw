<?php
// abstraction-provenance: {"artifact_sha256": "fc121645b2f3e4bf1b09c199844c34f43cd1211bbfded519051a5889ec7c0a5c", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "php"}
// batch_executor.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py
/**
 * Execute and resume one persisted translation attempt over the Gateway.
 */

require_once 'batch_state.php';
require_once 'dependabot_monitor.php';
require_once 'github_actions_inbox.php';

class BatchExecutorException extends Exception {}

function release_terminal($run_id, $run_attempt, $record, $transport) {
    /** Release only after saving the outcome; retry cleanup without resubmitting. */
    if (!in_array($record["status"], ["completed", "failed"]) || $record["released"]) {
        return $record;
    }
    $job = $record["job"];
    try {
        $response = $transport->_request($job["selected_node"], [
            "operation" => "release",
            "job_id" => $job["job_id"],
            "attempt_id" => $job["attempt_id"]
        ], $job["selected_device_id"]);
    } catch (Exception $e) {
        return $record;
    }
    if (is_array($response) && isset($response["status"]) && $response["status"] === "released" &&
        isset($response["job_id"]) && $response["job_id"] === $job["job_id"] &&
        isset($response["attempt_id"]) && $response["attempt_id"] === $job["attempt_id"] &&
        isset($response["selected_node"]) && $response["selected_node"] === $job["selected_node"] &&
        isset($response["target_language"]) && $response["target_language"] === $job["target_language"]) {
        batch_state_record_release($run_id, $run_attempt, $job["job_id"], $job["attempt_id"]);
        return batch_state_get_job($run_id, $run_attempt, $job["job_id"]);
    }
    return $record;
}

function execute_or_resume($run_id, $run_attempt, $job, $transport) {
    /**
     * Submit once; after an uncertain result query the same node and attempt.
     *
     * A caller must first fetch the commit-pinned source, apply secret/content and
     * CSS checks, and choose a connected node with the required storage reserve.
     * The result is stored on the gateway; publishing it remains the caller's job.
     */
    $required = ["job_id", "attempt_id", "selected_node", "selected_device_id",
                 "target_language", "source_text", "source_sha256"];
    foreach ($required as $key) {
        if (!isset($job[$key]) || !is_string($job[$key]) || !$job[$key]) {
            throw new BatchExecutorException("incomplete translation job");
        }
    }
    
    global $LANGUAGES;
    if (!in_array($job["target_language"], $LANGUAGES)) {
        throw new BatchExecutorException("unsupported target language");
    }
    
    if (isset($job["source_contract_version"]) && $job["source_contract_version"] === 2) {
        // Assuming source_contract_verify function exists
        source_contract_verify($job);
    } elseif (hash('sha256', $job["source_text"]) !== $job["source_sha256"]) {
        throw new BatchExecutorException("source hash mismatch");
    }
    
    batch_state_register_job($run_id, $run_attempt, $job);
    $claimed = batch_state_claim_job($run_id, $run_attempt, $job["job_id"]);
    $current = batch_state_get_job($run_id, $run_attempt, $job["job_id"]);
    
    if (in_array($current["status"], ["completed", "failed"])) {
        return release_terminal($run_id, $run_attempt, $current, $transport);
    }
    
    $original = $current["job"];
    $operation = $claimed !== null ? 
        ["operation" => "execute", "job" => $original] :
        ["operation" => "status", "job_id" => $original["job_id"], "attempt_id" => $original["attempt_id"]];
    
    try {
        $response = $transport->_request($original["selected_node"], $operation, $original["selected_device_id"]);
    } catch (Exception $e) {
        // The execute request may already have reached the node. Never resend.
        if ($current["status"] !== "unknown") {
            batch_state_record_outcome($run_id, $run_attempt, $job["job_id"], $original["attempt_id"], "unknown");
        }
        return batch_state_get_job($run_id, $run_attempt, $job["job_id"]);
    }
    
    if (!is_array($response) ||
        (!isset($response["job_id"]) || $response["job_id"] !== $original["job_id"]) ||
        (!isset($response["attempt_id"]) || $response["attempt_id"] !== $original["attempt_id"]) ||
        (!isset($response["selected_node"]) || $response["selected_node"] !== $original["selected_node"]) ||
        (!isset($response["target_language"]) || $response["target_language"] !== $original["target_language"])) {
        if ($current["status"] !== "unknown") {
            batch_state_record_outcome($run_id, $run_attempt, $job["job_id"], $original["attempt_id"], "unknown");
        }
        return batch_state_get_job($run_id, $run_attempt, $job["job_id"]);
    }
    
    if (in_array($response["status"], ["completed", "failed"]) &&
        (!isset($response["reason"]) || !str_starts_with($response["reason"], "source_correction_"))) {
        $contract = $response["diagnostic_contract"] ?? null;
        if ($contract !== "provider-errors-v2") {
            $state = (is_string($contract) && $contract) ? 
                "worker_installed_diagnostics_mismatch" : 
                "worker_loaded_diagnostics_unverified";
            try {
                dependabot_monitor_health("gateway_worker_diagnostics", "$run_id/$run_attempt/{$job['job_id']}", $state);
            } catch (Exception $e) {
                // Ignore exceptions
            }
        }
    }
    
    if (isset($response["status"]) && $response["status"] === "completed") {
        batch_state_record_outcome(
            $run_id, 
            $run_attempt, 
            $job["job_id"], 
            $original["attempt_id"],
            "completed", 
            $response["response"] ?? null
        );
    } elseif (isset($response["status"]) && in_array($response["status"], ["failed", "unknown"])) {
        $allowed = [
            "provider_multiple_failures", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
            "provider_invalid_request", "provider_model_unavailable", "provider_server_error",
            "provider_timeout", "provider_transport", "provider_invalid_response", "provider_http_error",
            'provider_response_too_large', 'provider_invalid_json', 'provider_missing_fields', 'provider_incomplete_finish', 'provider_empty_content',
            "worker_failed", "worker_input_or_system", "worker_invalid_response", "worker_spawn_error",
            "worker_response_too_large", "worker_exit_nonzero", "worker_invalid_job", "worker_node_mismatch",
            "worker_credential_missing", "worker_invalid_settings", "provider_usage_limit",
            "worker_installed_diagnostics_mismatch", "worker_loaded_diagnostics_unverified",
            "source_correction_unsupported", "source_correction_source_hash_mismatch",
            "source_correction_corrected_hash_mismatch", "source_correction_rejected"
        ];
        
        $reason = in_array($response["reason"] ?? null, $allowed) ? $response["reason"] : "worker_unclassified";
        dependabot_monitor_health("gateway_worker", "$run_id/$run_attempt/{$job['job_id']}", $reason);
        batch_state_record_outcome($run_id, $run_attempt, $job["job_id"], $original["attempt_id"], $response["status"]);
    }
    
    $current = batch_state_get_job($run_id, $run_attempt, $job["job_id"]);
    return release_terminal($run_id, $run_attempt, $current, $transport);
}
?>
