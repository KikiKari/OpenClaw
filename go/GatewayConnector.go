// abstraction-provenance: {"artifact_sha256": "49875d383f12e35b3b0acf7d4ee15120339e30d02f49e6e281f5bcefc105d65a", "source_sha256": "9dae1ae02d88adc12af0be33e04a09bc63a03cbd30c5de42bce72544cac8891d", "target_language": "go"}
// GatewayConnector.java — portiert nach go
// Quelle: java, OpenClaw@main:examples/GatewayConnector.java
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"context"
	"fmt"
	"net/http"
	"os"
	"time"
)

type GatewayConnector struct {
	client  *http.Client
	baseUrl string
}

func NewGatewayConnector(baseUrl string) *GatewayConnector {
	return &GatewayConnector{
		baseUrl: baseUrl,
		client: &http.Client{
			Timeout: 5 * time.Second,
		},
	}
}

func (g *GatewayConnector) CheckHealth() (int, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, "GET", g.baseUrl+"/health", nil)
	if err != nil {
		return 0, err
	}

	resp, err := g.client.Do(req)
	if err != nil {
		return 0, err
	}
	defer resp.Body.Close()

	return resp.StatusCode, nil
}

func main() {
	url := "http://localhost:8080"
	if len(os.Args) > 1 {
		url = os.Args[1]
	}

	connector := NewGatewayConnector(url)
	status, err := connector.CheckHealth()
	if err != nil {
		fmt.Printf("Error checking health: %v\n", err)
		os.Exit(1)
	}

	fmt.Printf("Gateway %s -> HTTP %d\n", url, status)
}
