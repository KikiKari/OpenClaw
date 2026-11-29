// abstraction-provenance: {"artifact_sha256": "21703a59910dfe725930db39783c89d78aab3aa4a2f4b1dc8205db82727c1dee", "source_sha256": "50bb3fe2acd882b26beec86755b206d48c75bbe3836b8334e23872916c063ab9", "target_language": "go"}
// translation_worker.py — portiert nach go
// Quelle: python, workspace@local:plugins/abstractions-transport/translation_worker.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

// Experimental JSON/stdin translation worker; not the historical runner.
//
// The launcher must execute this process on the authorized node. --node is an
// operator configuration check, not cryptographic proof of execution location.

package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/joho/godotenv"
)

const (
	API_URL           = "https://openrouter.ai/api/v1/chat/completions"
	MODEL_TIMEOUT     = 240 * time.Second
	ATTEMPTS          = 3
	MAX_REQUEST_BYTES = 1024 * 1024 // 1MB
	MAX_RESPONSE_BYTES = 1024 * 1024 // 1MB
)

var MODELS = []string{
	"qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
	"mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
}

type Job struct {
	SourceName         string                 `json:"source_name"`
	SourceLanguage     string                 `json:"source_language"`
	TargetDescription  string                 `json:"target_description"`
	SelectedNode       string                 `json:"selected_node"`
	SystemPrompt       string                 `json:"system_prompt"`
	SourceText         string                 `json:"source_text"`
	MarkupHint         string                 `json:"markup_hint,omitempty"`
	ModelSettings      map[string]interface{} `json:"model_settings,omitempty"`
	ID                 string                 `json:"id"`
	RequestTimestamp   string                 `json:"request_timestamp"`
	TargetLanguage     string                 `json:"target_language"`
	SourceVersion      string                 `json:"source_version"`
	TargetVersion      string                 `json:"target_version"`
}

type Response struct {
	ID               string `json:"id"`
	RequestTimestamp string `json:"request_timestamp"`
	TargetLanguage   string `json:"target_language"`
	SourceVersion    string `json:"source_version"`
	TargetVersion    string `json:"target_version"`
	Status           string `json:"status"`
	Code             string `json:"code,omitempty"`
	Reason           string `json:"reason,omitempty"`
	DiagnosticContract string `json:"diagnostic_contract"`
}

type TranslationFailure struct {
	Category string
}

func (e *TranslationFailure) Error() string {
	return e.Category
}

func NewTranslationFailure(category string) *TranslationFailure {
	return &TranslationFailure{Category: category}
}

