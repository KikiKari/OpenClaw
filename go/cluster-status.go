// abstraction-provenance: {"artifact_sha256": "40c39b826efba30999f2f76e0278915d926690e82217e8b765763cf672dc6ab5", "source_sha256": "4014e0481a6bcdf0b187f24f14803d9cc8965cd80dd501cbf5b9be069c10712a", "target_language": "go"}
// cluster-status.rb — portiert nach go
// Quelle: ruby, OpenClaw@main:examples/cluster-status.rb
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"
)

var NODES = func() []string {
	nodes := os.Getenv("OPENCLAW_NODES")
	if nodes == "" {
		nodes = "localhost:8080,localhost:8081"
	}
	return strings.Split(nodes, ",")
}()

type NodeResult struct {
	Node   string `json:"node"`
	Status int    `json:"status"`
	Ok     bool   `json:"ok"`
	Error  string `json:"error,omitempty"`
}

func checkNode(host, port string) NodeResult {
	if port == "" {
		port = "8080"
	}
	
	url := fmt.Sprintf("http://%s:%s/health", host, port)
	
	client := &http.Client{
		Timeout: 3 * time.Second,
	}
	
	req, err := http.NewRequest("GET", url, nil)
	if err != nil {
		return NodeResult{
			Node:   fmt.Sprintf("%s:%s", host, port),
			Status: 0,
			Ok:     false,
			Error:  err.Error(),
		}
	}
	
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	req = req.WithContext(ctx)
	
	response, err := client.Do(req)
	if err != nil {
		return NodeResult{
			Node:   fmt.Sprintf("%s:%s", host, port),
			Status: 0,
			Ok:     false,
			Error:  err.Error(),
		}
	}
	defer response.Body.Close()
	
	statusCode := response.StatusCode
	ok := statusCode == 200
	
	return NodeResult{
		Node:   fmt.Sprintf("%s:%s", host, port),
		Status: statusCode,
		Ok:     ok,
	}
}

func main() {
	var results []NodeResult
	
	for _, node := range NODES {
		parts := strings.Split(node, ":")
		host := parts[0]
		port := ""
		if len(parts) > 1 {
			port = parts[1]
		}
		result := checkNode(host, port)
		results = append(results, result)
	}
	
	for _, r := range results {
		statusSymbol := "✗"
		if r.Ok {
			statusSymbol = "✓"
		}
		fmt.Printf("%s %s — %d\n", statusSymbol, r.Node, r.Status)
	}
}
