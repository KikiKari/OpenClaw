// abstraction-provenance: {"artifact_sha256": "ce154763cee1b950ecd9e4e0894024376b7f05762095902c68eeac2fe583f419", "source_sha256": "6f37af17fe377136e402f0aac2f480c9111ea1ae62877a98194b7e77c1f4a3e1", "target_language": "go"}
// gateway_transport.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"math/rand"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
)

// TransportUnresolved represents an unresolved transport error
type TransportUnresolved struct {
	Message string
	Err     error
}

func (e *TransportUnresolved) Error() string {
	if e.Err != nil {
		return fmt.Sprintf("%s: %v", e.Message, e.Err)
	}
	return e.Message
}

// FAILURE_REASONS defines valid failure reasons
var FAILURE_REASONS = map[string]bool{
	"provider_billing":                      true,
	"provider_authentication":              true,
	"provider_permission":                   true,
	"provider_rate_limit":                  true,
	"provider_invalid_request":             true,
	"provider_model_unavailable":           true,
	"provider_server_error":                true,
	"provider_timeout":                    true,
	"provider_transport":                   true,
	"provider_invalid_response":            true,
	"provider_http_error":                 true,
	"provider_response_too_large":         true,
	"provider_invalid_json":                true,
	"provider_missing_fields":             true,
	"provider_incomplete_finish":           true,
	"provider_empty_content":              true,
	"provider_usage_limit":                true,
	"worker_failed":                        true,
	"worker_input_or_system":               true,
	"worker_invalid_job":                   true,
	"worker_node_mismatch":                 true,
	"worker_credential_missing":           true,
	"worker_invalid_settings":             true,
	"worker_response_too_large":           true,
	"worker_exit_nonzero":                  true,
	"worker_unavailable":                   true,
	"worker_job_already_admitted":          true,
	"worker_capacity":                      true,
	"node_process_restarted":               true,
	"worker_invalid_response":             true,
	"source_correction_unsupported":        true,
	"source_correction_source_hash_mismatch": true,
	"source_correction_corrected_hash_mismatch": true,
	"source_correction_rejected":           true,
}

// failureReason extracts a valid failure reason from status
func failureReason(status interface{}) string {
	if m, ok := status.(map[string]interface{}); ok {
		if reason, exists := m["reason"]; exists {
			if s, ok := reason.(string); ok && FAILURE_REASONS[s] {
				return s
			}
		}
	}
	return "unspecified"
}

// safeDiagnostics extracts valid diagnostics from status
func safeDiagnostics(status interface{}) []map[string]interface{} {
	var result []map[string]interface{}
	
	if m, ok := status.(map[string]interface{}); !ok {
		return result
	} else {
		raw, exists := m["diagnostics"]
		if !exists {
			return result
		}
		
		list, ok := raw.([]interface{})
		if !ok || len(list) == 0 {
			return result
		}
		
		for i, item := range list {
			if i >= 48 { // limit to first 48 items
				break
			}
			
			dict, ok := item.(map[string]interface{})
			if !ok {
				continue
			}
			
			modelVal, modelExists := dict["model"]
			providerVal, providerExists := dict["provider"]
			reasonVal, reasonExists := dict["reason"]
			
			if !modelExists || !providerExists || !reasonExists {
				continue
			}
			
			model, modelOk := modelVal.(string)
			provider, providerOk := providerVal.(string)
			reason, reasonOk := reasonVal.(string)
			
			if !modelOk || !providerOk || !reasonOk {
				continue
			}
			
			// Validate model format
			modelRegex := regexp.MustCompile(`^[A-Za-z0-9_.:/\-]{1,160}$`)
			if !modelRegex.MatchString(model) {
				continue
			}
			
			validProviders := map[string]bool{
				"openai": true, "openrouter": true, "ollama": true, "docker": true,
			}
			if !validProviders[provider] || !FAILURE_REASONS[reason] {
				continue
			}
			
			detail := map[string]interface{}{
				"model":    model,
				"provider": provider,
				"reason":   reason,
			}
			
			if httpStatus, exists := dict["http_status"]; exists {
				if code, ok := httpStatus.(float64); ok {
					intCode := int(code)
					if intCode >= 100 && intCode <= 599 {
						detail["http_status"] = intCode
					}
				}
			}
			
			result = append(result, detail)
		}
	}
	
	return result
}

