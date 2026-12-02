// abstraction-provenance: {"artifact_sha256": "58f49431bcb273d0d41357f644181ebc3dda837b9832e078aa661610eb8b72af", "source_sha256": "e586d4db5d99e8557c494f921bc7b731de30fced80a0edf945027fc98bc1cea0", "target_language": "go"}
// batch_executor.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_executor.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"crypto/sha256"
	"fmt"
)

//go:generate go get github.com/mattn/go-sqlite3

// releaseTerminal releases only after saving the outcome; retry cleanup without resubmitting.
func releaseTerminal(runID, runAttempt int, record map[string]interface{}, transport *Transport) map[string]interface{} {
	status, released := record["status"].(string), record["released"].(bool)
	if (status != "completed" && status != "failed") || released {
		return record
	}
	job := record["job"].(map[string]interface{})
	response, err := transport._request(job["selected_node"].(string), map[string]interface{}{
		"operation":   "release",
		"job_id":      job["job_id"],
		"attempt_id":  job["attempt_id"],
	}, job["selected_device_id"].(string))
	if err != nil {
		return record
	}
	responseMap, ok := response.(map[string]interface{})
	if !ok {
		return record
	}
	if responseMap["status"] == "released" {
		valid := true
		for _, key := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
			if responseMap[key] != job[key] {
				valid = false
				break
			}
		}
		if valid {
			batchState.RecordRelease(runID, runAttempt, job["job_id"].(string), job["attempt_id"].(string))
			return batchState.GetJob(runID, runAttempt, job["job_id"].(string))
		}
	}
	return record
}

// executeOrResume submits once; after an uncertain result query the same node and attempt.
// A caller must first fetch the commit-pinned source, apply secret/content and
// CSS checks, and choose a connected node with the required storage reserve.
// The result is stored on the gateway; publishing it remains the caller's job.
func executeOrResume(runID, runAttempt int, job map[string]interface{}, transport *Transport) map[string]interface{} {
	required := []string{"job_id", "attempt_id", "selected_node", "selected_device_id", "target_language", "source_text", "source_sha256"}
	for _, k := range required {
		val, exists := job[k]
		if !exists {
			panic("incomplete translation job")
		}
		str, ok := val.(string)
		if !ok || str == "" {
			panic("incomplete translation job")
		}
	}
	targetLang, _ := job["target_language"].(string)
	if !contains(LANGUAGES, targetLang) {
		panic("unsupported target language")
	}
	if ver, has := job["source_contract_version"]; has && ver == 2 {
		verify(job)
	} else {
		sourceText, _ := job["source_text"].(string)
		sourceSha256, _ := job["source_sha256"].(string)
		hash := fmt.Sprintf("%x", sha256.Sum256([]byte(sourceText)))
		if hash != sourceSha256 {
			panic("source hash mismatch")
		}
	}
	batchState.RegisterJob(runID, runAttempt, job)
	claimed := batchState.ClaimJob(runID, runAttempt, job["job_id"].(string))
	current := batchState.GetJob(runID, runAttempt, job["job_id"].(string))
	if status, _ := current["status"].(string); status == "completed" || status == "failed" {
		return releaseTerminal(runID, runAttempt, current, transport)
	}
	original := current["job"].(map[string]interface{})
	var operation map[string]interface{}
	if claimed != nil {
		operation = map[string]interface{}{"operation": "execute", "job": original}
	} else {
		operation = map[string]interface{}{
			"operation":  "status",
			"job_id":     original["job_id"],
			"attempt_id": original["attempt_id"],
		}
	}
	response, err := transport._request(original["selected_node"].(string), operation, original["selected_device_id"].(string))
	if err != nil {
		if status, _ := current["status"].(string); status != "unknown" {
			batchState.RecordOutcome(runID, runAttempt, job["job_id"].(string), original["attempt_id"].(string), "unknown", nil)
		}
		return batchState.GetJob(runID, runAttempt, job["job_id"].(string))
	}
	responseMap, ok := response.(map[string]interface{})
	if !ok {
		if status, _ := current["status"].(string); status != "unknown" {
			batchState.RecordOutcome(runID, runAttempt, job["job_id"].(string), original["attempt_id"].(string), "unknown", nil)
		}
		return batchState.GetJob(runID, runAttempt, job["job_id"].(string))
	}
	for _, k := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
		if responseMap[k] != original[k] {
			if status, _ := current["status"].(string); status != "unknown" {
				batchState.RecordOutcome(runID, runAttempt, job["job_id"].(string), original["attempt_id"].(string), "unknown", nil)
			}
			return batchState.GetJob(runID, runAttempt, job["job_id"].(string))
		}
	}
	if status, _ := responseMap["status"].(string); (status == "completed" || status == "failed") {
		reason, _ := responseMap["reason"].(string)
		if !stringStartsWith(reason, "source_correction_") {
			contract, _ := responseMap["diagnostic_contract"].(string)
			var state string
			if contract != "" && contract != "provider-errors-v2" {
				if contract != "" {
					state = "worker_installed_diagnostics_mismatch"
				} else {
					state = "worker_loaded_diagnostics_unverified"
				}
				defer func() {
					_ = recover()
				}()
				dependabotMonitor.Health("gateway_worker_diagnostics", fmt.Sprintf("%d/%d/%s", runID, runAttempt, job["job_id"]), state)
			}
		}
	}
	if status, _ := responseMap["status"].(string); status == "completed" {
		batchState.RecordOutcome(runID, runAttempt, job["job_id"].(string), original["attempt_id"].(string), "completed", responseMap["response"])
	} else if status, _ := responseMap["status"].(string); status == "failed" || status == "unknown" {
		allowedReasons := map[string]bool{
			"provider_multiple_failures": true, "provider_billing": true, "provider_authentication": true,
			"provider_permission": true, "provider_rate_limit": true, "provider_invalid_request": true,
			"provider_model_unavailable": true, "provider_server_error": true, "provider_timeout": true,
			"provider_transport": true, "provider_invalid_response": true, "provider_http_error": true,
			"provider_response_too_large": true, "provider_invalid_json": true, "provider_missing_fields": true,
			"provider_incomplete_finish": true, "provider_empty_content": true, "worker_failed": true,
			"worker_input_or_system": true, "worker_invalid_response": true, "worker_spawn_error": true,
			"worker_response_too_large": true, "worker_exit_nonzero": true, "worker_invalid_job": true,
			"worker_node_mismatch": true, "worker_credential_missing": true, "worker_invalid_settings": true,
			"provider_usage_limit": true, "worker_installed_diagnostics_mismatch": true,
			"worker_loaded_diagnostics_unverified": true, "source_correction_unsupported": true,
			"source_correction_source_hash_mismatch": true, "source_correction_corrected_hash_mismatch": true,
			"source_correction_rejected": true,
		}
		reason, _ := responseMap["reason"].(string)
		if !allowedReasons[reason] {
			reason = "worker_unclassified"
		}
		dependabotMonitor.Health("gateway_worker", fmt.Sprintf("%d/%d/%s", runID, runAttempt, job["job_id"]), reason)
		batchState.RecordOutcome(runID, runAttempt, job["job_id"].(string), original["attempt_id"].(string), status, nil)
	}
	current = batchState.GetJob(runID, runAttempt, job["job_id"].(string))
	return releaseTerminal(runID, runAttempt, current, transport)
}

func contains(slice []string, item string) bool {
	for _, s := range slice {
		if s == item {
			return true
		}
	}
	return false
}

func stringStartsWith(s, prefix string) bool {
	return len(s) >= len(prefix) && s[:len(prefix)] == prefix
}
