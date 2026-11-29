// abstraction-provenance: {"artifact_sha256": "1d2889d3e48e1f605b5a98edc1dda19e7d3f02f4c81455f73f1728b5c437d7ca", "source_sha256": "12c3ea0e67b1e873ac253df6f3f06d5ed42b603005d56186c531d8a5b0d7f377", "target_language": "go"}
// gateway_transport.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py


// Gateway-authenticated transport with manager-owned attempt records.
//
// An attempt is saved before submission. If its outcome is uncertain, subsequent
// calls only query the same node and attempt; they do not submit it again.

package main

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"
)

type TransportUnresolved struct {
	err error
}

func (e *TransportUnresolved) Error() string {
	return fmt.Sprintf("Gateway request failed: %v", e.err)
}

func (e *TransportUnresolved) Unwrap() error {
	return e.err
}

func NewTransportUnresolved(err error) *TransportUnresolved {
	return &TransportUnresolved{err: err}
}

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
	gateway, ok := config["gateway"].(map[string]interface{})
	if !ok {
		return ""
	}
	auth, ok := gateway["auth"].(map[string]interface{})
	if !ok {
		return ""
	}
	tokenVal, ok := auth["token"].(string)
	if !ok || strings.HasPrefix(tokenVal, "${") {
		return ""
	}
	return strings.TrimSpace(tokenVal)
}

type GatewayTransport struct {
	state   map[string]interface{}
	save    func(map[string]interface{})
	url     string
	token   string
	timeout int
	interval int
	client  *http.Client
	clock   func() float64
	sleep   func(time.Duration)
}

func NewGatewayTransport(state map[string]interface{}, save func(map[string]interface{}), 
	urlStr string, token string, timeout int, interval int) (*GatewayTransport, error) {
	
	parsed, err := url.Parse(urlStr)
	if err != nil {
		return nil, errors.New("invalid Gateway URL")
	}
	if parsed.Scheme != "http" && parsed.Scheme != "https" {
		return nil, errors.New("invalid Gateway URL")
	}
	if parsed.Scheme == "http" && parsed.Hostname() != "127.0.0.1" && parsed.Hostname() != "localhost" && parsed.Hostname() != "::1" {
		return nil, errors.New("unencrypted Gateway must use loopback")
	}
	if strings.TrimSpace(token) == "" || timeout <= 0 || interval <= 0 {
		return nil, errors.New("Gateway token and positive timeouts required")
	}
	
	return &GatewayTransport{
		state:   state,
		save:    save,
		url:     urlStr,
		token:   strings.TrimSpace(token),
		timeout: timeout,
		interval: interval,
		client:  &http.Client{},
		clock:   func() float64 { return float64(time.Now().Unix()) },
		sleep:   time.Sleep,
	}, nil
}

func (gt *GatewayTransport) _request(node string, request map[string]interface{}, deviceID interface{}) (map[string]interface{}, error) {
	payloadData := map[string]interface{}{
		"node":      node,
		"device_id": deviceID,
		"request":   request,
	}
	payloadBytes, err := json.Marshal(payloadData)
	if err != nil {
		return nil, NewTransportUnresolved(err)
	}
	
	req, err := http.NewRequest("POST", gt.url, bytes.NewBuffer(payloadBytes))
	if err != nil {
		return nil, NewTransportUnresolved(err)
	}
	req.Header.Set("Authorization", "Bearer "+gt.token)
	req.Header.Set("Content-Type", "application/json")
	
	timeout := 150 * time.Second
	if node != "node4" {
		timeout = 40 * time.Second
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	req = req.WithContext(ctx)
	
	resp, err := gt.client.Do(req)
	if err != nil {
		return nil, NewTransportUnresolved(err)
	}
	defer resp.Body.Close()
	
	raw, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, NewTransportUnresolved(err)
	}
	if len(raw) > 4_000_000 {
		return nil, NewTransportUnresolved(errors.New("response too large"))
	}
	
	var data map[string]interface{}
	if err := json.Unmarshal(raw, &data); err != nil {
		return nil, NewTransportUnresolved(err)
	}
	if _, ok := data["result"]; !ok {
		return nil, NewTransportUnresolved(errors.New("invalid gateway response"))
	}
	
	if deviceID != nil {
		if dataDeviceID, ok := data["device_id"]; !ok || dataDeviceID != deviceID {
			return nil, NewTransportUnresolved(errors.New("gateway device identity mismatch"))
		}
	}
	
	result, ok := data["result"].(map[string]interface{})
	if !ok {
		return nil, NewTransportUnresolved(errors.New("invalid gateway response format"))
	}
	
	return result, nil
}