// logDiagnostics logs diagnostic information
func logDiagnostics(node string, status interface{}) {
	validNodes := map[string]bool{
		"node1": true, "node2": true, "node3": true,
		"node4": true, "node5": true, "node6": true,
	}
	
	if !validNodes[node] {
		return
	}
	
	diagnostics := safeDiagnostics(status)
	for _, item := range diagnostics {
		httpStatus := 0
		if val, exists := item["http_status"]; exists {
			if num, ok := val.(int); ok {
				httpStatus = num
			}
		}
		
		log.Printf("provider_detail node=%s model=%s provider=%s reason=%s http=%d",
			node, item["model"], item["provider"], item["reason"], httpStatus)
	}
}

// gatewayToken retrieves the gateway token
func gatewayToken() string {
	token := strings.TrimSpace(os.Getenv("OPENCLAW_GATEWAY_TOKEN"))
	if token != "" {
		return token
	}
	
	configPath := os.Getenv("OPENCLAW_CONFIG_PATH")
	if configPath == "" {
		homeDir, err := os.UserHomeDir()
		if err != nil {
			return ""
		}
		configPath = filepath.Join(homeDir, ".openclaw", "openclaw.json")
	}
	
	data, err := os.ReadFile(configPath)
	if err != nil {
		return ""
	}
	
	var config map[string]interface{}
	if err := json.Unmarshal(data, &config); err != nil {
		return ""
	}
	
	gateway, exists := config["gateway"].(map[string]interface{})
	if !exists {
		return ""
	}
	
	auth, exists := gateway["auth"].(map[string]interface{})
	if !exists {
		return ""
	}
	
	tokenVal, exists := auth["token"].(string)
	if !exists || strings.HasPrefix(tokenVal, "${") {
		return ""
	}
	
	return strings.TrimSpace(tokenVal)
}

// GatewayTransport handles gateway-authenticated transport
type GatewayTransport struct {
	state   map[string]interface{}
	save    func(map[string]interface{})
	url     string
	token   string
	timeout time.Duration
	interval time.Duration
	
	client  *http.Client
	clock   func() time.Time
	sleep   func(time.Duration)
}

// NewGatewayTransport creates a new GatewayTransport instance
func NewGatewayTransport(state map[string]interface{}, save func(map[string]interface{}), 
	url, token string, timeout, interval int) (*GatewayTransport, error) {
	
	parsed, err := url.Parse(url)
	if err != nil {
		return nil, errors.New("invalid Gateway URL")
	}
	
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return nil, errors.New("invalid Gateway URL")
	}
	
	if parsed.Scheme == "http" && parsed.Hostname() != "127.0.0.1" && 
	   parsed.Hostname() != "localhost" && parsed.Hostname() != "::1" {
		return nil, errors.New("unencrypted Gateway must use loopback")
	}
	
	if strings.TrimSpace(token) == "" || timeout <= 0 || interval <= 0 {
		return nil, errors.New("Gateway token and positive timeouts required")
	}
	
	return &GatewayTransport{
		state:   state,
		save:    save,
		url:     url,
		token:   strings.TrimSpace(token),
		timeout: time.Duration(timeout) * time.Second,
		interval: time.Duration(interval) * time.Second,
		client:  &http.Client{},
		clock:   time.Now,
		sleep:   time.Sleep,
	}, nil
}