func translate(job *Job, node string, apiKey string) (*Response, error) {
	// Validate job fields
	if job.SourceName == "" || job.SourceLanguage == "" || job.TargetDescription == "" ||
		job.SelectedNode == "" || job.SystemPrompt == "" || job.SourceText == "" {
		return nil, NewTranslationFailure("worker_invalid_job")
	}
	if job.SelectedNode != node {
		return nil, NewTranslationFailure("worker_node_mismatch")
	}
	
	hint := ""
	if job.MarkupHint != "" {
		hint = job.MarkupHint
	}
	
	prompt := fmt.Sprintf("Portiere die folgende Datei %s von %s nach %s.\n", 
		job.SourceName, job.SourceLanguage, job.TargetDescription)
	if hint != "" {
		prompt += hint + "\n"
	}
	prompt += fmt.Sprintf("\n----- Beginn %s -----\n%s\n----- Ende %s -----", 
		job.SourceName, job.SourceText, job.SourceName)
	
	// Handle model settings
	var models []string
	attempts := ATTEMPTS
	modelTimeout := MODEL_TIMEOUT
	
	if job.ModelSettings != nil {
		settingsModels, ok := job.ModelSettings["models"].([]interface{})
		if !ok || len(settingsModels) == 0 || len(settingsModels) > 16 {
			return nil, NewTranslationFailure("worker_invalid_settings")
		}
		
		models = make([]string, len(settingsModels))
		for i, m := range settingsModels {
			modelStr, ok := m.(string)
			if !ok || strings.TrimSpace(modelStr) == "" {
				return nil, NewTranslationFailure("worker_invalid_settings")
			}
			models[i] = modelStr
		}
		
		if attemptsVal, ok := job.ModelSettings["attempts"].(float64); ok {
			attemptsInt := int(attemptsVal)
			if attemptsInt < 1 || attemptsInt > 3 {
				return nil, NewTranslationFailure("worker_invalid_settings")
			}
			attempts = attemptsInt
		}
		
		if timeoutVal, ok := job.ModelSettings["timeout_seconds"].(float64); ok {
			timeoutInt := int(timeoutVal)
			if timeoutInt < 1 || timeoutInt > int(MODEL_TIMEOUT/time.Second) {
				return nil, NewTranslationFailure("worker_invalid_settings")
			}
			modelTimeout = time.Duration(timeoutInt) * time.Second
		}
	} else {
		override := os.Getenv("ABSTRACTIONS_MODELL")
		if override != "" {
			models = []string{override}
		} else {
			models = MODELS
		}
	}
	
	failures := make(map[string]bool)
	
	for _, model := range models {
		// Resolve model - simplified version since we don't have the full model_provider logic
		url := API_URL
		providerModel := model
		credential := apiKey
		provider := "openrouter"
		
		// Check authentication
		if (provider == "openai" || provider == "openrouter") && credential == "" {
			failures["provider_authentication"] = true
			continue
		}
		
		for attempt := 1; attempt <= attempts; attempt++ {
			// Build payload
			payload := map[string]interface{}{
				"model": providerModel,
				"messages": []map[string]string{
					{"role": "system", "content": job.SystemPrompt},
					{"role": "user", "content": prompt},
				},
				"temperature": 0.1,
				"max_tokens":  8000,
			}
			
			jsonPayload, err := json.Marshal(payload)
			if err != nil {
				failures["provider_invalid_request"] = true
				break
			}
			
			req, err := http.NewRequest("POST", url, bytes.NewBuffer(jsonPayload))
			if err != nil {
				failures["provider_transport"] = true
				continue
			}
			
			req.Header.Set("Content-Type", "application/json")
			if credential != "" && (provider == "openai" || provider == "openrouter") {
				req.Header.Set("Authorization", "Bearer "+credential)
			}
			if provider == "openrouter" {
				req.Header.Set("HTTP-Referer", "https://github.com/KikiKari/Projects")
				req.Header.Set("X-Title", "Abstractions Manager")
			}
			
			client := &http.Client{Timeout: modelTimeout}
			resp, err := client.Do(req)
			if err != nil {
				if os.IsTimeout(err) {
					failures["provider_timeout"] = true
				} else {
					failures["provider_transport"] = true
				}
				time.Sleep(time.Duration(min(int64(1<<uint(attempt)), 20)) * time.Second)
				continue
			}
			
			defer resp.Body.Close()
			body, err := io.ReadAll(resp.Body)
			if err != nil {
				failures["provider_transport"] = true
				time.Sleep(time.Duration(min(int64(1<<uint(attempt)), 20)) * time.Second)
				continue
			}
			
			if len(body) > MAX_RESPONSE_BYTES {
				failures["provider_response_too_large"] = true
				break
			}
			
			var document map[string]interface{}
			if err := json.Unmarshal(body, &document); err != nil {
				failures["provider_invalid_json"] = true
				break
			}
			
			choices, ok := document["choices"].([]interface{})
			if !ok || len(choices) == 0 {
				failures["provider_missing_fields"] = true
				break
			}
			
			choice, ok := choices[0].(map[string]interface{})
			if !ok {
				failures["provider_missing_fields"] = true
				break
			}
			
			message, ok := choice["message"].(map[string]interface{})
			if !ok {
				failures["provider_missing_fields"] = true
				break
			}
			
			code, ok := message["content"].(string)
			if !ok || strings.TrimSpace(code) == "" {
				failures["provider_empty_content"] = true
				break
			}
			
			finishReason, _ := choice["finish_reason"].(string)
			if finishReason != "stop" {
				failures["provider_incomplete_finish"] = true
				break
			}
			
			return &Response{
				ID:               job.ID,
				RequestTimestamp: job.RequestTimestamp,
				TargetLanguage:   job.TargetLanguage,
				SourceVersion:    job.SourceVersion,
				TargetVersion:    job.TargetVersion,
				Status:           "ok",
				Code:             code,
			}, nil
		}
		time.Sleep(time.Duration(min(int64(1<<uint(attempts)), 20)) * time.Second)
	}
	
	// Deterministic precedence
	precedence := []string{
		"provider_usage_limit", "provider_billing", "provider_authentication", "provider_permission", "provider_rate_limit",
		"provider_invalid_request", "provider_model_unavailable", "provider_server_error",
		"provider_timeout", "provider_transport", "provider_response_too_large", "provider_invalid_json",
		"provider_missing_fields", "provider_incomplete_finish", "provider_empty_content",
		"provider_invalid_response", "provider_http_error",
	}
	
	for _, name := range precedence {
		if failures[name] {
			return nil, NewTranslationFailure(name)
		}
	}
	
	return nil, NewTranslationFailure("worker_failed")
}

