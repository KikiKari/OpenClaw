// abstraction-provenance: {"artifact_sha256": "534c6690ff5a9555b10b666059e8d8b3c40eade8e2d5c9fd01e9bd5d0873b13d", "source_sha256": "346410da3c81dbcb8b9af0c9eb9c7f689cacedfa73123affe743e6334789d4ed", "target_language": "go"}
// check_nodes.py — portiert nach go
// Quelle: python, workspace@local:skills/multi-nodes-utils/scripts/check_nodes.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"bytes"
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"os"
	"os/exec"
	"sort"
	"strings"
	"time"
)

type NodeConfig map[string]interface{}

type NodeStatus struct {
	ID        string `json:"id"`
	Online    bool   `json:"online"`
	Available bool   `json:"available"`
	Response  string `json:"response"`
}

type StatusOutput struct {
	Timestamp string                `json:"timestamp"`
	Nodes     map[string]NodeStatus `json:"nodes"`
}

type DetailedNode struct {
	Status NodeStatus `json:"status"`
	Config NodeConfig `json:"config"`
}

type DetailedOutput struct {
	Timestamp string                  `json:"timestamp"`
	Nodes     map[string]DetailedNode `json:"nodes"`
}

var nodes = map[string]NodeConfig{
	"node1": {
		"always_available": true,
		"capacity":         "medium",
		"priority":         3,
		"description":      "Gateway",
	},
	"node2": {
		"always_available": false,
		"capacity":         "high",
		"priority":         1,
		"description":      "ARM Server",
	},
	"node3": {
		"always_available": false,
		"capacity":         "medium",
		"priority":         4,
		"description":      "AMD Server",
	},
	"node4": {
		"always_available": false,
		"capacity":         "low",
		"priority":         5,
		"device":            "Redmi Note 11S",
	},
	"node5": {
		"always_available": false,
		"capacity":         "high",
		"priority":         2,
		"device":            "openclaw-node5-abstractions (Lenovo)",
	},
	"node6": {
		"always_available": false,
		"device":            "Lenovo (Docker)",
	},
}

var nodeNames = map[string]map[string]struct{}{
	"node2": {
		"openclaw-node2":                         {},
		"arm64-node":                             {},
		"v2202604104722449961":                   {},
		"v2202604104722449961.taild25fea.ts.net": {},
		"100.82.198.122":                         {},
	},
	"node3": {
		"openclaw-node3":                    {},
		"openclaw-node3.taild25fea.ts.net": {},
		"100.73.154.125":                   {},
	},
	"node4": {
		"openclaw-node4":                 {},
		"redmi-note-11s":                 {},
		"redmi-note-11s.taild25fea.ts.net": {},
		"100.94.134.39":                  {},
	},
	"node5": {
		"openclaw-node5-abstractions":                                      {},
		"7d874bdba2feb66572397b38f6749ac5f910c1e3ba28f85c27929a3ad9103202": {},
	},
	"node6": {
		"openclaw-node6": {},
	},
}

func pythonString(value interface{}) string {
	switch v := value.(type) {
	case nil:
		return "None"
	case bool:
		if v {
			return "True"
		}
		return "False"
	case string:
		return v
	default:
		return fmt.Sprint(v)
	}
}

func fetchNodeStatus() map[string]bool {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	cmd := exec.CommandContext(ctx, "openclaw", "nodes", "status", "--json")
	var stdout bytes.Buffer
	cmd.Stdout = &stdout
	if err := cmd.Run(); err != nil {
		return nil
	}

	var payload map[string]interface{}
	if err := json.Unmarshal(stdout.Bytes(), &payload); err != nil {
		return nil
	}

	rawNodes, ok := payload["nodes"].([]interface{})
	if !ok {
		return nil
	}

	states := make(map[string]bool, len(nodeNames)+1)
	for node := range nodeNames {
		states[node] = false
	}

	for _, rawItem := range rawNodes {
		item, ok := rawItem.(map[string]interface{})
		if !ok {
			continue
		}

		names := make(map[string]struct{})
		for _, key := range []string{"displayName", "nodeId", "remoteIp"} {
			value, exists := item[key]
			if !exists {
				value = ""
			}
			names[strings.ToLower(pythonString(value))] = struct{}{}
		}

		connected, _ := item["connected"].(bool)
		if !connected {
			continue
		}

		for node, aliases := range nodeNames {
			for name := range names {
				if _, found := aliases[name]; found {
					states[node] = true
					break
				}
			}
		}
	}

	states["node1"] = true
	return states
}

