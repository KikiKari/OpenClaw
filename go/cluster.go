// abstraction-provenance: {"artifact_sha256": "4488541f57ea9a018758c66ee25a9b8f8c3716572c069235d240ae1c0a56af5c", "source_sha256": "d273395243fc246e0a80abc9279dec1092f823c3ce3d8e63970024565a7391a2", "target_language": "go"}
// cluster.py — portiert nach go
// Quelle: python, OpenClaw@main:openclaw/cluster.py
// Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

package cluster

import (
	"sync"
)

// ClusterManager verwaltet einen Pool von OpenClaw-Gateway-Knoten.
type ClusterManager struct {
	nodes []*GatewayClient
}

// NewClusterManager erstellt einen ClusterManager fuer die angegebenen Knoten-URLs.
func NewClusterManager(nodes []string) *ClusterManager {
	clients := make([]*GatewayClient, len(nodes))
	for i, n := range nodes {
		clients[i] = NewGatewayClient(n)
	}
	return &ClusterManager{nodes: clients}
}

// HealthCheck prueft die Gesundheit aller Knoten parallel.
func (c *ClusterManager) HealthCheck() []map[string]interface{} {
	results := make([]map[string]interface{}, len(c.nodes))
	var wg sync.WaitGroup
	for i, client := range c.nodes {
		wg.Add(1)
		go func(i int, client *GatewayClient) {
			defer wg.Done()
			results[i] = checkHealth(client)
		}(i, client)
	}
	wg.Wait()
	return results
}

func checkHealth(client *GatewayClient) map[string]interface{} {
	if err := client.Health(); err != nil {
		return map[string]interface{}{
			"url":    client.URL,
			"status": "error",
			"error":  err.Error(),
		}
	}
	return map[string]interface{}{
		"url":    client.URL,
		"status": "ok",
	}
}

// Broadcast sendet die Nutzlast an alle Knoten.
func (c *ClusterManager) Broadcast(payload map[string]interface{}) []map[string]interface{} {
	results := make([]map[string]interface{}, len(c.nodes))
	for i, n := range c.nodes {
		results[i] = n.Send(payload)
	}
	return results
}
