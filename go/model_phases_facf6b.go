// abstraction-provenance: {"artifact_sha256": "49497b5d91d5168859da6e610e1b3d1947bbde96ff9b12093d4224c59826e5c8", "source_sha256": "facf6bb54fcde84e25cd756a9234dc124fd68f3d9f0f68da5c77c0d64f0dea9a", "target_language": "go"}
// model_phases.py — portiert nach go
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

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

func ModelsForPhase(phase string, override string) ([]string, error) {
	models, ok := PhaseModels[phase]
	if !ok {
		return nil, errors.New("unknown translation phase")
	}
	if override != "" {
		return []string{override}, nil
	}
	return append([]string(nil), models...), nil
}

func NextPhase(nodeState map[string]any, cycleEnd, now float64) (any, error) {
	if now >= cycleEnd {
		return nil, nil
	}
	if !truthy(nodeState["external_finished"]) {
		return "external", nil
	}
	if !truthy(nodeState["hybrid_finished"]) {
		return "hybrid", nil
	}
	return "local", nil
}

// FinishPhase marks an external or hybrid pass complete, including terminal failure.
func FinishPhase(nodeState map[string]any, phase string) error {
	switch phase {
	case "external":
		nodeState["external_finished"] = true
	case "hybrid":
		if !truthy(nodeState["external_finished"]) {
			return errors.New("external phase has not finished")
		}
		nodeState["hybrid_finished"] = true
	case "local":
	default:
		return errors.New("unknown translation phase")
	}
	return nil
}

func CanRetryFailed(entry any, phase string, now ...float64) bool {
	entryMap, ok := entry.(map[string]any)
	if !ok || entryMap["status"] != "failed" {
		return false
	}

	job, ok := entryMap["job"].(map[string]any)
	if !ok {
		return false
	}

	old, _ := job["model_phase"].(string)
	if (old == "external" && phase == "hybrid") ||
		(old == "hybrid" && phase == "local") {
		return true
	}

	failedAt, ok := numeric(entryMap["failed_at"])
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

	current := time.Now().UnixNano() / 1e9
	if len(now) > 0 {
		current = now[0]
	}
	return current-failedAt >= 300
}

type PassFunc func(node, phase string, cycleEnd float64) map[string]any
type SaveFunc func(state map[string]any)

type GatewayOptions struct {
	Clock             func() float64
	Sleep             func(seconds float64)
	Duration          float64
	PendingCollection string
	Priority          any
	RepeatExternal    []string
}

