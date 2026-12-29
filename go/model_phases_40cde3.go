// abstraction-provenance: {"artifact_sha256": "ecb1e1e91f9960b6f6f0a6a89e2ae069e9940529745802e759eb2482a8d2bd0c", "source_sha256": "40cde3c3a7763544b296ef10a0cfe4d0183d3e7346b66c01eaaeb8f52ebfdf2a", "target_language": "go"}
// model_phases.py — portiert nach go
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

// #!/usr/bin/env -S go run
package modelphases

import (
	"errors"
	"math"
	"time"
)

var PhaseModels = map[string][]string{
	"external": {
		"openrouter/deepseek/deepseek-v4.1-flash-1017",
		"openrouter/z-ai/glm-5.3",
		"openrouter/qwen/qwen3-coder-next",
		"openai/gpt-6-luna",
	},
	"hybrid": {
		"ollama/gemma4:12b",
		"ollama/qwen3.5:9b",
		"openai/gpt-6-luna",
		"openrouter/auto-code",
	},
	"local": {
		"ollama/mimo-v2.6:9b",
		"ollama/qwen3.5:9b",
		"ollama/gemma4:12b",
		"ollama/qwen3.5:4b",
		"ollama/gemma4:e4b",
	},
}

func ModelsForPhase(phase string, override ...string) ([]string, error) {
	models, ok := PhaseModels[phase]
	if !ok {
		return nil, errors.New("unknown translation phase")
	}
	if len(override) > 0 && override[0] != "" {
		return []string{override[0]}, nil
	}
	result := make([]string, len(models))
	copy(result, models)
	return result, nil
}

func NextPhase(nodeState map[string]interface{}, cycleEnd, now float64) interface{} {
	if now >= cycleEnd {
		return nil
	}
	if !truthy(nodeState["external_finished"]) {
		return "external"
	}
	if !truthy(nodeState["hybrid_finished"]) {
		return "hybrid"
	}
	return "local"
}

func FinishPhase(nodeState map[string]interface{}, phase string) error {
	switch phase {
	case "external":
		nodeState["external_finished"] = true
	case "hybrid":
		if !truthy(nodeState["external_finished"]) {
			return errors.New("external phase has not finished")
		}
		nodeState["hybrid_finished"] = true
	case "local":
		// Local passes do not affect phase completion state.
	default:
		return errors.New("unknown translation phase")
	}
	return nil
}

func CanRetryFailed(entry interface{}, phase string, now ...float64) bool {
	entryMap, ok := asMap(entry)
	if !ok || entryMap["status"] != "failed" {
		return false
	}
	job, ok := asMap(entryMap["job"])
	if !ok {
		return false
	}

	old := stringValue(job["model_phase"])
	if (old == "external" && phase == "hybrid") ||
		(old == "hybrid" && phase == "local") {
		return true
	}

	failedAt, ok := numericValue(entryMap["failed_at"])
	if !ok {
		return false
	}
	if _, isBool := entryMap["failed_at"].(bool); isBool {
		return false
	}

	retryableCapacity := entryMap["failure_reason"] == "worker_capacity"
	if old != phase || (phase != "local" && !retryableCapacity) {
		return false
	}

	currentTime := time.Now().UnixNano() / 1e9
	if len(now) > 0 {
		currentTime = now[0]
	}
	return currentTime-failedAt >= 300
}

type PassFunc func(node, phase string, cycleEnd float64) (map[string]interface{}, error)
type SaveFunc func(state map[string]interface{}) error

type GatewayCycleOptions struct {
	Clock             func() float64
	Sleep             func(seconds float64)
	Duration          *float64
	PendingCollection string
	Priority          interface{}
	HasPriority       bool
	RepeatExternal    []string
}

