// abstraction-provenance: {"artifact_sha256": "7168ad7b0aca84d0a5411b71bb96c5aadaa48867fcb54f7ee21a6c239b091b7c", "source_sha256": "f33feebe4dabe04351b324235b781146d07d5be8d440981249c7bee83dc6d768", "target_language": "go"}
// batch_results.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_results.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"strings"
)

// canonical serializes a value to a canonical JSON byte representation
func canonical(value interface{}) ([]byte, error) {
	data, err := json.Marshal(value)
	if err != nil {
		return nil, err
	}
	
	// Normalize JSON by parsing and re-serializing with sorted keys
	var normalized interface{}
	if err := json.Unmarshal(data, &normalized); err != nil {
		return nil, err
	}
	
	// Marshal with sorted keys and no extra whitespace
	normalizedJSON, err := json.Marshal(normalized)
	if err != nil {
		return nil, err
	}
	
	return normalizedJSON, nil
}

// build serializes terminal results; incomplete batches must stay pending
func build(manifest map[string]interface{}, records []interface{}) ([]byte, error) {
	jobs, ok := manifest["jobs"].([]interface{})
	if !ok {
		return nil, fmt.Errorf("invalid manifest jobs format")
	}
	
	count, ok := manifest["count"].(float64)
	if !ok {
		return nil, fmt.Errorf("invalid manifest count format")
	}
	
	if len(jobs) != int(count) {
		return nil, fmt.Errorf("job count mismatch in manifest")
	}
	
	if len(records) != len(jobs) {
		return nil, fmt.Errorf("batch result count mismatch")
	}
	
	var outputs []map[string]interface{}
	
	for i, job := range jobs {
		request, ok := job.(map[string]interface{})
		if !ok {
			return nil, fmt.Errorf("invalid job request format")
		}
		
		record, ok := records[i].(map[string]interface{})
		if !ok {
			return nil, fmt.Errorf("batch has unresolved jobs")
		}
		
		status, ok := record["status"].(string)
		if !ok || (status != "completed" && status != "failed") {
			return nil, fmt.Errorf("batch has unresolved jobs")
		}
		
		released, ok := record["released"].(bool)
		if !ok || released != true {
			return nil, fmt.Errorf("batch has unconfirmed releases")
		}
		
		jobData, ok := record["job"].(map[string]interface{})
		if !ok {
			jobData = make(map[string]interface{})
		}
		
		requiredKeys := []string{"job_id", "source_sha256", "source_language", "target_language"}
		for _, key := range requiredKeys {
			if jobData[key] != request[key] {
				return nil, fmt.Errorf("result does not match request")
			}
		}
		
		entry := map[string]interface{}{
			"job_id":          request["job_id"],
			"source_sha256":   request["source_sha256"],
			"target_language": request["target_language"],
			"status":          record["status"],
		}
		
		if status == "completed" {
			result, ok := record["result"].(map[string]interface{})
			if !ok {
				result = make(map[string]interface{})
			}
			
			code, ok := result["code"].(string)
			if !ok || strings.TrimSpace(code) == "" {
				return nil, fmt.Errorf("invalid node result")
			}
			
			resultStatus, _ := result["status"].(string)
			if resultStatus != "ok" {
				return nil, fmt.Errorf("invalid node result")
			}
			
			requiredResultKeys := []string{"job_id", "target_language", "selected_node"}
			for _, key := range requiredResultKeys {
				if result[key] != jobData[key] {
					return nil, fmt.Errorf("invalid node result")
				}
			}
			
			hash := sha256.Sum256([]byte(code))
			entry["code"] = code
			entry["code_sha256"] = fmt.Sprintf("%x", hash)
			entry["selected_node"] = jobData["selected_node"]
			entry["attempt_id"] = jobData["attempt_id"]
		}
		
		outputs = append(outputs, entry)
	}
	
	value := map[string]interface{}{
		"version":      1,
		"run_id":       manifest["run_id"],
		"run_attempt":  manifest["run_attempt"],
		"workflow_sha": manifest["workflow_sha"],
		"results":      outputs,
	}
	
	return canonical(value)
}