func RunGatewayCycle(
	state map[string]any,
	nodes []string,
	localNodes []string,
	runPass PassFunc,
	save SaveFunc,
	options ...GatewayOptions,
) (map[string]int, error) {
	opts := GatewayOptions{
		Clock:             defaultClock,
		Sleep:             defaultSleep,
		Duration:          6 * 60 * 60,
		PendingCollection: "auftraege",
	}
	if len(options) > 0 {
		provided := options[0]
		if provided.Clock != nil {
			opts.Clock = provided.Clock
		}
		if provided.Sleep != nil {
			opts.Sleep = provided.Sleep
		}
		if provided.Duration != 0 {
			opts.Duration = provided.Duration
		}
		if provided.PendingCollection != "" {
			opts.PendingCollection = provided.PendingCollection
		}
		opts.Priority = provided.Priority
		opts.RepeatExternal = provided.RepeatExternal
	}
	if opts.Duration <= 0 {
		return nil, errors.New("cycle duration must be positive")
	}

	now := opts.Clock()
	cycle, ok := state["modellzyklus"].(map[string]any)
	cycleEnd, hasEnd := numberFromMap(cycle, "ende")
	if !ok || !hasEnd || now >= cycleEnd {
		start := now
		cycleEnd = now + opts.Duration
		cycle = map[string]any{
			"start":  start,
			"ende":   cycleEnd,
			"nodes":  uniqueStrings(nodes),
			"status": map[string]any{},
		}
		if opts.Priority != nil {
			cycle["prioritaet"] = opts.Priority
		}
		state["modellzyklus"] = cycle
		if save != nil {
			save(state)
		}
	}

	cycleEnd, _ = numberFromMap(cycle, "ende")
	cycleStart, _ := numberFromMap(cycle, "start")
	cycleNodes := stringsFromAny(cycle["nodes"])
	status := mapFromAny(cycle["status"])
	cycle["status"] = status

	totals := map[string]int{
		"erzeugt":      0,
		"uebersprungen": 0,
		"verworfen":    0,
		"dateien":      0,
	}
	unassigned := 0

	add := func(result map[string]any) {
		for key := range totals {
			totals[key] += intValue(result[key])
		}
		unassigned += intValue(result["nicht_zugeordnet"])
	}

	finish := func() map[string]int {
		unresolved := 0
		pending := mapFromAny(state[opts.PendingCollection])
		for _, rawEntry := range pending {
			entry, ok := rawEntry.(map[string]any)
			if !ok {
				continue
			}
			job, ok := entry["job"].(map[string]any)
			if !ok || !sameNumber(job["model_cycle"], cycleStart) {
				continue
			}
			if entry["status"] != "completed" || !truthy(entry["accepted"]) {
				unresolved++
			}
		}

		unfinishedNodes := 0
		for _, node := range cycleNodes {
			nodeState := mapFromAny(status[node])
			if !truthy(nodeState["external_finished"]) ||
				!truthy(nodeState["hybrid_finished"]) {
				unfinishedNodes++
			}
		}

		totals["verworfen"] = unassigned + unresolved + unfinishedNodes
		return totals
	}

	idleRounds := 0
	for opts.Clock() < cycleEnd {
		started := 0
		for _, phase := range []string{"external", "hybrid"} {
			for _, node := range cycleNodes {
				if opts.Clock() >= cycleEnd {
					return finish(), nil
				}

				nodeState := mapFromAny(status[node])
				if nodeState == nil {
					nodeState = map[string]any{}
					status[node] = nodeState
				}
				if truthy(nodeState[phase+"_finished"]) {
					continue
				}
				if phase == "hybrid" && !truthy(nodeState["external_finished"]) {
					continue
				}

				result := runPass(node, phase, cycleEnd)
				started += intValue(result["gestartet"])
				add(result)
				if truthy(result["zeitfenster_abgelaufen"]) {
					return finish(), nil
				}
				if !truthy(result["node_nicht_verfuegbar"]) {
					if err := FinishPhase(nodeState, phase); err != nil {
						return nil, err
					}
					if save != nil {
						save(state)
					}
				}
			}
		}

		progress := 0
		for _, node := range cycleNodes {
			if opts.Clock() >= cycleEnd {
				break
			}
			if (!contains(localNodes, node) && !contains(opts.RepeatExternal, node)) ||
				!truthy(mapFromAny(status[node])["hybrid_finished"]) {
				continue
			}

			phase := "external"
			if contains(localNodes, node) {
				phase = "local"
			}
			result := runPass(node, phase, cycleEnd)
			started += intValue(result["gestartet"])
			add(result)
			progress += intValue(result["erzeugt"])
			if truthy(result["zeitfenster_abgelaufen"]) {
				return finish(), nil
			}
		}

		if progress > 0 {
			idleRounds = 0
		}
		if progress == 0 {
			if started > 0 {
				idleRounds = 0
			} else {
				idleRounds++
			}
			if idleRounds >= 2 {
				break
			}
			if started == 0 {
				remaining := cycleEnd - opts.Clock()
				if remaining < 0 {
					remaining = 0
				}
				opts.Sleep(math.Min(15, remaining))
				continue
			}
			remaining := cycleEnd - opts.Clock()
			if remaining <= 0 {
				break
			}
			opts.Sleep(math.Min(30, remaining))
		}
	}

	return finish(), nil
}

func defaultClock() float64 {
	return float64(time.Now().UnixNano()) / 1e9
}

func defaultSleep(seconds float64) {
	if seconds > 0 {
		time.Sleep(time.Duration(seconds * float64(time.Second)))
	}
}

func mapFromAny(value any) map[string]any {
	if result, ok := value.(map[string]any); ok {
		return result
	}
	return nil
}

func stringsFromAny(value any) []string {
	switch items := value.(type) {
	case []string:
		return items
	case []any:
		result := make([]string, 0, len(items))
		for _, item := range items {
			if text, ok := item.(string); ok {
				result = append(result, text)
			}
		}
		return result
	default:
		return nil
	}
}

func uniqueStrings(values []string) []string {
	seen := make(map[string]struct{}, len(values))
	result := make([]string, 0, len(values))
	for _, value := range values {
		if _, exists := seen[value]; exists {
			continue
		}
		seen[value] = struct{}{}
		result = append(result, value)
	}
	return result
}

func contains(values []string, target string) bool {
	for _, value := range values {
		if value == target {
			return true
		}
	}
	return false
}

func truthy(value any) bool {
	switch v := value.(type) {
	case nil:
		return false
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
	default:
		return true
	}
}

func numeric(value any) (float64, bool) {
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

func numberFromMap(values map[string]any, key string) (float64, bool) {
	if values == nil {
		return 0, false
	}
	return numeric(values[key])
}

func sameNumber(value any, target float64) bool {
	number, ok := numeric(value)
	return ok && number == target
}

func intValue(value any) int {
	number, ok := numeric(value)
	if !ok {
		return 0
	}
	return int(number)
}
