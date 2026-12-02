// abstraction-provenance: {"artifact_sha256": "9f92de1ff70c11265b472e7302c0b711b2000c3c7565ce83303afe73ff91f995", "source_sha256": "51f5b34ff6f398ed9eaabc321590a420a098ce02aa3fd8372b46d7bad8523c19", "target_language": "go"}
// check-nodes.ps1 — portiert nach go
// Quelle: powershell, OpenClaw@main:examples/check-nodes.ps1
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"fmt"
	"net/http"
	"os"
	"time"
)

func main() {
	nodes := []string{"http://localhost:8080", "http://localhost:8081"}
	timeoutSeconds := 5

	if len(os.Args) > 1 {
		nodes = os.Args[1:]
	}

	client := &http.Client{
		Timeout: time.Duration(timeoutSeconds) * time.Second,
	}

	for _, node := range nodes {
		resp, err := client.Get(node + "/health")
		if err != nil {
			fmt.Printf("FAIL %s -> %s\n", node, err.Error())
		} else {
			fmt.Printf("OK   %s -> %d\n", node, resp.StatusCode)
			resp.Body.Close()
		}
	}
}
