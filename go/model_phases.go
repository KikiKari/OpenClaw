// abstraction-provenance: {"artifact_sha256": "fb7898083717862b1ce26cde17f4653a394221ac89b60157dc890ccad87a3e24", "source_sha256": "5bf001ff6b0527b1a03b42a9ae02210c2ace62c9ee2fe6a52ff79da926cb43ba", "target_language": "go"}
// model_phases.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/script-abstractions-manager/scripts/model_phases.py
// Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"fmt"
	"time"
)

var PHASE_MODELS = map[string][]string{
	"external": {
		"openai/gpt-6.1-terra", "openrouter/qwen/qwen3-coder",
		"openrouter/deepseek/deepseek-v3", "openrouter/qwen/qwen3-235b-a22b-2507",
		"openai/gpt-5.6-terra", "openrouter/meta-llama/llama-4-maverick",
		"openai/gpt-5.4-mini", "openai/gpt-5.6-luna", "openai/gpt-5.6-sol",
		"openrouter/auto",
	},
	"hybrid": {
		"openrouter/qwen/qwen3-235b-a22b-2507", "openrouter/qwen/qwen3-coder",
		"openrouter/deepseek/deepseek-v3", "openai/gpt-6.1-terra", "openai/gpt-5.6-terra",
		"ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
		"ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
		"ollama/nemotron-3-nano:4b", "openrouter/auto",
	},
	"local": {
		"ollama/deepcoder:14b-preview-q4_K_M", "ollama/gemma4:12b",
		"ollama/ministral-3:14b", "ollama/deepseek-r1:8b", "ollama/ministral-3:8b",
		"ollama/qwen3:8b", "ollama/nemotron-3-nano:4b", "ollama/gemma4:e4b",
		"ollama/llama3.2:3b",
	},
}

func modelsForPhase(phase string, override *string) ([]string, error) {
	if _, exists := PHASE_MODELS[phase]; !exists {
		return nil, fmt.Errorf("unknown translation phase")
	}
	if override != nil {
		return []string{*override}, nil
	}
	return append([]string(nil), PHASE_MODELS[phase]...), nil
}

func nextPhase(nodeState map[string]interface{}, cycleEnd int64, now int64) *string {
	if now >= cycleEnd {
		return nil
	}
	if finished, ok := nodeState["external_finished"].(bool); !ok || !finished {
		phase := "external"
		return &phase
	}
	if finished, ok := nodeState["hybrid_finished"].(bool); !ok || !finished {
		phase := "hybrid"
		return &phase
	}
	phase := "local"
	return &phase
}

func finishPhase(nodeState map[string]interface{}, phase string) error {
	switch phase {
	case "external":
		nodeState["external_finished"] = true
	case "hybrid":
		if finished, ok := nodeState["external_finished"].(bool); !ok || !finished {
			return fmt.Errorf("external phase has not finished")
		}
		nodeState["hybrid_finished"] = true
	case "local":
		// Do nothing for local phase
	default:
		return fmt.Errorf("unknown translation phase")
	}
	return nil
}

func canRetryFailed(entry map[string]interface{}, phase string, now *int64) bool {
	if status, ok := entry["status"].(string); !ok || status != "failed" {
		return false
	}
	job, ok := entry["job"].(map[string]interface{})
	if !ok {
		return false
	}
	old, _ := job["model_phase"].(string)
	
	if (old == "external" && phase == "hybrid") || (old == "hybrid" && phase == "local") {
		return true
	}
	
	failedAt, isNumber := entry["failed_at"].(float64)
	retryableCapacity := false
	if reason, ok := entry["failure_reason"].(string); ok {
		retryableCapacity = reason == "worker_capacity"
	}
	
	currentTime := time.Now().Unix()
	if now != nil {
		currentTime = int64(*now)
	}
	
	return (old == phase && (phase == "local" || retryableCapacity) &&
		isNumber && (currentTime-int64(failedAt)) >= 300)
}

type RunPassFunc func(node string, phase string, cycleEnd int64) map[string]interface{}
type SaveFunc func(state map[string]interface{})

