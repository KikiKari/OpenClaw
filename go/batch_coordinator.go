// abstraction-provenance: {"artifact_sha256": "4043e64b67875cb4507a4c6a64f97453c888d4e9d9ada683925ab1dceaa474e9", "source_sha256": "79356158ccf6e0f9bc0fda16f3eb6c8afe02a622c9507ad9bd0c510d26852c99", "target_language": "go"}
// batch_coordinator.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_coordinator.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


// Resume a validated Actions batch without changing node identity on retry.
package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"log"
	"runtime"
	"sync"
	"time"

	_ "github.com/mattn/go-sqlite3"
)

var lastRebalance = make(map[string]time.Time)

type Job struct {
	JobID                  string `json:"job_id"`
	Status                 string `json:"status"`
	SourceSHA256           string `json:"source_sha256"`
	SourceLanguage         string `json:"source_language"`
	TargetLanguage         string `json:"target_language"`
	SelectedNode           string `json:"selected_node,omitempty"`
	SelectedDeviceID       string `json:"selected_device_id,omitempty"`
	ExcludedReason         string `json:"excluded_reason,omitempty"`
	SourceText             string `json:"source_text,omitempty"`
	SourceContractVersion  int    `json:"source_contract_version,omitempty"`
}

type Manifest struct {
	RunID      string `json:"run_id"`
	RunAttempt string `json:"run_attempt"`
	Count      int    `json:"count"`
	Jobs       []Job  `json:"jobs"`
}

type Transport interface {
	Available() (map[string]interface{}, error)
}

type Record map[string]interface{}

func rebalancePending(runID, attempt string, records map[string]Record, transport Transport, blocked map[string]bool) {
	key := fmt.Sprintf("%s/%s", runID, attempt)
	now := time.Now()
	if last, exists := lastRebalance[key]; exists && now.Sub(last) < 60*time.Second {
		return
	}
	lastRebalance[key] = now

	var pending []Record
	for _, record := range records {
		if status, ok := record["status"].(string); ok && status == "pending" {
			pending = append(pending, record)
		}
	}
	if len(pending) == 0 {
		return
	}

	availability, err := transport.Available()
	if err != nil {
		dependabotMonitorHealth("gateway_batch", fmt.Sprintf("%s/%s", runID, attempt), "node_pending_rebalance_unavailable")
		return
	}

	nodeIDs, _ := availability["node_ids"].(map[string]interface{})
	manager := loadManager()
	free := manager.NodeSpeicherstatus()

	supported := []string{}
	for _, n := range []string{"node1", "node2", "node3", "node4", "node5", "node6"} {
		if blocked[n] {
			continue
		}
		if val, ok := availability[n].(bool); !ok || !val {
			continue
		}
		if nodeID, ok := nodeIDs[n].(string); !ok || nodeID == "" {
			continue
		}
		if !manager.NodeHatReserve(n, nodeIDs[n].(string), free) {
			continue
		}
		supported = append(supported, n)
	}

	if len(supported) == 0 {
		dependabotMonitorHealth("gateway_batch", fmt.Sprintf("%s/%s", runID, attempt), "node_pending_no_eligible_target")
		return
	}

	counts := make(map[string]int)
	for _, node := range supported {
		for _, record := range records {
			if job, ok := record["job"].(map[string]interface{}); ok {
				if selectedNode, ok := job["selected_node"].(string); ok && selectedNode == node {
					counts[node]++
				}
			}
		}
	}

	sourceCounts := make(map[string]int)
	for _, record := range records {
		if job, ok := record["job"].(map[string]interface{}); ok {
			if sha, ok := job["source_sha256"].(string); ok && sha != "" {
				sourceCounts[sha]++
			}
		}
	}

	for _, record := range pending {
		job, ok := record["job"].(map[string]interface{})
		if !ok {
			continue
		}

		oldNode, _ := job["selected_node"].(string)
		text, ok := job["source_text"].(string)
		if !ok {
			continue
		}

		sha, _ := job["source_sha256"].(string)
		weight := len([]byte(text)) * sourceCounts[sha]

		choices := []string{"node1", "node2", "node3", "node4", "node5", "node6"}
		eligible := []string{}
		for _, node := range choices {
			if !contains(supported, node) {
				continue
			}
			version, _ := job["source_contract_version"].(float64)
			if version == 2 && !contains([]string{"node2", "node3", "node4", "node6"}, node) {
				continue
			}
			eligible = append(eligible, node)
		}

		if len(eligible) == 0 {
			continue
		}

		target := eligible[0]
		minCount := counts[target]
		for _, node := range eligible {
			if counts[node] < minCount {
				target = node
				minCount = counts[node]
			}
		}

		currentValid := contains(eligible, oldNode)
		if oldDeviceID, ok := job["selected_device_id"].(string); ok && currentValid {
			if nodeDevices, ok := nodeIDs[oldNode].(string); ok {
				currentValid = currentValid && oldDeviceID == nodeDevices
			}
		}

		if currentValid && (target == oldNode || counts[oldNode] <= counts[target]+1) {
			continue
		}

		moved := reassignPending(runID, attempt, job["job_id"].(string), target, nodeIDs[target].(string))
		if moved != nil {
			if oldNode != "" {
				counts[oldNode]--
			}
			counts[target]++
			record["job"] = moved
		}
	}
}

