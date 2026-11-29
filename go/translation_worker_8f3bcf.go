// abstraction-provenance: {"artifact_sha256": "dcb78a3e9d94aa63c5b039af5a90615d3d0198dbdf1231198bcc4d70c15faf91", "source_sha256": "8f3bcfeb907857210afe8682d8b39371aa2b135cef0d4ae2ff8cc04bbf3eef79", "target_language": "go"}
// translation_worker.py — portiert nach go
// Quelle: python, workspace@local:abstraction-manager/development/translation_worker.py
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
	"strconv"
	"strings"
	"time"

	"github.com/KikiKari/Projects/reconstructed_transport"
)

const (
	API_URL           = "https://openrouter.ai/api/v1/chat/completions"
	MODEL_TIMEOUT     = 240
	ATTEMPTS          = 3
	MAX_REQUEST_BYTES = reconstructed_transport.MAX_REQUEST_BYTES
	MAX_RESPONSE_BYTES = reconstructed_transport.MAX_RESPONSE_BYTES
)

var MODELS = []string{
	"qwen/qwen3-coder", "deepseek/deepseek-chat-v3.1", "z-ai/glm-4.6",
	"mistralai/codestral-2508", "qwen/qwen-2.5-coder-32b-instruct",
}

type Job struct {
	SourceName         string                 `json:"source_name"`
	SourceLanguage     string                 `json:"source_language"`
	TargetDescription  string                 `json:"target_description"`
	SystemPrompt       string                 `json:"system_prompt"`
	SelectedNode       string                 `json:"selected_node"`
	MarkupHint         string                 `json:"markup_hint,omitempty"`
	ModelSettings      map[string]interface{} `json:"model_settings,omitempty"`
}

type ModelResponse struct {
	Choices []Choice `json:"choices"`
}

type Choice struct {
	Message      Message `json:"message"`
	FinishReason string  `json:"finish_reason"`
}

type Message struct {
	Content string `json:"content"`
}

type Response struct {
	Status string `json:"status"`
	Code   string `json:"code"`
}