// request makes a request to the gateway
func (gt *GatewayTransport) request(node string, request map[string]interface{}, deviceID *string) (map[string]interface{}, error) {
	payload := map[string]interface{}{
		"node": node,
		"request": request,
	}
	
	if deviceID != nil {
		payload["device_id"] = *deviceID
	}
	
	jsonData, err := json.Marshal(payload)
	if err != nil {
		return nil, &TransportUnresolved{Message: "Failed to marshal request"}
	}
	
	req, err := http.NewRequest("POST", gt.url, bytes.NewBuffer(jsonData))
	if err != nil {
		return nil, &TransportUnresolved{Message: "Failed to create request", Err: err}
	}
	
	req.Header.Set("Authorization", "Bearer "+gt.token)
	req.Header.Set("Content-Type", "application/json")
	
	// Set timeout based on node
	ctxTimeout := 40 * time.Second
	if node == "node4" {
		ctxTimeout = 150 * time.Second
	}
	ctx, cancel := context.WithTimeout(context.Background(), ctxTimeout)
	defer cancel()
	
	req = req.WithContext(ctx)
	
	resp, err := gt.client.Do(req)
	if err != nil {
		return nil, &TransportUnresolved{Message: "Gateway request failed", Err: err}
	}
	defer resp.Body.Close()
	
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, &TransportUnresolved{Message: "Failed to read response", Err: err}
	}
	
	if len(body) > 4000000 {
		return nil, &TransportUnresolved{Message: "response too large"}
	}
	
	var data map[string]interface{}
	if err := json.Unmarshal(body, &data); err != nil {
		return nil, &TransportUnresolved{Message: "invalid gateway response", Err: err}
	}
	
	if _, exists := data["result"]; !exists {
		return nil, &TransportUnresolved{Message: "invalid gateway response"}
	}
	
	if deviceID != nil {
		if resultDeviceID, exists := data["device_id"]; !exists || resultDeviceID != *deviceID {
			return nil, &TransportUnresolved{Message: "gateway device identity mismatch"}
		}
	}
	
	result, ok := data["result"].(map[string]interface{})
	if !ok {
		return nil, &TransportUnresolved{Message: "invalid result format"}
	}
	
	return result, nil
}

// Available checks node availability
func (gt *GatewayTransport) Available() (map[string]interface{}, error) {
	result, err := gt.request("node1", map[string]interface{}{"operation": "availability"}, nil)
	if err != nil {
		return nil, err
	}
	
	return result, nil
}

// release releases a job
func (gt *GatewayTransport) release(original map[string]interface{}, entry map[string]interface{}) {
	if released, exists := entry["released"]; exists && released.(bool) {
		return
	}
	
	deviceID, _ := original["selected_device_id"].(string)
	
	_, err := gt.request(
		original["selected_node"].(string),
		map[string]interface{}{
			"operation":   "release",
			"job_id":      original["job_id"],
			"attempt_id":  original["attempt_id"],
		},
		&deviceID,
	)
	
	if err != nil {
		return // Retry cleanup later
	}
	
	// Update entry status
	entry["released"] = true
	gt.save(gt.state)
}

// ReleasePending releases pending jobs
func (gt *GatewayTransport) ReleasePending() {
	auftraege, exists := gt.state["auftraege"].(map[string]interface{})
	if !exists {
		return
	}
	
	for _, v := range auftraege {
		if entry, ok := v.(map[string]interface{}); ok {
			status, statusOk := entry["status"].(string)
			job, jobOk := entry["job"].(map[string]interface{})
			
			if statusOk && (status == "completed" || status == "rejected" || status == "failed") && jobOk {
				gt.release(job, entry)
			}
		}
	}
}