func loadProviderEnvironment(path string) {
	if path == "" {
		stateDir := os.Getenv("OPENCLAW_STATE_DIR")
		if stateDir == "" {
			homeDir, _ := os.UserHomeDir()
			stateDir = filepath.Join(homeDir, ".openclaw")
		}
		path = filepath.Join(stateDir, ".env")
	}
	
	// Load .env file
	godotenv.Load(path)
}

func min(a, b int64) int64 {
	if a < b {
		return a
	}
	return b
}

func main() {
	if len(os.Args) < 3 || os.Args[1] != "--node" {
		fmt.Println(`{"status":"error","reason":"worker_input_or_system","diagnostic_contract":"provider-errors-v2"}`)
		os.Exit(1)
	}
	
	node := os.Args[2]
	
	// Load environment
	if node == "node5" && os.PathSeparator == '\\' {
		localAppData := os.Getenv("LOCALAPPDATA")
		if localAppData != "" {
			envPath := filepath.Join(localAppData, "OpenClawNode5Abstractions", ".env")
			loadProviderEnvironment(envPath)
		}
	} else {
		loadProviderEnvironment("")
	}
	
	// Read input
	reader := bufio.NewReaderSize(os.Stdin, MAX_REQUEST_BYTES+1)
	raw, err := reader.ReadBytes('\n')
	if err != nil && err != io.EOF {
		fmt.Println(`{"status":"error","reason":"worker_input_or_system","diagnostic_contract":"provider-errors-v2"}`)
		os.Exit(1)
	}
	
	if len(raw) > MAX_REQUEST_BYTES {
		fmt.Println(`{"status":"error","reason":"worker_input_or_system","diagnostic_contract":"provider-errors-v2"}`)
		os.Exit(1)
	}
	
	var job Job
	if err := json.Unmarshal(raw, &job); err != nil {
		fmt.Println(`{"status":"error","reason":"worker_input_or_system","diagnostic_contract":"provider-errors-v2"}`)
		os.Exit(1)
	}
	
	apiKey := os.Getenv("OPENROUTER_API_KEY")
	if apiKey == "" {
		apiKey = os.Getenv("OPENAI_API_KEY")
	}
	
	response, err := translate(&job, node, apiKey)
	if err != nil {
		reason := "worker_input_or_system"
		if tf, ok := err.(*TranslationFailure); ok {
			reason = tf.Category
		}
		fmt.Printf(`{"status":"error","reason":"%s","diagnostic_contract":"provider-errors-v2"}`+"\n", reason)
		os.Exit(1)
	}
	
	response.DiagnosticContract = "provider-errors-v2"
	encoded, err := json.Marshal(response)
	if err != nil {
		fmt.Println(`{"status":"error","reason":"worker_input_or_system","diagnostic_contract":"provider-errors-v2"}`)
		os.Exit(1)
	}
	
	if len(encoded) > MAX_RESPONSE_BYTES {
		fmt.Println(`{"status":"error","reason":"worker_input_or_system","diagnostic_contract":"provider-errors-v2"}`)
		os.Exit(1)
	}
	
	fmt.Println(string(encoded))
	os.Exit(0)
}
