// abstraction-provenance: {"artifact_sha256": "e7ec7a56b64064ea87f5178c5a9c58e8e249b502f58c944b5d96ac76f8934a55", "source_sha256": "8f8a6b0dbd6de6cd3061742d10bee7ff634605d694ceb987db9352d7c390268f", "target_language": "go"}
// actions_batch_service.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/actions_batch_service.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

var (
	SCRIPTS     = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"
	SIGNING_KEY = "/home/openclaw/.ssh/id_ed25519_openclaw_admin"
)

// requestIdentity creates a request identity based on the manifest
func requestIdentity(manifest map[string]interface{}) map[string]interface{} {
	// artifact_id is assigned by GitHub after the runner wrote request.json.
	request := make(map[string]interface{})
	for key, value := range manifest {
		if key != "artifact_id" {
			request[key] = value
		}
	}

	// Create canonical JSON representation
	jsonBytes, _ := json.Marshal(request)
	jsonStr := string(jsonBytes)

	// Sort keys and create canonical form manually since Go's JSON doesn't guarantee order
	keys := make([]string, 0, len(request))
	for k := range request {
		keys = append(keys, k)
	}
	sort.Strings(keys)

	var parts []string
	for _, k := range keys {
		v, _ := json.Marshal(request[k])
		parts = append(parts, fmt.Sprintf(`"%s":%s`, k, string(v)))
	}
	canonicalJSON := "{" + strings.Join(parts, ",") + "}"

	encoded := []byte(canonicalJSON)
	hash := sha256.Sum256(encoded)

	return map[string]interface{}{
		"run_id":        manifest["run_id"],
		"run_attempt":   manifest["run_attempt"],
		"workflow_sha":  manifest["workflow_sha"],
		"request_sha256": hex.EncodeToString(hash[:]),
	}
}

// gatewayTransport simulates the Python gateway_transport function
func gatewayTransport() interface{} {
	// Add SCRIPTS to PATH-like environment variable (GOPATH equivalent)
	paths := strings.Split(os.Getenv("GOPATH"), ":")
	found := false
	for _, path := range paths {
		if path == SCRIPTS {
			found = true
			break
		}
	}
	if !found {
		paths = append([]string{SCRIPTS}, paths...)
		os.Setenv("GOPATH", strings.Join(paths, ":"))
	}

	// In Go we can't dynamically import like in Python, so this would need to be
	// implemented with a proper package import or plugin system
	token := os.Getenv("GATEWAY_TOKEN") // This should come from gateway_token() in Python

	url := os.Getenv("ABSTRACTIONS_GATEWAY_URL")
	if url == "" {
		url = "http://127.0.0.1:18789/plugins/abstractions-transport"
	}

	// Return a mock transport object
	return map[string]interface{}{
		"url":   url,
		"token": token,
	}
}

// tick advances a verified v2 batch; retry an already persisted result first
func tick(manifest map[string]interface{}, token string, transport interface{}, signingKey string) (string, error) {
	// Check if runner_public_key exists
	if _, exists := manifest["runner_public_key"]; !exists {
		return "", fmt.Errorf("request lacks authenticated-result public key")
	}

	runID := manifest["run_id"].(float64)
	attempt := manifest["run_attempt"].(float64)

	// Check if result is queued
	if githubResultOutboxQueued(int64(runID), int64(attempt)) {
		if deliver(int64(runID), int64(attempt), token) {
			return "delivered", nil
		}
		return "delivery_pending", nil
	}

	// Check if signing key file exists
	if _, err := os.Stat(signingKey); os.IsNotExist(err) {
		return "", fmt.Errorf("gateway signing key unavailable")
	}

	// Process batch
	records := batchCoordinatorProcess(manifest, token, transport)
	
	// Check if any record is not completed or failed
	for _, record := range records {
		status := record["status"].(string)
		if status != "completed" && status != "failed" {
			return "running", nil
		}
	}

	// Check if any record is not released
	for _, record := range records {
		released := record["released"].(bool)
		if !released {
			return "cleanup_pending", nil
		}
	}

	// Build payload and seal it
	payload := batchResultsBuild(manifest, records)
	envelope := secureResultChannelSeal(payload, []byte(manifest["runner_public_key"].(string)), requestIdentity(manifest), signingKey)
	
	githubResultOutboxPut(int64(runID), int64(attempt), manifest["workflow_sha"].(string), envelope)

	if deliver(int64(runID), int64(attempt), token) {
		return "delivered", nil
	}
	return "delivery_pending", nil
}

// Mock implementations of external functions
func githubResultOutboxQueued(runID, attempt int64) bool {
	// Implementation would check if result is queued
	return false
}

func deliver(runID, attempt int64, token string) bool {
	// Implementation would deliver the result
	return true
}

func batchCoordinatorProcess(manifest map[string]interface{}, token string, transport interface{}) []map[string]interface{} {
	// Implementation would process the batch
	return []map[string]interface{}{}
}

func batchResultsBuild(manifest map[string]interface{}, records []map[string]interface{}) interface{} {
	// Implementation would build batch results
	return map[string]interface{}{}
}

func secureResultChannelSeal(payload interface{}, publicKey []byte, identity map[string]interface{}, signingKey string) interface{} {
	// Implementation would seal the result
	return map[string]interface{}{}
}

func githubResultOutboxPut(runID, attempt int64, workflowSHA string, envelope interface{}) {
	// Implementation would put result in outbox
}