func process(manifest Manifest, token string, transport Transport) []Record {
	validateJobs(manifest.Jobs, manifest.Count)
	registerBatch(manifest)

	runID := manifest.RunID
	attempt := manifest.RunAttempt

	existing := make(map[string]Job)
	newItems := []Job{}

	for _, item := range manifest.Jobs {
		record := getJob(runID, attempt, item.JobID)
		if record == nil {
			newItems = append(newItems, item)
		} else {
			original := record["job"].(Job)
			if original.ExcludedReason == "source_contains_credentials" ||
				original.ExcludedReason == "source_too_large" ||
				original.ExcludedReason == "source_invalid_utf8" ||
				original.ExcludedReason == "source_target_ineligible" ||
				original.ExcludedReason == "source_empty" {
				dependabotMonitorHealth("gateway_worker", fmt.Sprintf("%s/%s/%s", runID, attempt, item.JobID), original.ExcludedReason)
			}
			if original.SourceSHA256 != item.SourceSHA256 ||
				original.SourceLanguage != item.SourceLanguage ||
				original.TargetLanguage != item.TargetLanguage {
				log.Fatal("persisted job does not match request")
			}
			existing[item.JobID] = original
		}
	}

	if len(newItems) > 0 {
		newManifest := Manifest{
			RunID:      manifest.RunID,
			RunAttempt: manifest.RunAttempt,
			Count:      manifest.Count,
			Jobs:       newItems,
		}
		for _, job := range prepare(newManifest, token, transport) {
			if job.ExcludedReason == "source_contains_credentials" ||
				job.ExcludedReason == "source_too_large" ||
				job.ExcludedReason == "source_invalid_utf8" ||
				job.ExcludedReason == "source_target_ineligible" ||
				job.ExcludedReason == "source_empty" {
				registerExcluded(runID, attempt, job)
				dependabotMonitorHealth("gateway_worker", fmt.Sprintf("%s/%s/%s", runID, attempt, job.JobID), job.ExcludedReason)
			} else {
				registerJob(runID, attempt, job)
			}
			existing[job.JobID] = job
		}
	}

	records := make(map[string]Record)
	for _, item := range manifest.Jobs {
		records[item.JobID] = getJob(runID, attempt, item.JobID)
	}

	db, err := sql.Open("sqlite3", ":memory:")
	if err != nil {
		log.Fatal(err)
	}
	defer db.Close()

	initDependabotMonitor(db)

	rows, err := db.Query("SELECT scope,state,updated_at FROM provider_health WHERE provider='gateway_worker' AND scope LIKE ?", fmt.Sprintf("%s/%s/%%", runID, attempt))
	if err != nil {
		log.Fatal(err)
	}
	defer rows.Close()

	type Failure struct {
		Scope     string
		Reason    string
		UpdatedAt *int64
	}

	failures := []Failure{}
	for rows.Next() {
		var f Failure
		err := rows.Scan(&f.Scope, &f.Reason, &f.UpdatedAt)
		if err != nil {
			log.Fatal(err)
		}
		failures = append(failures, f)
	}

	var creditRow struct {
		State     string
		UpdatedAt int64
	}
	err = db.QueryRow("SELECT state,updated_at FROM provider_health WHERE provider='gateway_provider_credit' AND scope='openrouter-gateway'").Scan(&creditRow.State, &creditRow.UpdatedAt)
	if err != nil && err != sql.ErrNoRows {
		log.Fatal(err)
	}

	blocked := make(map[string]bool)
	billingLatest := make(map[string]int64)

	for _, failure := range failures {
		jid := ""
		parts := strings.Split(failure.Scope, "/")
		if len(parts) > 0 {
			jid = parts[len(parts)-1]
		}

		if record, exists := records[jid]; !exists || record["status"] != "failed" {
			continue
		}

		node := record["job"].(map[string]interface{})["selected_node"].(string)
		if failure.Reason == "provider_authentication" || failure.Reason == "provider_permission" {
			blocked[node] = true
		} else if failure.Reason == "provider_billing" {
			if failure.UpdatedAt != nil {
				if val, exists := billingLatest[node]; !exists || *failure.UpdatedAt > val {
					billingLatest[node] = *failure.UpdatedAt
				}
			}
		}
	}

	now := time.Now().Unix()
	creditFresh := creditRow.State == "ok" && 0 <= now-creditRow.UpdatedAt && now-creditRow.UpdatedAt <= 900

	recovering := make(map[string]bool)
	for node, stamp := range billingLatest {
		if creditFresh && creditRow.UpdatedAt > stamp && !blocked[node] {
			recovering[node] = true
		}
	}

	for node := range billingLatest {
		if !recovering[node] {
			blocked[node] = true
		}
	}

	if len(recovering) > 0 {
		recoveryAvailability, err := transport.Available()
		if err != nil {
			for node := range recovering {
				blocked[node] = true
			}
		} else {
			nodeIDs, _ := recoveryAvailability["node_ids"].(map[string]interface{})
			manager := loadManager()
			recoverySpace := manager.NodeSpeicherstatus()

			for node := range recovering {
				device, ok := nodeIDs[node].(string)
				if !ok || device == "" {
					blocked[node] = true
					continue
				}

				if val, ok := recoveryAvailability[node].(bool); !ok || !val {
					blocked[node] = true
					continue
				}

				hasPendingWithWrongDevice := false
				for _, record := range records {
					if status, ok := record["status"].(string); ok && status == "pending" {
						if selectedNode, ok := record["job"].(map[string]interface{})["selected_node"].(string); ok && selectedNode == node {
							if selectedDeviceID, ok := record["job"].(map[string]interface{})["selected_device_id"].(string); !ok || selectedDeviceID != device {
								hasPendingWithWrongDevice = true
								break
							}
						}
					}
				}

				if hasPendingWithWrongDevice || !manager.NodeHatReserve(node, device, recoverySpace) {
					blocked[node] = true
				}
			}
		}
	}

	if len(blocked) > 0 {
		availability, err := transport.Available()
		if err != nil {
			// Keep blocked pending jobs and retry after the next health check.
		} else {
			nodeIDs, _ := availability["node_ids"].(map[string]interface{})
			manager := loadManager()
			free := manager.NodeSpeicherstatus()

			candidates := []string{}
			for _, n := range []string{"node1", "node2", "node3", "node4", "node5", "node6"} {
				if blocked[n] {
					continue
				}
				if val, ok := availability[n].(bool); !ok || !val {
					continue
				}
				if nodeID, ok := nodeIDs[n].(string); !ok || nodeID == "" {
					continue
				}
				if !manager.NodeHatReserve(n, nodeID, free) {
					continue
				}
				candidates = append(candidates, n)
			}

			load := make(map[string]int)
			for _, node := range candidates {
				for _, record := range records {
					if status, ok := record["status"].(string); ok && status == "pending" {
						if selectedNode, ok := record["job"].(map[string]interface{})["selected_node"].(string); ok && selectedNode == node {
							load[node]++
						}
					}
				}
			}

			if len(candidates) == 0 {
				hasBlockedPending := false
				for _, record := range records {
					if status, ok := record["status"].(string); ok && status == "pending" {
						if selectedNode, ok := record["job"].(map[string]interface{})["selected_node"].(string); ok && blocked[selectedNode] {
							hasBlockedPending = true
							break
						}
					}
				}
				if hasBlockedPending {
					dependabotMonitorHealth("gateway_batch", fmt.Sprintf("%s/%s", runID, attempt), "node_pending_no_eligible_target")
				}
			}

			for _, item := range manifest.Jobs {
				jid := item.JobID
				record := records[jid]
				if status, ok := record["status"].(string); !ok || status != "pending" {
					continue
				}
				selectedNode, _ := record["job"].(map[string]interface{})["selected_node"].(string)
				if !blocked[selectedNode] {
					continue
				}

				supported := []string{}
				for _, node := range candidates {
					version, _ := record["job"].(map[string]interface{})["source_contract_version"].(float64)
					if version == 2 && !contains([]string{"node2", "node3", "node4", "node6"}, node) {
						continue
					}
					supported = append(supported, node)
				}

				if len(supported) == 0 {
					continue
				}

				node := supported[0]
				minLoad := load[node]
				for _, n := range supported {
					if load[n] < minLoad {
						node = n
						minLoad = load[n]
					}
				}

				changed := reassignPending(runID, attempt, jid, node, nodeIDs[node].(string))
				if changed != nil {
					existing[jid] = changed
					records[jid] = map[string]interface{}{
						"status": record["status"],
						"job":    changed,
					}
					load[node]++
				}
			}
		}
	}

	rebalancePending(runID, attempt, records, transport, blocked)

	for jid, record := range records {
		if status, ok := record["status"].(string); ok && status == "pending" {
			existing[jid] = record["job"].(Job)
		}
	}

	groups := make(map[string][]string)
	for _, item := range manifest.Jobs {
		jid := item.JobID
		status := records[jid]["status"].(string)
		released := records[jid]["released"].(bool)
		if status != "pending" && !(status == "completed" || status == "failed" && !released) {
			node := records[jid]["job"].(map[string]interface{})["selected_node"].(string)
			groups[node] = append(groups[node], jid)
		}
	}

	var mu sync.Mutex
	var wg sync.WaitGroup

	reconcileGroup := func(ids []string) []interface{} {
		results := make([]interface{}, len(ids))
		for i, jid := range ids {
			results[i] = []interface{}{jid, executeOrResume(runID, attempt, existing[jid], transport)}
		}
		return results
	}

	if len(groups) > 0 {
		maxWorkers := len(groups)
		if maxWorkers > 6 {
			maxWorkers = 6
		}
		sem := make(chan struct{}, maxWorkers)

		for _, ids := range groups {
			wg.Add(1)
			go func(groupIDs []string) {
				defer wg.Done()
				sem <- struct{}{}
				result := reconcileGroup(groupIDs)
				mu.Lock()
				for _, res := range result {
					pair := res.([]interface{})
					jid := pair[0].(string)
					record := pair[1].(Record)
					records[jid] = record
				}
				mu.Unlock()
				<-sem
			}(ids)
		}
		wg.Wait()
	}

	busy := make(map[string]bool)
	for _, record := range records {
		status := record["status"].(string)
		if status == "submitted" || status == "unknown" ||
			((status == "completed" || status == "failed") && !record["released"].(bool)) {
			node := record["job"].(map[string]interface{})["selected_node"].(string)
			busy[node] = true
		}
	}
	for node := range blocked {
		busy[node] = true
	}

	candidates := []string{}
	for _, item := range manifest.Jobs {
		jid := item.JobID
		status := records[jid]["status"].(string)
		if status != "pending" {
			continue
		}
		node := records[jid]["job"].(map[string]interface{})["selected_node"].(string)
		if busy[node] {
			continue
		}
		busy[node] = true
		candidates = append(candidates, jid)
	}

	submit := func(jid string) (string, Record) {
		return jid, executeOrResume(runID, attempt, existing[jid], transport)
	}

	if len(candidates) > 0 {
		maxWorkers := len(candidates)
		if maxWorkers > 6 {
			maxWorkers = 6
		}
		sem := make(chan struct{}, maxWorkers)

		for _, jid := range candidates {
			wg.Add(1)
			go func(jobID string) {
				defer wg.Done()
				sem <- struct{}{}
				jidResult, record := submit(jobID)
				mu.Lock()
				records[jidResult] = record
				mu.Unlock()
				<-sem
			}(jid)
		}
		wg.Wait()
	}

	result := make([]Record, len(manifest.Jobs))
	for i, item := range manifest.Jobs {
		result[i] = records[item.JobID]
	}

	return result
}

// Helper functions (need to be implemented based on your actual logic)
func contains(slice []string, item string) bool {
	for _, s := range slice {
		if s == item {
			return true
		}
	}
	return false
}

func dependabotMonitorHealth(provider, scope, reason string) {
	// Implementation needed
}

func loadManager() interface{} {
	// Implementation needed
	return nil
}

func registerBatch(manifest Manifest) {
	// Implementation needed
}

func getJob(runID, attempt, jobID string) Record {
	// Implementation needed
	return nil
}

func prepare(manifest Manifest, token string, transport Transport) []Job {
	// Implementation needed
	return nil
}

func registerExcluded(runID, attempt string, job Job) {
	// Implementation needed
}

func registerJob(runID, attempt string, job Job) {
	// Implementation needed
}

func reassignPending(runID, attempt, jobID, node, deviceID string) map[string]interface{} {
	// Implementation needed
	return nil
}

func executeOrResume(runID, attempt string, job Job, transport Transport) Record {
	// Implementation needed
	return nil
}

func initDependabotMonitor(db *sql.DB) {
	// Implementation needed
}

func validateJobs(jobs []Job, count int) {
	// Implementation needed
}