// verify checks run, job identity and content hashes before runner validation
func verify(data []byte, manifest map[string]interface{}) (map[string]interface{}, error) {
	if len(data) > 100*1024*1024 {
		return nil, fmt.Errorf("invalid result envelope size")
	}
	
	jobs, ok := manifest["jobs"].([]interface{})
	if !ok {
		return nil, fmt.Errorf("invalid manifest jobs format")
	}
	
	count, ok := manifest["count"].(float64)
	if !ok {
		return nil, fmt.Errorf("invalid manifest count format")
	}
	
	if len(jobs) != int(count) {
		return nil, fmt.Errorf("job count mismatch in manifest")
	}
	
	var value map[string]interface{}
	if err := json.Unmarshal(data, &value); err != nil {
		return nil, fmt.Errorf("invalid result envelope")
	}
	
	requiredKeys := []string{"version", "run_id", "run_attempt", "workflow_sha", "results"}
	if len(value) != len(requiredKeys) {
		return nil, fmt.Errorf("invalid result envelope")
	}
	
	for _, key := range requiredKeys {
		if _, exists := value[key]; !exists {
			return nil, fmt.Errorf("invalid result envelope")
		}
	}
	
	version, ok := value["version"].(float64)
	if !ok || version != 1 {
		return nil, fmt.Errorf("result run mismatch")
	}
	
	requiredManifestKeys := []string{"run_id", "run_attempt", "workflow_sha"}
	for _, key := range requiredManifestKeys {
		if value[key] != manifest[key] {
			return nil, fmt.Errorf("result run mismatch")
		}
	}
	
	results, ok := value["results"].([]interface{})
	if !ok || len(results) != len(jobs) {
		return nil, fmt.Errorf("result count mismatch")
	}
	
	for i, job := range jobs {
		expected, ok := job.(map[string]interface{})
		if !ok {
			return nil, fmt.Errorf("invalid job format")
		}
		
		actual, ok := results[i].(map[string]interface{})
		if !ok {
			return nil, fmt.Errorf("invalid result format")
		}
		
		requiredActualKeys := []string{"job_id", "source_sha256", "target_language"}
		for _, key := range requiredActualKeys {
			if actual[key] != expected[key] {
				return nil, fmt.Errorf("result identity mismatch")
			}
		}
		
		status, ok := actual["status"].(string)
		if !ok {
			return nil, fmt.Errorf("nonterminal result")
		}
		
		if status == "failed" {
			if len(actual) != 4 { // job_id, source_sha256, target_language, status
				return nil, fmt.Errorf("invalid failed result")
			}
		} else if status == "completed" {
			if len(actual) != 8 { // job_id, source_sha256, target_language, status, code, code_sha256, selected_node, attempt_id
				return nil, fmt.Errorf("invalid completed result")
			}
			
			code, ok := actual["code"].(string)
			if !ok || strings.TrimSpace(code) == "" {
				return nil, fmt.Errorf("invalid result content")
			}
			
			codeSha256, ok := actual["code_sha256"].(string)
			if !ok {
				return nil, fmt.Errorf("invalid result content")
			}
			
			hash := sha256.Sum256([]byte(code))
			if fmt.Sprintf("%x", hash) != codeSha256 {
				return nil, fmt.Errorf("invalid result content")
			}
			
			selectedNode, ok := actual["selected_node"].(string)
			if !ok || selectedNode == "" {
				return nil, fmt.Errorf("invalid result content")
			}
			
			attemptID, ok := actual["attempt_id"].(string)
			if !ok || attemptID == "" {
				return nil, fmt.Errorf("invalid result content")
			}
		} else {
			return nil, fmt.Errorf("nonterminal result")
		}
	}
	
	return value, nil
}

func main() {
	// This would be used as a library, so main is empty
	// but required for valid Go program
}
