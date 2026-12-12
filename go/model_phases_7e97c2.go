// abstraction-provenance: {"artifact_sha256": "ea3eadd838c2d774f2b6bfcc173cc58af9ffc96cc1f6aaf82e82df4cd24d4d77", "source_sha256": "7e97c2943a2a98c7793d10409722083d11d54efdb0bda40c99be12efcff72f21", "target_language": "go"}
// model_phases.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-12 durch ABSTRACTIONS_MANAGER.py

package model_phases

import (
	"time"
)

// PhaseModels maps execution phases to ordered lists of model identifiers.
var PhaseModels = map[string][]string{
	"external": {
		"openrouter/deepseek/deepseek-v4.1-flash-1017",
		"openrouter/z-ai/glm-5.3",
		"openrouter/qwen/qwen3-coder-next",
		"openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
		"openai/gpt-6-luna",
	},
	"hybrid": {
		"ollama/gemma4:12b",
		"ollama/qwen3.5:9b",
		"openai/gpt-6-luna",
		"openrouter/nvidia/nemotron-3-ultra-550b-a55b:free",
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

// ModelsForPhase returns the list of models for the given phase.
// If override is non-empty, it returns a slice containing only the override.
func ModelsForPhase(phase string, override string) []string {
	models, ok := PhaseModels[phase]
	if !ok {
		panic("unknown translation phase")
	}
	if override != "" {
		return []string{override}
	}
	result := make([]string, len(models))
	copy(result, models)
	return result
}

// NextPhase returns the next eligible phase for a node within a single cycle.
func NextPhase(nodeState map[string]interface{}, cycleEnd, now time.Time) *string {
	if !now.Before(cycleEnd) {
		return nil
	}
	if !nodeStateFinished(nodeState, "external_finished") {
		s := "external"
		return &s
	}
	if !nodeStateFinished(nodeState, "hybrid_finished") {
		s := "hybrid"
		return &s
	}
	s := "local"
	return &s
}

// FinishPhase marks an external or hybrid pass complete, including terminal failure.
func FinishPhase(nodeState map[string]interface{}, phase string) {
	switch phase {
	case "external":
		nodeState["external_finished"] = true
	case "hybrid":
		if !nodeStateFinished(nodeState, "external_finished") {
			panic("external phase has not finished")
		}
		nodeState["hybrid_finished"] = true
	case "local":
		// nothing to do
	default:
		panic("unknown translation phase")
	}
}

// CanRetryFailed determines whether a failed entry can be retried in the given phase.
func CanRetryFailed(entry map[string]interface{}, phase string, now time.Time) bool {
	if !isFailed(entry) {
		return false
	}
	job, ok := entry["job"].(map[string]interface{})
	if !ok {
		return false
	}
	old, ok := job["model_phase"].(string)
	if !ok {
		return false
	}
	if (old == "external" && phase == "hybrid") || (old == "hybrid" && phase == "local") {
		return true
	}
	if old != phase {
		return false
	}
	if phase != "local" {
		retryableCapacity := entry["failure_reason"] == "worker_capacity"
		if !retryableCapacity {
			return false
		}
	}
	failedAt, ok := entry["failed_at"].(float64)
	if !ok {
		return false
	}
	elapsed := now.Sub(time.Unix(int64(failedAt), 0))
	return elapsed >= 5*time.Minute
}

// isFailed checks if the entry has status 'failed'.
func isFailed(entry map[string]interface{}) bool {
	status, ok := entry["status"].(string)
	return ok && status == "failed"
}

// NodeStateFinished checks if the given key exists and is true in nodeState.
func nodeStateFinished(nodeState map[string]interface{}, key string) bool {
	val, ok := nodeState[key]
	if !ok {
		return false
	}
	b, ok := val.(bool)
	return ok && b
}

// RunGatewayCycle runs resumable per-node passes, then local passes within the cycle.
func RunGatewayCycle(state map[string]interface{}, nodes, localNodes []string,
	runPass func(node, phase string, cycleEnd time.Time) map[string]interface{},
	save func(map[string]interface{}),
	clock func() time.Time,
	sleep func(time.Duration),
	duration time.Duration,
	pendingCollection string,
	priority interface{},
) map[string]interface{} {
	if duration <= 0 {
		panic("cycle duration must be positive")
	}
	now := clock()
	cycle, ok := state["modellzyklus"].(map[string]interface{})
	if !ok || !now.Before(time.Unix(int64(cycle["ende"].(float64)), 0)) {
		cycle = map[string]interface{}{
			"start": now.Unix(),
			"ende":  now.Add(duration).Unix(),
			"nodes": uniqueStrings(nodes),
			"status": map[string]interface{}{},
		}
		if priority != nil {
			cycle["prioritaet"] = priority
		}
		state["modellzyklus"] = cycle
		save(state)
	}
	totals := map[string]int{
		"erzeugt":       0,
		"uebersprungen": 0,
		"verworfen":     0,
		"dateien":       0,
	}
	unassigned := 0
	add := func(result map[string]interface{}) {
		for _, key := range []string{"erzeugt", "uebersprungen", "verworfen", "dateien"} {
			if v, ok := result[key].(float64); ok {
				totals[key] += int(v)
			}
		}
		if v, ok := result["nicht_zugeordnet"].(float64); ok {
			unassigned += int(v)
		}
	}
	finish := func() map[string]interface{} {
		unresolved := 0
		pending, ok := state[pendingCollection].(map[string]interface{})
		if !ok {
			pending = map[string]interface{}{}
		}
		for _, entry := range pending {
			entryMap, ok := entry.(map[string]interface{})
			if !ok {
				continue
			}
			job, ok := entryMap["job"].(map[string]interface{})
			if !ok {
				continue
			}
			if job["model_cycle"].(float64) != cycle["start"].(float64) {
				continue
			}
			status, ok := entryMap["status"].(string)
			if !ok || status != "completed" {
				unresolved++
				continue
			}
			if accepted, ok := entryMap["accepted"].(bool); !ok || !accepted {
				unresolved++
			}
		}
		unfinishedNodes := 0
		nodesList, ok := cycle["nodes"].([]interface{})
		if !ok {
			nodesList = []interface{}{}
		}
		for _, n := range nodesList {
			node, ok := n.(string)
			if !ok {
				continue
			}
			nodeStatus, ok := cycle["status"].(map[string]interface{})[node].(map[string]interface{})
			if !ok {
				nodeStatus = map[string]interface{}{}
			}
			externalFinished := nodeStateFinished(nodeStatus, "external_finished")
			hybridFinished := nodeStateFinished(nodeStatus, "hybrid_finished")
			if !(externalFinished && hybridFinished) {
				unfinishedNodes++
			}
		}
		totals["verworfen"] = unassigned + unresolved + unfinishedNodes
		return totals
	}

	for clock().Before(time.Unix(int64(cycle["ende"].(float64)), 0)) {
		for _, phase := range []string{"external", "hybrid"} {
			nodesList, ok := cycle["nodes"].([]interface{})
			if !ok {
				nodesList = []interface{}{}
			}
			for _, n := range nodesList {
				if !clock().Before(time.Unix(int64(cycle["ende"].(float64)), 0)) {
					return finish()
				}
				node, ok := n.(string)
				if !ok {
					continue
				}
				nodeStatus, ok := cycle["status"].(map[string]interface{})[node].(map[string]interface{})
				if !ok {
					nodeStatus = map[string]interface{}{}
					cycle["status"].(map[string]interface{})[node] = nodeStatus
				}
				if nodeStateFinished(nodeStatus, phase+"_finished") {
					continue
				}
				if phase == "hybrid" && !nodeStateFinished(nodeStatus, "external_finished") {
					continue
				}
				result := runPass(node, phase, time.Unix(int64(cycle["ende"].(float64)), 0))
				add(result)
				if result["zeitfenster_abgelaufen"] == true {
					return finish()
				}
				if result["node_nicht_verfuegbar"] != true && result["gestartet"].(float64) > 0 {
					FinishPhase(nodeStatus, phase)
					save(state)
				}
			}
		}
		progress := 0
		failed := false
		nodesList, ok := cycle["nodes"].([]interface{})
		if !ok {
			nodesList = []interface{}{}
		}
		for _, n := range nodesList {
			if !clock().Before(time.Unix(int64(cycle["ende"].(float64)), 0)) {
				break
			}
			node, ok := n.(string)
			if !ok {
				continue
			}
			if !contains(localNodes, node) {
				continue
			}
			nodeStatus, ok := cycle["status"].(map[string]interface{})[node].(map[string]interface{})
			if !ok {
				nodeStatus = map[string]interface{}{}
			}
			if !nodeStateFinished(nodeStatus, "hybrid_finished") {
				continue
			}
			result := runPass(node, "local", time.Unix(int64(cycle["ende"].(float64)), 0))
			add(result)
			if v, ok := result["erzeugt"].(float64); ok {
				progress += int(v)
			}
			if result["verworfen"] == true || result["node_nicht_verfuegbar"] == true {
				failed = true
			}
			if result["zeitfenster_abgelaufen"] == true {
				return finish()
			}
		}
		if progress == 0 {
			pending := false
			pendingMap, ok := state[pendingCollection].(map[string]interface{})
			if !ok {
				pendingMap = map[string]interface{}{}
			}
			for _, entry := range pendingMap {
				entryMap, ok := entry.(map[string]interface{})
				if !ok {
					continue
				}
				if !isFailed(entryMap) {
					continue
				}
				job, ok := entryMap["job"].(map[string]interface{})
				if !ok {
					continue
				}
				modelPhase, ok := job["model_phase"].(string)
				if !ok || (modelPhase != "external" && modelPhase != "hybrid" && modelPhase != "local") {
					continue
				}
				failedAt, ok := entryMap["failed_at"].(float64)
				if !ok {
					continue
				}
				if failedAt < float64(cycle["start"].(float64)) {
					continue
				}
				pending = true
				break
			}
			if !failed && !pending {
				break
			}
			remaining := time.Unix(int64(cycle["ende"].(float64)), 0).Sub(clock())
			if remaining <= 0 {
				break
			}
			if remaining > 5*time.Minute {
				remaining = 5 * time.Minute
			}
			sleep(remaining)
		}
	}
	return finish()
}

// contains checks if a string slice contains a given string.
func contains(slice []string, item string) bool {
	for _, s := range slice {
		if s == item {
			return true
		}
	}
	return false
}

// uniqueStrings returns a slice of unique strings from the input slice, preserving order.
func uniqueStrings(slice []string) []string {
	seen := make(map[string]bool)
	result := []string{}
	for _, s := range slice {
		if !seen[s] {
			seen[s] = true
			result = append(result, s)
		}
	}
	return result
}