func RunGatewayCycle(
	state map[string]interface{},
	nodes []string,
	localNodes []string,
	runPass PassFunc,
	save SaveFunc,
	options GatewayCycleOptions,
) (map[string]int, error) {
	duration := 6 * 60 * 60.0
	if options.Duration != nil {
		duration = *options.Duration
	}
	if duration <= 0 {
		return nil, errors.New("cycle duration must be positive")
	}

	clock := options.Clock
	if clock == nil {
		clock = func() float64 { return float64(time.Now().UnixNano()) / 1e9 }
	}
	sleep := options.Sleep
	if sleep == nil {
		sleep = func(seconds float64) { time.Sleep(time.Duration(seconds * float64(time.Second))) }
	}
	pendingCollection := options.PendingCollection
	if pendingCollection == "" {
		pendingCollection = "auftraege"
	}

	now := clock()
	cycle, cycleOK := asMap(state["modellzyklus"])
	cycleEnd, _ := numericValue(cycle["ende"])
	if !cycleOK || now >= cycleEnd {
		cycleNodes := uniqueStrings(nodes)
		cycle = map[string]interface{}{
			"start":  now,
			"ende":   now + duration,
			"nodes":  cycleNodes,
			"status": map[string]interface{}{},
		}
		if options.HasPriority {
			cycle["prioritaet"] = options.Priority
		}
		state["modellzyklus"] = cycle
		if err := save(state); err != nil {
			return nil, err
		}
	}

	cycleStart, _ := numericValue(cycle["start"])
	cycleEnd, _ = numericValue(cycle["ende"])
	cycleNodes := stringSlice(cycle["nodes"])
	status, ok := asMap(cycle["status"])
	if !ok {
		status = map[string]interface{}{}
		cycle["status"] = status
	}

	totals := map[string]int{
		"erzeugt":       0,
		"uebersprungen": 0,
		"verworfen":     0,
		"dateien":       0,
	}
	unassigned := 0

	add := func(result map[string]interface{}) {
		for key := range totals {
			totals[key] += intValue(result[key], 0)
		}
		unassigned += intValue(result["nicht_zugeordnet"], 0)
	}

	finish := func() map[string]int {
		unresolved := 0
		pending, _ := asMap(state[pendingCollection])
		for _, rawEntry := range pending {
			entry, ok := asMap(rawEntry)
			if !ok {
				continue
			}
			job, ok := asMap(entry["job"])
			if !ok || !equalValues(job["model_cycle"], cycle["start"]) {
				continue
			}
			if entry["status"] != "completed" || !truthy(entry["accepted"]) {
				unresolved++
			}
		}

		unfinishedNodes := 0
		for _, node := range cycleNodes {
			nodeState, _ := asMap(status[node])
			if !truthy(nodeState["external_finished"]) ||
				!truthy(nodeState["hybrid_finished"]) {
				unfinishedNodes++
			}
		}
		totals["verworfen"] = unassigned + unresolved + unfinishedNodes
		return totals
	}

	for clock() < cycleEnd {
		for _, phase := range []string{"external", "hybrid"} {
			for _, node := range cycleNodes {
				if clock() >= cycleEnd {
					return finish(), nil
				}

				nodeState, ok := asMap(status[node])
				if !ok {
					nodeState = map[string]interface{}{}
					status[node] = nodeState
				}
				if truthy(nodeState[phase+"_finished"]) {
					continue
				}
				if phase == "hybrid" && !truthy(nodeState["external_finished"]) {
					continue
				}

				result, err := runPass(node, phase, cycleEnd)
				if err != nil {
					return nil, err
				}
				add(result)
				if truthy(result["zeitfenster_abgelaufen"]) {
					return finish(), nil
				}
				if !truthy(result["node_nicht_verfuegbar"]) &&
					intValue(result["gestartet"], 1) > 0 {
					if err := FinishPhase(nodeState, phase); err != nil {
						return nil, err
					}
					if err := save(state); err != nil {
						return nil, err
					}
				}
			}
		}

		progress := 0
		failed := false
		for _, node := range cycleNodes {
			if clock() >= cycleEnd {
				break
			}
			_, isLocal := contains(localNodes, node)
			_, isRepeated := contains(options.RepeatExternal, node)
			nodeState, _ := asMap(status[node])
			if (!isLocal && !isRepeated) || !truthy(nodeState["hybrid_finished"]) {
				continue
			}

			phase := "external"
			if isLocal {
				phase = "local"
			}
			result, err := runPass(node, phase, cycleEnd)
			if err != nil {
				return nil, err
			}
			add(result)
			progress += intValue(result["erzeugt"], 0)
			failed = failed || truthy(result["verworfen"]) ||
				truthy(result["node_nicht_verfuegbar"])
			if truthy(result["zeitfenster_abgelaufen"]) {
				return finish(), nil
			}
		}

		if progress == 0 {
			hasPending := false
			pending, _ := asMap(state[pendingCollection])
			for _, rawEntry := range pending {
				entry, ok := asMap(rawEntry)
				if !ok || entry["status"] != "failed" {
					continue
				}
				job, ok := asMap(entry["job"])
				if !ok {
					continue
				}
				phase := stringValue(job["model_phase"])
				if phase != "external" && phase != "hybrid" && phase != "local" {
					continue
				}
				failedAt, ok := numericValue(entry["failed_at"])
				if !ok {
					continue
				}
				if _, isBool := entry["failed_at"].(bool); isBool {
					continue
				}
				if failedAt >= cycleStart {
					hasPending = true
					break
				}
			}

			// Ein fehlender Knoten bleibt unvollständig, soll aber die Manager-Sperre
			// nicht stundenlang halten, wenn keine ausführbare Arbeit mehr vorhanden ist.
			if !failed && !hasPending {
				break
			}
			remaining := cycleEnd - clock()
			if remaining <= 0 {
				break
			}
			sleep(math.Min(300, remaining))
		}
	}

	return finish(), nil
}

