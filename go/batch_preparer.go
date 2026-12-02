// abstraction-provenance: {"artifact_sha256": "fd0162e8ca1d0715b46ae599541d6beeb28faca4b028532756a70105ceca13ce", "source_sha256": "1b3d4270ebf1e5e7b0b5c73ef171b82d09fdbe43acc20a1e2f8a8359f379ef7a", "target_language": "go"}
// batch_preparer.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:work/abstractions-observer/batch_preparer.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bytes"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync"

	"github.com/google/uuid"
)

const (
	SCRIPTS_PATH = "/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts"
	MAX_WORKERS  = 4
)

var SCRIPTS = filepath.Join(SCRIPTS_PATH, "scripts")

type SourceExcluded struct {
	Reason string
}

func (e *SourceExcluded) Error() string {
	if e.Reason == "source_contains_credentials" {
		return "source contains excluded credentials"
	}
	return e.Reason
}

type ArtifactEvidence struct {
	Repository   string
	Path         string
	CommitSHA    string
	ContentSHA256 string
	Reason       string
}

type Manager interface {
	GetQUELLSPRACHEN() map[string]string
	GetMAXBYTES() int64
	GetZIELSPRACHEN() map[string]map[string]string
	NodeHatReserve(node string, nodeID string, free map[string]int64) bool
	NodeSpeicherstatus() map[string]int64
	ZielsprachenFuer(sourceLanguage string, text string) []string
	SystemAnweisung(targetLanguage string) string
	MarkupHinweis(sourceLanguage, targetLanguage string) string
	EnthaeltZugangsdaten(content []byte) bool
}

// Mock implementation - replace with actual manager loading logic
func loadManager() (Manager, error) {
	// This would need to be implemented to load the Python module
	// For now, returning a mock implementation
	return &MockManager{}, nil
}

type MockManager struct{}

func (m *MockManager) GetQUELLSPRACHEN() map[string]string {
	return map[string]string{".txt": "text"}
}

func (m *MockManager) GetMAXBYTES() int64 {
	return 1024 * 1024 // 1MB
}

func (m *MockManager) GetZIELSPRACHEN() map[string]map[string]string {
	return map[string]map[string]string{
		"de": {"bezeichnung": "Deutsch"},
		"en": {"bezeichnung": "English"},
	}
}

func (m *MockManager) NodeHatReserve(node string, nodeID string, free map[string]int64) bool {
	return true
}

func (m *MockManager) NodeSpeicherstatus() map[string]int64 {
	return map[string]int64{"node1": 1000000}
}

func (m *MockManager) ZielsprachenFuer(sourceLanguage string, text string) []string {
	return []string{"de", "en"}
}

func (m *MockManager) SystemAnweisung(targetLanguage string) string {
	return "Translate the following text"
}

func (m *MockManager) MarkupHinweis(sourceLanguage, targetLanguage string) string {
	return ""
}

func (m *MockManager) EnthaeltZugangsdaten(content []byte) bool {
	return false
}