func (gt *GatewayTransport) Available() (map[string]interface{}, error) {
	result, err := gt._request("node1", map[string]interface{}{"operation": "availability"}, nil)
	if err != nil {
		return nil, err
	}
	return result, nil
}

func (gt *GatewayTransport) _release(original map[string]interface{}, entry map[string]interface{}) {
	if released, ok := entry["released"].(bool); ok && released {
		return
	}
	
	defer func() {
		if r := recover(); r != nil {
			// Retry cleanup later; the result is durable in manager state.
		}
	}()
	
	result, err := gt._request(
		original["selected_node"].(string),
		map[string]interface{}{
			"operation":   "release",
			"job_id":      original["job_id"],
			"attempt_id":  original["attempt_id"],
		},
		original["selected_device_id"],
	)
	
	if err != nil {
		return // Retry cleanup later; the result is durable in manager state.
	}
	
	if status, ok := result["status"].(string); ok && status == "released" {
		matches := true
		for _, key := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
			if result[key] != original[key] {
				matches = false
				break
			}
		}
		if matches {
			entry["released"] = true
			gt.save(gt.state)
		}
	}
}

func (gt *GatewayTransport) ReleasePending() {
	auftraege, ok := gt.state["auftraege"].(map[string]interface{})
	if !ok {
		return
	}
	
	for _, entry := range auftraege {
		if entryMap, ok := entry.(map[string]interface{}); ok {
			if status, ok := entryMap["status"].(string); ok && (status == "completed" || status == "rejected" || status == "failed") {
				if job, ok := entryMap["job"].(map[string]interface{}); ok {
					gt._release(job, entryMap)
				}
			}
		}
	}
}

func (gt *GatewayTransport) Reject(job map[string]interface{}, reason string) {
	key := job["source_sha256"].(string) + ":" + job["target_language"].(string)
	
	auftraege, ok := gt.state["auftraege"].(map[string]interface{})
	if !ok {
		return
	}
	
	entry, ok := auftraege[key].(map[string]interface{})
	if !ok || entry["status"] != "completed" {
		return
	}
	
	entryJob, ok := entry["job"].(map[string]interface{})
	if !ok || entryJob["attempt_id"] != job["attempt_id"] {
		panic(NewTransportUnresolved(errors.New("rejected attempt identity mismatch")))
	}
	
	entry["status"] = "rejected"
	if len(reason) > 500 {
		entry["validation_error"] = reason[:500]
	} else {
		entry["validation_error"] = reason
	}
	gt.save(gt.state)
}