func checkNodeStatus(nodeID string, states map[string]bool) NodeStatus {
	if states == nil {
		states = fetchNodeStatus()
	}
	if states == nil {
		return NodeStatus{
			ID:        nodeID,
			Online:    false,
			Available: false,
			Response:  "Status unbekannt",
		}
	}

	online := states[nodeID]
	response := "Nicht verbunden"
	if online {
		response = "Verbunden"
	}
	return NodeStatus{
		ID:        nodeID,
		Online:    online,
		Available: online,
		Response:  response,
	}
}

func printTable(statuses []NodeStatus) {
	fmt.Println()
	fmt.Println(strings.Repeat("=", 90))
	fmt.Printf("%-8s %-12s %-12s %-10s %-10s %s\n",
		"Node", "Status", "Verfügbar", "Kapazität", "Priorität", "Gerät/Beschreibung")
	fmt.Println(strings.Repeat("=", 90))

	for _, status := range statuses {
		config := nodes[status.ID]

		statusIcon := "🔴 Offline"
		if status.Online {
			statusIcon = "🟢 Online"
		}
		availIcon := "❌ Nein"
		if status.Available {
			availIcon = "✅ Ja"
		}

		capacity := "unknown"
		if value, ok := config["capacity"]; ok {
			capacity = pythonString(value)
		}
		priority := "-"
		if value, ok := config["priority"]; ok {
			priority = pythonString(value)
		}
		device := ""
		if value, ok := config["device"]; ok {
			device = pythonString(value)
		} else if value, ok := config["description"]; ok {
			device = pythonString(value)
		}

		fmt.Printf("%-8s %-12s %-12s %-10s %-10s %s\n",
			status.ID, statusIcon, availIcon, capacity, priority, device)
	}

	fmt.Println(strings.Repeat("=", 90))
	fmt.Printf("\nGeprüft am: %s\n", time.Now().Format("2006-01-02 15:04:05"))
}

func timestamp() string {
	return time.Now().Format("2006-01-02T15:04:05.999999")
}

func printJSON(statuses []NodeStatus) error {
	output := DetailedOutput{
		Timestamp: timestamp(),
		Nodes:     make(map[string]DetailedNode, len(statuses)),
	}

	for _, status := range statuses {
		output.Nodes[status.ID] = DetailedNode{
			Status: status,
			Config: nodes[status.ID],
		}
	}

	encoded, err := json.MarshalIndent(output, "", "  ")
	if err != nil {
		return err
	}
	fmt.Println(string(encoded))
	return nil
}

func saveStatuses(path string, statuses []NodeStatus) error {
	output := StatusOutput{
		Timestamp: timestamp(),
		Nodes:     make(map[string]NodeStatus, len(statuses)),
	}
	for _, status := range statuses {
		output.Nodes[status.ID] = status
	}

	encoded, err := json.MarshalIndent(output, "", "  ")
	if err != nil {
		return err
	}
	encoded = append(encoded, '\n')
	return os.WriteFile(path, encoded, 0644)
}

func main() {
	format := flag.String("format", "table", "Output format")
	flag.StringVar(format, "f", "table", "Output format")
	savePath := flag.String("save", "", "Save to file")
	flag.StringVar(savePath, "s", "", "Save to file")
	flag.Parse()

	if len(flag.Args()) > 0 || (*format != "table" && *format != "json") {
		fmt.Fprintln(os.Stderr, "usage: check_nodes [-format table|json] [-save FILE]")
		os.Exit(2)
	}

	fmt.Println("🔍 Prüfe Node-Status...")

	nodeIDs := make([]string, 0, len(nodes))
	for nodeID := range nodes {
		nodeIDs = append(nodeIDs, nodeID)
	}
	sort.Strings(nodeIDs)

	statuses := make([]NodeStatus, 0, len(nodeIDs))
	for _, nodeID := range nodeIDs {
		fmt.Printf("  → %s... ", nodeID)
		os.Stdout.Sync()

		status := checkNodeStatus(nodeID, nil)
		statuses = append(statuses, status)
		if status.Online {
			fmt.Println("✓")
		} else {
			fmt.Println("✗")
		}
	}

	if *format == "table" {
		printTable(statuses)
	} else if err := printJSON(statuses); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}

	if *savePath != "" {
		if err := saveStatuses(*savePath, statuses); err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		fmt.Printf("\n💾 Gespeichert: %s\n", *savePath)
	}

	onlineCount := 0
	for _, status := range statuses {
		if status.Online {
			onlineCount++
		}
	}
	fmt.Printf("\n📊 Zusammenfassung: %d/%d Nodes online\n", onlineCount, len(statuses))
}
