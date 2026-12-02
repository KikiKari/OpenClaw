// abstraction-provenance: {"artifact_sha256": "44f17e3c609239ad4fa206ad251c3becc85697c208c9dea9d0eaa4f58c3654ff", "source_sha256": "0ddf6eb5c981851b5be274e42b67906239d67dd8aa2d938e70eea7372f07c614", "target_language": "go"}
// cluster-ops.sh — portiert nach go
// Quelle: shell, OpenClaw@main:examples/cluster-ops.sh
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// OpenClaw cluster operations — health check, restart, log tail

package main

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"
)

var (
	nodes   = []string{"localhost:8080", "localhost:8081"}
	timeout = 5 * time.Second
)

func init() {
	if envNodes := os.Getenv("OPENCLAW_NODES"); envNodes != "" {
		nodes = strings.Split(envNodes, " ")
	}
}

func usage() {
	fmt.Fprintf(os.Stderr, "Usage: %s [health|restart|logs]\n", os.Args[0])
	os.Exit(1)
}

func health() bool {
	var ok, fail int
	var mu sync.Mutex
	var wg sync.WaitGroup

	client := &http.Client{Timeout: timeout}

	for _, node := range nodes {
		wg.Add(1)
		go func(n string) {
			defer wg.Done()
			url := fmt.Sprintf("http://%s/health", n)
			resp, err := client.Get(url)
			if err != nil || resp.StatusCode < 200 || resp.StatusCode >= 300 {
				fmt.Printf("  FAIL  %s\n", n)
				mu.Lock()
				fail++
				mu.Unlock()
			} else {
				fmt.Printf("  OK    %s\n", n)
				mu.Lock()
				ok++
				mu.Unlock()
			}
			if resp != nil {
				resp.Body.Close()
			}
		}(node)
	}

	wg.Wait()
	fmt.Printf("--- %d OK / %d FAIL\n", ok, fail)
	return fail == 0
}

func restart() {
	client := &http.Client{Timeout: timeout}

	for _, node := range nodes {
		fmt.Printf("Restarting %s...\n", node)
		url := fmt.Sprintf("http://%s/admin/restart", node)
		req, _ := http.NewRequest("POST", url, nil)
		resp, err := client.Do(req)
		if err != nil {
			fmt.Printf("  WARNING: %s did not respond\n", node)
		} else {
			resp.Body.Close()
		}
	}
}

func logs(node string) {
	fmt.Printf("Streaming logs from %s (Ctrl+C to stop)...\n", node)
	url := fmt.Sprintf("http://%s/logs/stream", node)
	
	client := &http.Client{}
	resp, err := client.Get(url)
	if err != nil {
		fmt.Printf("Error connecting to %s: %v\n", node, err)
		return
	}
	defer resp.Body.Close()

	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		fmt.Printf("Error: received status code %d from %s\n", resp.StatusCode, node)
		return
	}

	// Stream response to stdout
	_, err = io.Copy(os.Stdout, resp.Body)
	if err != nil && err != io.EOF {
		fmt.Printf("Error reading stream: %v\n", err)
	}
}

func main() {
	ctx := context.Background()
	
	command := "health"
	if len(os.Args) > 1 {
		command = os.Args[1]
	}

	switch command {
	case "health":
		if !health() {
			os.Exit(1)
		}
	case "restart":
		restart()
	case "logs":
		node := nodes[0]
		if len(os.Args) > 2 && os.Args[2] != "" {
			node = os.Args[2]
		}
		logs(node)
	default:
		usage()
	}
}