func (gt *GatewayTransport) Call(job map[string]interface{}) (map[string]interface{}, error) {
	if job["source_sha256"] == nil || job["target_language"] == nil || job["selected_device_id"] == nil {
		return nil, errors.New("missing source identity")
	}
	
	key := job["source_sha256"].(string) + ":" + job["target_language"].(string)
	
	auftraege, ok := gt.state["auftraege"].(map[string]interface{})
	if !ok {
		auftraege = make(map[string]interface{})
		gt.state["auftraege"] = auftraege
	}
	
	entry, entryExists := auftraege[key].(map[string]interface{})
	fresh := !entryExists
	
	var original map[string]interface{}
	
	if entryExists && entry["status"] == "rejected" {
		gt._release(entry["job"].(map[string]interface{}), entry)
		if released, ok := entry["released"].(bool); !ok || !released {
			return nil, NewTransportUnresolved(errors.New("rejected attempt release is unresolved"))
		}
		
		previous := entry
		attemptID := uuid.New().String()
		original = make(map[string]interface{})
		for k, v := range job {
			original[k] = v
		}
		original["attempt_id"] = attemptID
		
		newEntry := map[string]interface{}{
			"job":    original,
			"status": "submitted",
		}
		
		if prevAttempts, ok := previous["previous_attempts"].([]interface{}); ok {
			newEntry["previous_attempts"] = append(prevAttempts, map[string]interface{}{
				"job_id":         previous["job"].(map[string]interface{})["job_id"],
				"attempt_id":     previous["job"].(map[string]interface{})["attempt_id"],
				"selected_node":  previous["job"].(map[string]interface{})["selected_node"],
				"validation_error": previous["validation_error"],
			})
		} else {
			newEntry["previous_attempts"] = []interface{}{
				map[string]interface{}{
					"job_id":         previous["job"].(map[string]interface{})["job_id"],
					"attempt_id":     previous["job"].(map[string]interface{})["attempt_id"],
					"selected_node":  previous["job"].(map[string]interface{})["selected_node"],
					"validation_error": previous["validation_error"],
				},
			}
		}
		
		auftraege[key] = newEntry
		gt.save(gt.state)
		fresh = true
		entry = newEntry
	} else if !entryExists {
		attemptID := uuid.New().String()
		original = make(map[string]interface{})
		for k, v := range job {
			original[k] = v
		}
		original["attempt_id"] = attemptID
		
		entry = map[string]interface{}{
			"job":    original,
			"status": "submitted",
		}
		auftraege[key] = entry
		// If this write fails there must be no remote submission.
		gt.save(gt.state)
	}
	
	original = entry["job"].(map[string]interface{})
	// The dispatcher verifies the job object after transport returns.
	for k, v := range original {
		job[k] = v
	}
	
	if response, ok := entry["response"]; ok && response != nil {
		gt._release(original, entry)
		return response.(map[string]interface{}), nil
	}
	
	if status, ok := entry["status"].(string); ok && status == "failed" {
		return nil, NewTransportUnresolved(errors.New("attempt requires reconciliation"))
	}
	
	var status map[string]interface{}
	if fresh {
		var err error
		status, err = gt._request(
			original["selected_node"].(string),
			map[string]interface{}{
				"operation": "execute",
				"job":       original,
			},
			original["selected_device_id"],
		)
		if err != nil {
			status = nil // The request may have been accepted. Query, never resend.
		}
	}
	
	deadline := gt.clock() + float64(gt.timeout)
	for {
		if status == nil {
			var err error
			status, err = gt._request(
				original["selected_node"].(string),
				map[string]interface{}{
					"operation":  "status",
					"job_id":     original["job_id"],
					"attempt_id": original["attempt_id"],
				},
				original["selected_device_id"],
			)
			if err != nil {
				return nil, err
			}
		}
		
		if _, ok := status["status"]; !ok {
			return nil, NewTransportUnresolved(errors.New("attempt is not known by the node"))
		}
		
		mismatch := false
		for _, k := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
			if status[k] != original[k] {
				mismatch = true
				break
			}
		}
		if mismatch {
			return nil, NewTransportUnresolved(errors.New("status identity mismatch"))
		}
		
		state := status["status"].(string)
		if state == "completed" {
			response, ok := status["response"].(map[string]interface{})
			if !ok {
				return nil, NewTransportUnresolved(errors.New("invalid translation result"))
			}
			
			if response["status"] != "ok" {
				return nil, NewTransportUnresolved(errors.New("invalid translation result"))
			}
			
			mismatch = false
			for _, k := range []string{"job_id", "selected_node", "target_language"} {
				if response[k] != original[k] {
					mismatch = true
					break
				}
			}
			if mismatch {
				return nil, NewTransportUnresolved(errors.New("invalid translation result"))
			}
			
			if code, ok := response["code"].(string); !ok || strings.TrimSpace(code) == "" {
				return nil, NewTransportUnresolved(errors.New("invalid translation result"))
			}
			
			entry["response"] = response
			entry["status"] = "completed"
			gt.save(gt.state)
			gt._release(original, entry)
			return response, nil
		}
		
		if state == "failed" || state == "unknown" {
			entry["status"] = state
			gt.save(gt.state)
			if state == "failed" {
				gt._release(original, entry)
			}
			return nil, NewTransportUnresolved(errors.New("attempt requires reconciliation"))
		}
		
		if state != "running" || gt.clock() >= deadline {
			return nil, NewTransportUnresolved(errors.New("attempt is unresolved"))
		}
		
		time.Sleep(time.Duration(gt.interval) * time.Second)
		status = nil
	}
}
