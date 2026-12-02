// abstraction-provenance: {"artifact_sha256": "c54848a39059668943c7992ec7143a0adf12b15a3fe8ba2e7a4e7c87266cddb2", "source_sha256": "f7457ec6452a4969ad6708091f75664b03dee50579a9e0760734e91cbf81285d", "target_language": "go"}
// client.py — portiert nach go
// Quelle: python, OpenClaw@main:openclaw/client.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"time"
)

// GatewayClient HTTP client for a single OpenClaw gateway node.
type GatewayClient struct {
	url     string
	timeout time.Duration
	client  *http.Client
}

// NewGatewayClient creates a new GatewayClient instance.
func NewGatewayClient(url string, timeout int) *GatewayClient {
	// Remove trailing slash from URL if present
	for len(url) > 0 && url[len(url)-1] == '/' {
		url = url[:len(url)-1]
	}

	return &GatewayClient{
		url:     url,
		timeout: time.Duration(timeout) * time.Second,
		client:  &http.Client{},
	}
}

// Health checks the health of the gateway node.
func (g *GatewayClient) Health() (map[string]interface{}, error) {
	ctx, cancel := context.WithTimeout(context.Background(), g.timeout)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, "GET", fmt.Sprintf("%s/health", g.url), nil)
	if err != nil {
		return nil, err
	}

	resp, err := g.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}

	var result map[string]interface{}
	if err := json.Unmarshal(body, &result); err != nil {
		return nil, err
	}

	return result, nil
}

// Send sends a payload to the specified endpoint.
func (g *GatewayClient) Send(payload map[string]interface{}, endpoint string) (map[string]interface{}, error) {
	if endpoint == "" {
		endpoint = "/api/agent"
	}

	data, err := json.Marshal(payload)
	if err != nil {
		return nil, err
	}

	ctx, cancel := context.WithTimeout(context.Background(), g.timeout)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, "POST", fmt.Sprintf("%s%s", g.url, endpoint), bytes.NewBuffer(data))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")

	resp, err := g.client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}

	var result map[string]interface{}
	if err := json.Unmarshal(body, &result); err != nil {
		return nil, err
	}

	return result, nil
}