func apiJSON(endpoint string, token string) (map[string]interface{}, error) {
	// Mock API call - implement actual HTTP request
	req, err := http.NewRequest("GET", "https://api.github.com"+endpoint, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Authorization", "token "+token)
	
	client := &http.Client{}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	
	var result map[string]interface{}
	if err := json.NewDecoder(resp.Body).Decode(&result); err != nil {
		return nil, err
	}
	
	return result, nil
}

func validateJobs(jobs []interface{}, count int) error {
	// Implement validation logic
	return nil
}

func fetchSource(item map[string]interface{}, token string, manager Manager) (string, error) {
	sourcePath, _ := item["source_path"].(string)
	sourceCommit, _ := item["source_commit"].(string)
	sourceRepository, _ := item["source_repository"].(string)
	
	path := url.QueryEscape(sourcePath)
	query := url.Values{"ref": []string{sourceCommit}}.Encode()
	
	data, err := apiJSON(fmt.Sprintf("/repos/%s/contents/%s?%s", sourceRepository, path, query), token)
	if err != nil {
		return "", fmt.Errorf("source content unavailable: %v", err)
	}
	
	dataType, _ := data["type"].(string)
	encoding, _ := data["encoding"].(string)
	if dataType != "file" || encoding != "base64" {
		return "", fmt.Errorf("source content unavailable")
	}
	
	content, _ := data["content"].(string)
	raw, err := base64.StdEncoding.DecodeString(content)
	if err != nil {
		return "", fmt.Errorf("failed to decode content: %v", err)
	}
	
	sourceSHA256, _ := item["source_sha256"].(string)
	hash := sha256.Sum256(raw)
	if hex.EncodeToString(hash[:]) != sourceSHA256 {
		return "", fmt.Errorf("source identity mismatch")
	}
	
	ext := strings.ToLower(filepath.Ext(sourcePath))
	if manager.GetQUELLSPRACHEN()[ext] != item["source_language"] {
		return "", fmt.Errorf("source language mismatch")
	}
	
	// Check for credentials exclusion
	evidence := ArtifactEvidence{
		Repository:    sourceRepository,
		Path:          sourcePath,
		CommitSHA:     sourceCommit,
		ContentSHA256: sourceSHA256,
		Reason:        "source_contains_credentials",
	}
	
	if int64(len(raw)) > manager.GetMAXBYTES() {
		largeEvidence := ArtifactEvidence{
			Repository:    evidence.Repository,
			Path:          evidence.Path,
			CommitSHA:     evidence.CommitSHA,
			ContentSHA256: evidence.ContentSHA256,
			Reason:        "source_too_large",
		}
		// In real implementation, connect to DB and assess exclusion
		return "", &SourceExcluded{Reason: "source_too_large"}
	}
	
	// Check for credential source exclusion
	// In real implementation, connect to DB and check exclusion
	
	if manager.EnthaeltZugangsdaten(raw) {
		// In real implementation, exclude credential source in DB
		return "", &SourceExcluded{Reason: "source_contains_credentials"}
	}
	
	text := string(raw)
	if !isValidUTF8(raw) {
		invalidEvidence := ArtifactEvidence{
			Repository:    evidence.Repository,
			Path:          evidence.Path,
			CommitSHA:     evidence.CommitSHA,
			ContentSHA256: evidence.ContentSHA256,
			Reason:        "source_invalid_utf8",
		}
		// In real implementation, connect to DB and assess exclusion
		return "", &SourceExcluded{Reason: "source_invalid_utf8"}
	}
	
	if strings.TrimSpace(text) == "" {
		emptyEvidence := ArtifactEvidence{
			Repository:    evidence.Repository,
			Path:          evidence.Path,
			CommitSHA:     evidence.CommitSHA,
			ContentSHA256: evidence.ContentSHA256,
			Reason:        "source_empty",
		}
		// In real implementation, connect to DB and assess exclusion
		return "", &SourceExcluded{Reason: "source_empty"}
	}
	
	return text, nil
}

func isValidUTF8(data []byte) bool {
	_, err := utf8Validate(data)
	return err == nil
}

func utf8Validate(data []byte) (string, error) {
	return string(data), nil // Simplified - real implementation needed
}

func prepare(manifest map[string]interface{}, token string, transport Transport) ([]map[string]interface{}, error) {
	jobsInterface, ok := manifest["jobs"].([]interface{})
	if !ok {
		return nil, fmt.Errorf("invalid jobs format")
	}
	
	count, _ := manifest["count"].(int)
	if err := validateJobs(jobsInterface, count); err != nil {
		return nil, err
	}
	
	manager, err := loadManager()
	if err != nil {
		return nil, err
	}
	
	available := transport.Available()
	nodeIDs, ok := available["node_ids"].(map[string]interface{})
	if !ok {
		return nil, fmt.Errorf("node identities unavailable")
	}
	
	free := manager.NodeSpeicherstatus()
	
	grouped := make(map[string][]map[string]interface{})
	for _, item := range jobsInterface {
		itemMap, ok := item.(map[string]interface{})
		if !ok {
			continue
		}
		
		key := fmt.Sprintf("%s:%s:%s:%s:%s",
			itemMap["source_repository"],
			itemMap["source_commit"],
			itemMap["source_path"],
			itemMap["source_sha256"],
			itemMap["source_language"])
		
		if _, exists := grouped[key]; !exists {
			grouped[key] = []map[string]interface{}{}
		}
		grouped[key] = append(grouped[key], itemMap)
	}
	
	jobs := []map[string]interface{}{}
	assigned := make(map[string]int)
	
	type GroupResult struct {
		Text  string
		Error error
	}
	
	fetchGroup := func(items []map[string]interface{}) (string, error) {
		return fetchSource(items[0], token, manager)
	}
	
	groups := [][]map[string]interface{}{}
	for _, group := range grouped {
		groups = append(groups, group)
	}
	
	results := make([]GroupResult, len(groups))
	
	if len(groups) > 0 {
		workers := min(MAX_WORKERS, len(groups))
		semaphore := make(chan struct{}, workers)
		resultChan := make(chan struct {
			index  int
			result GroupResult
		}, len(groups))
		
		var wg sync.WaitGroup
		
		for i, group := range groups {
			wg.Add(1)
			go func(index int, items []map[string]interface{}) {
				defer wg.Done()
				semaphore <- struct{}{}
				defer func() { <-semaphore }()
				
				text, err := fetchGroup(items)
				var sourceErr error
				if se, ok := err.(*SourceExcluded); ok {
					sourceErr = se
				}
				
				resultChan <- struct {
					index  int
					result GroupResult
				}{index, GroupResult{text, sourceErr}}
			}(i, group)
		}
		
		go func() {
			wg.Wait()
			close(resultChan)
		}()
		
		for result := range resultChan {
			results[result.index] = result.result
		}
	}
	
	for i, items := range groups {
		result := results[i]
		
		if result.Error != nil {
			if sourceExcluded, ok := result.Error.(*SourceExcluded); ok {
				for _, item := range items {
					attemptID := generateAttemptID(manifest, item)
					job := cloneMap(item)
					job["attempt_id"] = attemptID
					job["excluded_reason"] = sourceExcluded.Reason
					jobs = append(jobs, job)
				}
			}
			continue
		}
		
		text := result.Text
		permitted := make(map[string]bool)
		for _, lang := range manager.ZielsprachenFuer(items[0]["source_language"].(string), text) {
			permitted[lang] = true
		}
		
		eligibleItems := []map[string]interface{}{}
		for _, item := range items {
			targetLang, _ := item["target_language"].(string)
			if permitted[targetLang] {
				eligibleItems = append(eligibleItems, item)
				continue
			}
			
			evidence := ArtifactEvidence{
				Repository:    item["source_repository"].(string),
				Path:          item["source_path"].(string),
				CommitSHA:     item["source_commit"].(string),
				ContentSHA256: item["source_sha256"].(string),
				Reason:        "source_target_ineligible",
			}
			
			// In real implementation, connect to DB and assess exclusion
			
			attemptID := generateAttemptID(manifest, item)
			job := cloneMap(item)
			job["attempt_id"] = attemptID
			job["excluded_reason"] = "source_target_ineligible"
			jobs = append(jobs, job)
		}
		
		if len(eligibleItems) == 0 {
			continue
		}
		
		choices := []string{"node1", "node2", "node3", "node4", "node5", "node6"}
		eligible := []string{}
		
		for _, node := range choices {
			nodeAvailable, _ := available[node].(bool)
			nodeID, nodeIDExists := nodeIDs[node].(string)
			
			if nodeAvailable && nodeIDExists && nodeID != "" && manager.NodeHatReserve(node, nodeID, free) {
				eligible = append(eligible, node)
			}
		}
		
		if len(eligible) == 0 {
			return nil, fmt.Errorf("no verified node has required storage reserve")
		}
		
		for _, item := range eligibleItems {
			// Balance new work only. Persisted attempts retain their original node.
			node := getNodeWithMinAssignment(eligible, assigned)
			assigned[node] = assigned[node] + 1
			
			// Recheck target eligibility for each source-target pair, especially CSS.
			targetLang, _ := item["target_language"].(string)
			if !permitted[targetLang] {
				return nil, fmt.Errorf("target not eligible for source")
			}
			
			sourceLang, _ := item["source_language"].(string)
			if !contains(manager.ZielsprachenFuer(sourceLang, text), targetLang) {
				return nil, fmt.Errorf("target not eligible for source")
			}
			
			attemptID := generateAttemptID(manifest, item)
			
			job := map[string]interface{}{
				"job_id":             item["job_id"],
				"attempt_id":         attemptID,
				"selected_node":      node,
				"selected_device_id": nodeIDs[node],
				"source":             item["source_path"],
				"source_name":        filepath.Base(item["source_path"].(string)),
				"source_text":        text,
				"source_sha256":      item["source_sha256"],
				"source_language":    item["source_language"],
				"target_language":     targetLang,
				"target_description": manager.GetZIELSPRACHEN()[targetLang]["bezeichnung"],
				"system_prompt":     manager.SystemAnweisung(targetLang),
				"model_settings": map[string]interface{}{
					"models":          []string{}, // manager.MODELLE
					"attempts":        2,
					"timeout_seconds": 60,
				},
				"markup_hint": manager.MarkupHinweis(sourceLang, targetLang),
			}
			
			// Only nodes updated and restarted with v2 may receive a correction.
			correctionNodes := map[string]bool{"node2": true, "node3": true, "node4": true, "node6": true}
			if correctionNodes[node] {
				// In real implementation, call propose function
				// correction := propose(text, item["source_sha256"].(string), sourceLang)
				// if correction != nil {
				//     mergeMaps(job, correction)
				// }
			}
			
			jobs = append(jobs, job)
		}
	}
	
	return jobs, nil
}

func generateAttemptID(manifest map[string]interface{}, item map[string]interface{}) string {
	runID, _ := manifest["run_id"].(string)
	runAttempt, _ := manifest["run_attempt"].(string)
	jobID, _ := item["job_id"].(string)
	
	namespaceURL := uuid.MustParse("6ba7b811-9dad-11d1-80b4-00c04fd430c8") // NAMESPACE_URL
	name := fmt.Sprintf("openclaw-actions:%s:%s:%s", runID, runAttempt, jobID)
	
	uuid5 := uuid.NewSHA1(namespaceURL, []byte(name))
	return uuid5.String()
}

func cloneMap(original map[string]interface{}) map[string]interface{} {
	cloned := make(map[string]interface{})
	for key, value := range original {
		cloned[key] = value
	}
	return cloned
}

func getNodeWithMinAssignment(eligible []string, assigned map[string]int) string {
	if len(eligible) == 0 {
		return ""
	}
	
	minNode := eligible[0]
	minCount := assigned[minNode]
	
	for _, node := range eligible[1:] {
		if assigned[node] < minCount {
			minNode = node
			minCount = assigned[node]
		}
	}
	
	return minNode
}

func contains(slice []string, item string) bool {
	for _, s := range slice {
		if s == item {
			return true
		}
	}
	return false
}

func min(a, b int) int {
	if a < b {
		return a
	}
	return b
}

type Transport interface {
	Available() map[string]interface{}
}

type MockTransport struct{}

func (t *MockTransport) Available() map[string]interface{} {
	return map[string]interface{}{
		"node_ids": map[string]interface{}{
			"node1": "device1",
			"node2": "device2",
		},
		"node1": true,
		"node2": true,
	}
}

func main() {
	// Example usage
	manifest := map[string]interface{}{
		"jobs": []interface{}{
			map[string]interface{}{
				"job_id":           "1",
				"source_repository": "repo1",
				"source_commit":    "commit1",
				"source_path":      "path1.txt",
				"source_sha256":    "sha256hash",
				"source_language":  "en",
				"target_language":  "de",
			},
		},
		"count":      1,
		"run_id":     "run123",
		"run_attempt": "1",
	}
	
	token := "your-token-here"
	transport := &MockTransport{}
	
	jobs, err := prepare(manifest, token, transport)
	if err != nil {
		fmt.Printf("Error: %v\n", err)
		return
	}
	
	fmt.Printf("Prepared %d jobs\n", len(jobs))
	for _, job := range jobs {
		fmt.Printf("Job: %+v\n", job)
	}
}