// Reject records a rejected job
func (gt *GatewayTransport) Reject(job map[string]interface{}, reason string) {
	sourceSHA256, shaOk := job["source_sha256"].(string)
	targetLanguage, langOk := job["target_language"].(string)
	
	if !shaOk || !langOk {
		return
	}
	
	key := sourceSHA256 + ":" + targetLanguage
	auftraege, exists := gt.state["auftraege"].(map[string]interface{})
	if !exists {
		return
	}
	
	entry, entryExists := auftraege[key].(map[string]interface{})
	if !entryExists || entry["status"] != "completed" {
		return
	}
	
	entryJob, jobOk := entry["job"].(map[string]interface{})
	if !jobOk {
		return
	}
	
	attemptID, attemptOk := entryJob["attempt_id"].(string)
	jobAttemptID, jobAttemptOk := job["attempt_id"].(string)
	
	if !attemptOk || !jobAttemptOk || attemptID != jobAttemptID {
		panic(&TransportUnresolved{Message: "rejected attempt identity mismatch"})
	}
	
	entry["status"] = "rejected"
	if len(reason) > 500 {
		entry["validation_error"] = reason[:500]
	} else {
		entry["validation_error"] = reason
	}
	
	gt.save(gt.state)
}

// Call executes the transport operation
func (gt *GatewayTransport) Call(job map[string]interface{}) (map[string]interface{}, error) {
	sourceSHA256, shaOk := job["source_sha256"].(string)
	targetLanguage, langOk := job["target_language"].(string)
	selectedDeviceID, deviceOk := job["selected_device_id"].(string)
	
	if !shaOk || !langOk || !deviceOk {
		return nil, errors.New("missing source identity")
	}
	
	key := sourceSHA256 + ":" + targetLanguage
	auftraege, exists := gt.state["auftraege"].(map[string]interface{})
	if !exists {
		auftraege = make(map[string]interface{})
		gt.state["auftraege"] = auftraege
	}
	
	entry, entryExists := auftraege[key]
	
	// Check if we can retry failed attempt
	nextPhase := canRetryFailed(entry, job["model_phase"])
	
	var fresh bool
	if entryMap, ok := entry.(map[string]interface{}); ok && 
	   (entryMap["status"] == "rejected" || nextPhase) {
		
		gt.release(entryMap["job"].(map[string]interface{}), entryMap)
		
		if !entryMap["released"].(bool) {
			return nil, &TransportUnresolved{Message: "previous attempt release is unresolved"}
		}
		
		previous := entryMap
		attemptID := uuid.New().String()
		
		original := make(map[string]interface{})
		for k, v := range job {
			original[k] = v
		}
		original["attempt_id"] = attemptID
		
		newEntry := map[string]interface{}{
			"job":    original,
			"status": "submitted",
		}
		
		// Build previous attempts list
		prevAttempts := make([]map[string]interface{}, 0)
		if prevList, exists := previous["previous_attempts"].([]map[string]interface{}); exists {
			prevAttempts = append(prevAttempts, prevList...)
		} else if prevList, exists := previous["previous_attempts"].([]interface{}); exists {
			for _, item := range prevList {
				if m, ok := item.(map[string]interface{}); ok {
					prevAttempts = append(prevAttempts, m)
				}
			}
		}
		
		prevAttempts = append(prevAttempts, map[string]interface{}{
			"job_id":       previous["job"].(map[string]interface{})["job_id"],
			"attempt_id":   previous["job"].(map[string]interface{})["attempt_id"],
			"selected_node": previous["job"].(map[string]interface{})["selected_node"],
			"status":       previous["status"],
			"model_phase":  previous["job"].(map[string]interface{})["model_phase"],
			"validation_error": previous["validation_error"],
		})
		
		newEntry["previous_attempts"] = prevAttempts
		auftraege[key] = newEntry
		gt.save(gt.state)
		entry = newEntry
		fresh = true
	} else {
		fresh = !entryExists
	}
	
	if entry == nil {
		attemptID := uuid.New().String()
		
		original := make(map[string]interface{})
		for k, v := range job {
			original[k] = v
		}
		original["attempt_id"] = attemptID
		
		entry = map[string]interface{}{
			"job":    original,
			"status": "submitted",
		}
		
		auftraege[key] = entry
		gt.save(gt.state) // If this fails, there must be no remote submission
	}
	
	entryMap := entry.(map[string]interface{})
	original := entryMap["job"].(map[string]interface{})
	
	// Update job with original values
	for k, v := range original {
		job[k] = v
	}
	
	// Return cached response if available
	if response, exists := entryMap["response"]; exists && response != nil {
		gt.release(original, entryMap)
		return response.(map[string]interface{}), nil
	}
	
	if status, exists := entryMap["status"]; exists && status == "failed" {
		return nil, &TransportUnresolved{Message: "attempt requires reconciliation"}
	}
	
	var status map[string]interface{}
	if fresh {
		deviceID := original["selected_device_id"].(string)
		var err error
		status, err = gt.request(
			original["selected_node"].(string),
			map[string]interface{}{"operation": "execute", "job": original},
			&deviceID,
		)
		
		if err != nil {
			// The request may have been accepted. Query, never resend.
			status = nil
		}
	}
	
	deadline := gt.clock().Add(gt.timeout)
	
	for {
		if status == nil {
			deviceID := original["selected_device_id"].(string)
			var err error
			status, err = gt.request(
				original["selected_node"].(string),
				map[string]interface{}{
					"operation":  "status",
					"job_id":     original["job_id"],
					"attempt_id": original["attempt_id"],
				},
				&deviceID,
			)
			
			if err != nil {
				return nil, &TransportUnresolved{Message: "attempt is not known by the node", Err: err}
			}
		}
		
		// Validate status identity
		requiredFields := []string{"job_id", "attempt_id", "selected_node", "target_language"}
		for _, field := range requiredFields {
			if status[field] != original[field] {
				return nil, &TransportUnresolved{Message: "status identity mismatch"}
			}
		}
		
		state, stateExists := status["status"].(string)
		if !stateExists {
			return nil, &TransportUnresolved{Message: "invalid status format"}
		}
		
		if state == "completed" {
			response, responseExists := status["response"].(map[string]interface{})
			if !responseExists {
				return nil, &TransportUnresolved{Message: "invalid translation result"}
			}
			
			// Validate response
			if response["status"] != "ok" {
				return nil, &TransportUnresolved{Message: "invalid translation result"}
			}
			
			requiredResponseFields := []string{"job_id", "selected_node", "target_language"}
			for _, field := range requiredResponseFields {
				if response[field] != original[field] {
					return nil, &TransportUnresolved{Message: "invalid translation result"}
				}
			}
			
			code, codeExists := response["code"].(string)
			if !codeExists || strings.TrimSpace(code) == "" {
				return nil, &TransportUnresolved{Message: "invalid translation result"}
			}
			
			entryMap["response"] = response
			entryMap["status"] = "completed"
			gt.save(gt.state)
			
			logDiagnostics(original["selected_node"].(string), response)
			gt.release(original, entryMap)
			
			return response, nil
		}
		
		if state == "failed" || state == "unknown" {
			entryMap["status"] = state
			entryMap["failure_reason"] = failureReason(status)
			entryMap["diagnostics"] = safeDiagnostics(status)
			
			if state == "failed" {
				entryMap["failed_at"] = float64(time.Now().Unix())
			}
			
			gt.save(gt.state)
			logDiagnostics(original["selected_node"].(string), status)
			
			if state == "failed" {
				gt.release(original, entryMap)
			}
			
			return nil, &TransportUnresolved{
				Message: "worker_" + state + ":" + entryMap["failure_reason"].(string),
			}
		}
		
		if state != "running" || gt.clock().After(deadline) {
			return nil, &TransportUnresolved{Message: "attempt is unresolved"}
		}
		
		gt.sleep(gt.interval)
		status = nil
	}
}

// canRetryFailed determines if a failed attempt can be retried
func canRetryFailed(entry interface{}, modelPhase interface{}) bool {
	// This function needs to be implemented based on your specific logic
	// For now, returning false as placeholder
	return false
}

func main() {
	// Example usage - you would typically call this from another package
	fmt.Println("Gateway Transport implementation in Go")
}