func translate(job Job, node string, apiKey string) (map[string]interface{}, error) {
	if job.SourceName == "" || job.SourceLanguage == "" || job.TargetDescription == "" ||
		job.SystemPrompt == "" || job.SelectedNode == "" {
		return nil, fmt.Errorf("invalid job")
	}
	if job.SelectedNode != node {
		return nil, fmt.Errorf("job does not match configured node")
	}
	if strings.TrimSpace(apiKey) == "" {
		return nil, fmt.Errorf("OPENROUTER_API_KEY is missing")
	}
	hint := ""
	if job.MarkupHint != nil {
		hint = *job.MarkupHint
	}
	if hint != "" && !strings.HasPrefix(hint, "Portiere") {
		return nil, fmt.Errorf("invalid markup hint")
	}
	prompt := fmt.Sprintf("Portiere die folgende Datei %s von %s nach %s.\n", job.SourceName, job.SourceLanguage, job.TargetDescription)
	if hint != "" {
		prompt += hint + "\n"
	}
	prompt += fmt.Sprintf("\n----- Beginn %s -----\n%s\n----- Ende %s -----", job.SourceName, job.SourceText, job.SourceName)
	
	var models []string
	attempts := ATTEMPTS
	modelTimeout := MODEL_TIMEOUT
	
	if job.ModelSettings != nil {
		settingsModels, ok := job.ModelSettings["models"].([]interface{})
		if !ok || len(settingsModels) == 0 || len(settingsModels) > 10 {
			return nil, fmt.Errorf("invalid model settings")
		}
		models = make([]string, len(settingsModels))
		for i, m := range settingsModels {
			modelStr, ok := m.(string)
			if !ok || strings.TrimSpace(modelStr) == "" {
				return nil, fmt.Errorf("invalid model settings")
			}
			models[i] = modelStr
		}
		
		if att, ok := job.ModelSettings["attempts"].(float64); ok {
			if att < 1 || att > 3 {
				return nil, fmt.Errorf("invalid model settings")
			}
			attempts = int(att)
		} else {
			return nil, fmt.Errorf("invalid model settings")
		}
		
		if timeout, ok := job.ModelSettings["timeout_seconds"].(float64); ok {
			if timeout < 1 || timeout > MODEL_TIMEOUT {
				return nil, fmt.Errorf("invalid model settings")
			}
			modelTimeout = int(timeout)
		} else {
			return nil, fmt.Errorf("invalid model settings")
		}
	} else {
		override := os.Getenv("ABSTRACTIONS_MODELL")
		if override != "" {
			models = []string{override}
		} else {
			models = MODELS
		}
	}
	
	client := &http.Client{}
	
	for _, model := range models {
		for attempt := 1; attempt <= attempts; attempt++ {
			payload := map[string]interface{}{
				"model": model,
				"messages": []map[string]string{
					{"role": "system", "content": job.SystemPrompt},
					{"role": "user", "content": prompt},
				},
				"temperature": 0.1,
				"max_tokens": 8000,
			}
			
			jsonPayload, err := json.Marshal(payload)
			if err != nil {
				continue
			}
			
			req, err := http.NewRequest("POST", API_URL, bytes.NewBuffer(jsonPayload))
			if err != nil {
				continue
			}
			
			req.Header.Set("Authorization", "Bearer "+strings.TrimSpace(apiKey))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("HTTP-Referer", "https://github.com/KikiKari/Projects")
			req.Header.Set("X-Title", "Abstractions Manager")
			
			ctx, cancel := context.WithTimeout(context.Background(), time.Duration(modelTimeout)*time.Second)
			req = req.WithContext(ctx)
			
			resp, err := client.Do(req)
			cancel()
			if err != nil {
				if attempt < attempts {
					time.Sleep(time.Duration(minInt(powInt(2, attempt), 20)) * time.Second)
				}
				continue
			}
			
			defer resp.Body.Close()
			
			if resp.StatusCode >= 400 && resp.StatusCode <= 404 {
				break
			}
			
			body, err := io.ReadAll(resp.Body)
			if err != nil || len(body) > MAX_RESPONSE_BYTES {
				if attempt < attempts {
					time.Sleep(time.Duration(minInt(powInt(2, attempt), 20)) * time.Second)
				}
				continue
			}
			
			var modelResp ModelResponse
			err = json.Unmarshal(body, &modelResp)
			if err != nil || len(modelResp.Choices) == 0 {
				if attempt < attempts {
					time.Sleep(time.Duration(minInt(powInt(2, attempt), 20)) * time.Second)
				}
				continue
			}
			
			choice := modelResp.Choices[0]
			if choice.FinishReason != "stop" || strings.TrimSpace(choice.Message.Content) == "" {
				if attempt < attempts {
					time.Sleep(time.Duration(minInt(powInt(2, attempt), 20)) * time.Second)
				}
				continue
			}
			
			result := make(map[string]interface{})
			for _, key := range reconstructed_transport.IDENTITY {
				result[key] = job[key]
			}
			result["status"] = "ok"
			result["code"] = choice.Message.Content
			return result, nil
		}
	}
	
	return nil, fmt.Errorf("no model returned a complete response")
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func powInt(base, exp int) int {
	result := 1
	for i := 0; i < exp; i++ {
		result *= base
	}
	return result
}

func main() {
	node := ""
	args := os.Args[1:]
	for i := 0; i < len(args); i++ {
		if args[i] == "--node" && i+1 < len(args) {
			node = args[i+1]
			break
		}
	}
	
	if node == "" {
		fmt.Fprintln(os.Stderr, "translation worker failed")
		os.Exit(1)
	}
	
	reader := bufio.NewReader(os.Stdin)
	raw := make([]byte, MAX_REQUEST_BYTES+1)
	n, err := reader.Read(raw)
	if err != nil && err != io.EOF {
		fmt.Fprintln(os.Stderr, "translation worker failed")
		os.Exit(1)
	}
	
	if n > MAX_REQUEST_BYTES {
		fmt.Fprintln(os.Stderr, "translation worker failed")
		os.Exit(1)
	}
	
	var job map[string]interface{}
	err = json.Unmarshal(raw[:n], &job)
	if err != nil {
		fmt.Fprintln(os.Stderr, "translation worker failed")
		os.Exit(1)
	}
	
	apiKey := os.Getenv("OPENROUTER_API_KEY")
	if apiKey == "" {
		apiKey = ""
	}
	
	response, err := translate(job, node, apiKey)
	if err != nil {
		fmt.Fprintln(os.Stderr, "translation worker failed")
		os.Exit(1)
	}
	
	encoded, err := json.Marshal(response)
	if err != nil {
		fmt.Fprintln(os.Stderr, "translation worker failed")
		os.Exit(1)
	}
	
	if len(encoded) > MAX_RESPONSE_BYTES {
		fmt.Fprintln(os.Stderr, "translation worker failed")
		os.Exit(1)
	}
	
	os.Stdout.Write(append(encoded, '\n'))
	os.Exit(0)
}