func asMap(value interface{}) (map[string]interface{}, bool) {
	result, ok := value.(map[string]interface{})
	return result, ok
}

func numericValue(value interface{}) (float64, bool) {
	switch v := value.(type) {
	case int:
		return float64(v), true
	case int8:
		return float64(v), true
	case int16:
		return float64(v), true
	case int32:
		return float64(v), true
	case int64:
		return float64(v), true
	case uint:
		return float64(v), true
	case uint8:
		return float64(v), true
	case uint16:
		return float64(v), true
	case uint32:
		return float64(v), true
	case uint64:
		return float64(v), true
	case float32:
		return float64(v), true
	case float64:
		return v, true
	default:
		return 0, false
	}
}

func intValue(value interface{}, fallback int) int {
	if n, ok := numericValue(value); ok {
		return int(n)
	}
	return fallback
}

func stringValue(value interface{}) string {
	result, _ := value.(string)
	return result
}

func truthy(value interface{}) bool {
	if value == nil {
		return false
	}
	switch v := value.(type) {
	case bool:
		return v
	case string:
		return v != ""
	case int:
		return v != 0
	case int8:
		return v != 0
	case int16:
		return v != 0
	case int32:
		return v != 0
	case int64:
		return v != 0
	case uint:
		return v != 0
	case uint8:
		return v != 0
	case uint16:
		return v != 0
	case uint32:
		return v != 0
	case uint64:
		return v != 0
	case float32:
		return v != 0
	case float64:
		return v != 0
	case []string:
		return len(v) != 0
	case []interface{}:
		return len(v) != 0
	case map[string]interface{}:
		return len(v) != 0
	default:
		return true
	}
}

func equalValues(a, b interface{}) bool {
	if an, ok := numericValue(a); ok {
		bn, bok := numericValue(b)
		return bok && an == bn
	}
	return a == b
}

func uniqueStrings(values []string) []string {
	seen := make(map[string]bool, len(values))
	result := make([]string, 0, len(values))
	for _, value := range values {
		if !seen[value] {
			seen[value] = true
			result = append(result, value)
		}
	}
	return result
}

func stringSlice(value interface{}) []string {
	switch values := value.(type) {
	case []string:
		return values
	case []interface{}:
		result := make([]string, 0, len(values))
		for _, value := range values {
			if text, ok := value.(string); ok {
				result = append(result, text)
			}
		}
		return result
	default:
		return nil
	}
}

func contains(values []string, target string) (bool, int) {
	for index, value := range values {
		if value == target {
			return true, index
		}
	}
	return false, -1
}