func runGatewayCycle(
	state map[string]interface{},
	nodes []string,
	localNodes []string,
	runPass RunPassFunc,
	save SaveFunc,
	clock func() int64,
	sleep func(duration int64),
	duration int64,
	pendingCollection string,
	priority *string,
) (map[string]int, error) {
	if duration <= 0 {
		return nil, fmt.Errorf("cycle duration must be positive")
	}
	now := clock()
	var cycle map[string]interface{}
	if c, ok := state["modellzyklus"].(map[string]interface{}); ok {
		if end, ok := c["ende"].(float64); !ok || now >= int64(end) {
			cycle = nil
		} else {
			cycle = c
		}
	} else {
		cycle = nil
	}
	
	if cycle == nil {
		cycle = map[string]interface{}{
			"start": now,
			"ende":  now + duration,
			"nodes": uniqueStrings(nodes),
			"status": map[string]interface{}{},
		}
		if priority != nil {
			cycle["prioritaet"] = *priority
		}
		state["modellzyklus"] = cycle
		save(state)
	}
	
	totals := map[string]int{
		"erzeugt":     0,
		"uebersprungen": 0,
		"verworfen":   0,
		"dateien":     0,
	}
	unassigned := 0
	
	add := func(result map[string]interface{}) {
		for key := range totals {
			if val, ok := result[key].(float64); ok {
				totals[key] += int(val)
			}
		}
		if val, ok := result["nicht_zugeordnet"].(float64); ok {
			unassigned += int(val)
		}
	}
	
	finish := func() map[string]int {
		unresolved := 0
		if pendingEntries, ok := state[pendingCollection].(map[string]interface{}); ok {
			for _, entryInterface := range pendingEntries {
				if entry, ok := entryInterface.(map[string]interface{}); ok {
					if job, ok := entry["job"].(map[string]interface{}); ok {
						if modelCycle, ok := job["model_cycle"].(float64); ok {
							if modelCycle == float64(cycle["start"].(int64)) {
								status, _ := entry["status"].(string)
								accepted, _ := entry["accepted"].(bool)
								if status != "completed" || !accepted {
									unresolved++
								}
							}
						}
					}
				}
			}
		}
		
		unfinishedNodes := 0
		if cycleNodes, ok := cycle["nodes"].([]string); ok {
			if statusMap, ok := cycle["status"].(map[string]interface{}); ok {
				for _, node := range cycleNodes {
					nodeFinished := true
					if nodeStatus, ok := statusMap[node].(map[string]interface{}); ok {
						for _, phase := range []string{"external", "hybrid"} {
							if finished, ok := nodeStatus[phase+"_finished"].(bool); !ok || !finished {
								nodeFinished = false
								break
							}
						}
					} else {
						nodeFinished = false
					}
					if !nodeFinished {
						unfinishedNodes++
					}
				}
			}
		}
		
		totals["verworfen"] = unassigned + unresolved + unfinishedNodes
		return totals
	}
	
	for clock() < int64(cycle["ende"].(float64)) {
		for _, phase := range []string{"external", "hybrid"} {
			if cycleNodes, ok := cycle["nodes"].([]string); ok {
				if statusMap, ok := cycle["status"].(map[string]interface{}); ok {
					for _, node := range cycleNodes {
						if clock() >= int64(cycle["ende"].(float64)) {
							return finish(), nil
						}
						
						nodeState, exists := statusMap[node].(map[string]interface{})
						if !exists {
							newNodeState := map[string]interface{}{}
							statusMap[node] = newNodeState
							nodeState = newNodeState
						}
						
						finishedKey := phase + "_finished"
						if finished, ok := nodeState[finishedKey].(bool); ok && finished {
							continue
						}
						
						if phase == "hybrid" {
							if extFinished, ok := nodeState["external_finished"].(bool); !ok || !extFinished {
								continue
							}
						}
						
						result := runPass(node, phase, int64(cycle["ende"].(float64)))
						add(result)
						
						if zf, ok := result["zeitfenster_abgelaufen"].(bool); ok && zf {
							return finish(), nil
						}
						
						nodeNotAvailable := false
						if na, ok := result["node_nicht_verfuegbar"].(bool); ok {
							nodeNotAvailable = na
						}
						
						started := 1.0
						if s, ok := result["gestartet"].(float64); ok {
							started = s
						}
						
						if !nodeNotAvailable && started > 0 {
							err := finishPhase(nodeState, phase)
							if err != nil {
								return nil, err
							}
							save(state)
						}
					}
				}
			}
		}
		
		progress := 0
		failed := false
		
		if cycleNodes, ok := cycle["nodes"].([]string); ok {
			for _, node := range cycleNodes {
				if clock() >= int64(cycle["ende"].(float64)) {
					break
				}
				
				foundInLocal := false
				for _, localNode := range localNodes {
					if localNode == node {
						foundInLocal = true
						break
					}
				}
				
				statusMap := cycle["status"].(map[string]interface{})
				nodeStatus, nodeExists := statusMap[node].(map[string]interface{})
				hybridFinished := false
				if nodeExists {
					if hf, ok := nodeStatus["hybrid_finished"].(bool); ok {
						hybridFinished = hf
					}
				}
				
				if !foundInLocal || !hybridFinished {
					continue
				}
				
				result := runPass(node, "local", int64(cycle["ende"].(float64)))
				add(result)
				
				if e, ok := result["erzeugt"].(float64); ok {
					progress += int(e)
				}
				
				if v, ok := result["verworfen"].(float64); ok && v > 0 {
					failed = true
				}
				if n, ok := result["node_nicht_verfuegbar"].(bool); ok && n {
					failed = true
				}
				
				if zf, ok := result["zeitfenster_abgelaufen"].(bool); ok && zf {
					return finish(), nil
				}
			}
		}
		
		if progress == 0 {
			pending := false
			if pendingEntries, ok := state[pendingCollection].(map[string]interface{}); ok {
				for _, entryInterface := range pendingEntries {
					if entry, ok := entryInterface.(map[string]interface{}); ok {
						if status, ok := entry["status"].(string); ok && status == "failed" {
							if job, ok := entry["job"].(map[string]interface{}); ok {
								if modelPhase, ok := job["model_phase"].(string); ok {
									validPhase := modelPhase == "external" || modelPhase == "hybrid" || modelPhase == "local"
									if validPhase {
										if failedAt, ok := entry["failed_at"].(float64); ok {
											if cycleStart, ok := cycle["start"].(int64); ok {
												if int64(failedAt) >= cycleStart {
													pending = true
													break
												}
											}
										}
									}
								}
							}
						}
					}
				}
			}
			
			if !(failed || pending) {
				break
			}
			
			remaining := int64(cycle["ende"].(float64)) - clock()
			if remaining <= 0 {
				break
			}
			if remaining > 300 {
				remaining = 300
			}
			sleep(remaining)
		}
	}
	
	return finish(), nil
}

func uniqueStrings(input []string) []string {
	seen := make(map[string]bool)
	result := []string{}
	for _, item := range input {
		if !seen[item] {
			seen[item] = true
			result = append(result, item)
		}
	}
	return result
}

func main() {
	// This would be the entry point if needed
	fmt.Println("Model phases package loaded")
}
