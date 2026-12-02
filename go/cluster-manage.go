// abstraction-provenance: {"artifact_sha256": "99954be3e6987a4b1230e54aabfff493dca64fb8fc0a40299f1e2eee9f1dcbd7", "source_sha256": "114fbf96a97520dcaaa500856f24e0a322ef5d74f968eb5c209a1df6a3b39a06", "target_language": "go"}
// cluster-manage.ps1 — portiert nach go
// Quelle: powershell, OpenClaw@main:examples/cluster-manage.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"time"
)

// NodeResponse represents the response from a node request
type NodeResponse struct {
	Success    bool   `json:"success"`
	StatusCode int    `json:"status_code"`
	Body       string `json:"body"`
	Error      string `json:"error,omitempty"`
}

// HealthResult represents the result of a health check
type HealthResult struct {
	Node   string `json:"node"`
	Status string `json:"status"`
	Code   int    `json:"code"`
}

func invokeNodeRequest(client *http.Client, uri string, method string) NodeResponse {
	req, err := http.NewRequest(method, uri, nil)
	if err != nil {
		return NodeResponse{Success: false, StatusCode: 0, Error: err.Error()}
	}

	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	req = req.WithContext(ctx)

	resp, err := client.Do(req)
	if err != nil {
		return NodeResponse{Success: false, StatusCode: 0, Error: err.Error()}
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return NodeResponse{Success: false, StatusCode: 0, Error: err.Error()}
	}

	return NodeResponse{
		Success:    true,
		StatusCode: resp.StatusCode,
		Body:       string(body),
	}
}

func healthAction(client *http.Client, nodes []string) {
	var results []HealthResult
	
	for _, node := range nodes {
		r := invokeNodeRequest(client, fmt.Sprintf("%s/health", node), "GET")
		status := "OK"
		if !r.Success {
			status = "FAIL"
		}
		results = append(results, HealthResult{
			Node:   node,
			Status: status,
			Code:   r.StatusCode,
		})
	}

	// Print table header
	fmt.Printf("%-20s %-10s %s\n", "Node", "Status", "Code")
	fmt.Println(strings.Repeat("-", 40))
	
	// Print results
	for _, result := range results {
		fmt.Printf("%-20s %-10s %d\n", result.Node, result.Status, result.Code)
	}

	// Count failed nodes
	failed := 0
	for _, result := range results {
		if result.Status == "FAIL" {
			failed++
		}
	}
	
	if failed > 0 {
		fmt.Fprintf(os.Stderr, "WARNING: %d node(s) unreachable\n", failed)
		os.Exit(1)
	}
}

func restartAction(client *http.Client, nodes []string) {
	for _, node := range nodes {
		fmt.Printf("Restarting %s...\n", node)
		r := invokeNodeRequest(client, fmt.Sprintf("%s/admin/restart", node), "POST")
		if r.Success {
			fmt.Printf("  OK\n")
		} else {
			fmt.Printf("  WARN: %s\n", r.Error)
		}
	}
}

func statusAction(client *http.Client, nodes []string) {
	for _, node := range nodes {
		r := invokeNodeRequest(client, fmt.Sprintf("%s/status", node), "GET")
		if r.Success {
			fmt.Printf("%s: %s\n", node, r.Body)
		} else {
			fmt.Printf("%s: %s\n", node, r.Error)
		}
	}
}

func main() {
	var action string
	var nodesStr string
	var timeoutSec int
	
	flag.StringVar(&action, "action", "Health", "Action to perform (Health, Restart, Logs, Status)")
	flag.StringVar(&nodesStr, "nodes", "http://localhost:8080,http://localhost:8081", "Comma-separated list of nodes")
	flag.IntVar(&timeoutSec, "timeout", 5, "Timeout in seconds")
	
	flag.Parse()
	
	// Validate action
	validActions := map[string]bool{
		"Health": true,
		"Restart": true,
		"Logs": true,
		"Status": true,
	}
	
	if !validActions[action] {
		fmt.Fprintf(os.Stderr, "ERROR: Invalid action '%s'. Valid actions are: Health, Restart, Logs, Status\n", action)
		os.Exit(1)
	}
	
	// Parse nodes
	nodes := strings.Split(nodesStr, ",")
	for i := range nodes {
		nodes[i] = strings.TrimSpace(nodes[i])
	}
	
	// Create HTTP client with timeout
	client := &http.Client{
		Timeout: time.Duration(timeoutSec) * time.Second,
	}
	
	// Execute action
	switch action {
	case "Health":
		healthAction(client, nodes)
	case "Restart":
		restartAction(client, nodes)
	case "Status":
		statusAction(client, nodes)
	}
}
