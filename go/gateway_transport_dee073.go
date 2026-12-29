// abstraction-provenance: {"artifact_sha256": "e079af3e17465d6da71a3a686a87ba7ef74ff64a378d8c46c063f5f824f55721", "source_sha256": "dee073b71ed62ff77e8afb8d91e3d2effd830203f22544571f4242b1d3f226ff", "target_language": "go"}
// gateway_transport.py — portiert nach go
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/gateway_transport.py
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

package gatewaytransport

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"reflect"
	"regexp"
	"sort"
	"strings"
	"time"

	"github.com/google/uuid"
)

type TransportUnresolved struct {
	Message string
}

func (e *TransportUnresolved) Error() string {
	return e.Message
}

func unresolved(message string) error {
	return &TransportUnresolved{Message: message}
}

var failureReasons = map[string]struct{}{
	"provider_billing": {}, "provider_authentication": {}, "provider_permission": {},
	"provider_rate_limit": {}, "provider_invalid_request": {}, "provider_model_unavailable": {},
	"provider_server_error": {}, "provider_timeout": {}, "provider_transport": {},
	"provider_invalid_response": {}, "provider_http_error": {}, "provider_response_too_large": {},
	"provider_invalid_json": {}, "provider_missing_fields": {}, "provider_incomplete_finish": {},
	"provider_empty_content": {}, "provider_usage_limit": {}, "worker_failed": {},
	"worker_input_or_system": {}, "worker_invalid_job": {}, "worker_node_mismatch": {},
	"worker_credential_missing": {}, "worker_invalid_settings": {}, "worker_response_too_large": {},
	"worker_exit_nonzero": {}, "worker_unavailable": {}, "worker_job_already_admitted": {},
	"worker_capacity": {}, "node_process_restarted": {}, "worker_invalid_response": {},
	"source_correction_unsupported": {}, "source_correction_source_hash_mismatch": {},
	"source_correction_corrected_hash_mismatch": {}, "source_correction_rejected": {},
}

var modelPattern = regexp.MustCompile(`^[A-Za-z0-9_.:/-]{1,160}$`)
var codePattern = regexp.MustCompile(`^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$`)
var secretPattern = regexp.MustCompile(`(?i)^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)`)

func FailureReason(status any) string {
	m, ok := stringMap(status)
	if !ok {
		return "unspecified"
	}
	reason, ok := m["reason"].(string)
	if !ok {
		return "unspecified"
	}
	if _, ok := failureReasons[reason]; !ok {
		return "unspecified"
	}
	return reason
}

func SafeDiagnostics(status any) []map[string]any {
	m, ok := stringMap(status)
	if !ok {
		return []map[string]any{}
	}
	raw, ok := m["diagnostics"].([]any)
	if !ok {
		return []map[string]any{}
	}
	result := make([]map[string]any, 0)
	limit := len(raw)
	if limit > 48 {
		limit = 48
	}
	for _, value := range raw[:limit] {
		item, ok := stringMap(value)
		if !ok {
			continue
		}
		model, modelOK := item["model"].(string)
		provider, providerOK := item["provider"].(string)
		reason, reasonOK := item["reason"].(string)
		if !modelOK || !modelPattern.MatchString(model) || !providerOK ||
			(provider != "openai" && provider != "openrouter" && provider != "ollama" && provider != "docker") ||
			!reasonOK {
			continue
		}
		if _, ok := failureReasons[reason]; !ok {
			continue
		}
		detail := map[string]any{
			"model": model, "provider": provider, "reason": reason,
		}
		if code, ok := integerValue(item["http_status"]); ok && code >= 100 && code <= 599 {
			detail["http_status"] = code
		}
		if code, ok := integerValue(item["error_code"]); ok && code >= -2147483648 && code <= 2147483647 {
			detail["error_code"] = code
		} else if code, ok := item["error_code"].(string); ok && codePattern.MatchString(code) && !secretPattern.MatchString(code) {
			detail["error_code"] = code
		}
		if errorType, ok := item["error_type"].(string); ok && codePattern.MatchString(errorType) && !secretPattern.MatchString(errorType) {
			detail["error_type"] = errorType
		}
		result = append(result, detail)
	}
	return result
}

func LogDiagnostics(node string, status any) {
	switch node {
	case "node1", "node2", "node3", "node4", "node5", "node6":
	default:
		return
	}
	for _, item := range SafeDiagnostics(status) {
		httpStatus := any(0)
		if v, ok := item["http_status"]; ok {
			httpStatus = v
		}
		errorCode := any("unknown")
		if v, ok := item["error_code"]; ok {
			errorCode = v
		}
		errorType := any("unknown")
		if v, ok := item["error_type"]; ok {
			errorType = v
		}
		codeKind := "string"
		if _, ok := integerValue(item["error_code"]); ok {
			codeKind = "integer"
		}
		log.Printf("provider_detail node=%s model=%s provider=%s reason=%s http=%v code=%v error_type=%v code_kind=%s",
			node, item["model"], item["provider"], item["reason"], httpStatus, errorCode, errorType, codeKind)
	}
}

// GatewayToken liest die lokale Gateway-Zugangsdaten, ohne die Konfiguration zu ändern.
func GatewayToken() string {
	if token := strings.TrimSpace(os.Getenv("OPENCLAW_GATEWAY_TOKEN")); token != "" {
		return token
	}
	path := os.Getenv("OPENCLAW_CONFIG_PATH")
	if path == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return ""
		}
		path = filepath.Join(home, ".openclaw", "openclaw.json")
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	var config any
	if err := json.Unmarshal(raw, &config); err != nil {
		return ""
	}
	root, ok := stringMap(config)
	if !ok {
		return ""
	}
	gateway, ok := stringMap(root["gateway"])
	if !ok {
		return ""
	}
	auth, ok := stringMap(gateway["auth"])
	if !ok {
		return ""
	}
	token, ok := auth["token"].(string)
	if !ok || strings.HasPrefix(token, "${") {
		return ""
	}
	return strings.TrimSpace(token)
}

type SaveFunc func(map[string]any) error
type RetryFailedFunc func(entry any, modelPhase any) bool

type GatewayTransport struct {
	State      map[string]any
	Save       SaveFunc
	URL        string
	Token      string
	Timeout    time.Duration
	Interval   time.Duration
	Client     *http.Client
	Clock      func() time.Time
	Sleep      func(time.Duration)
	CanRetry   RetryFailedFunc
	cursor     map[string]int
}

func NewGatewayTransport(state map[string]any, save SaveFunc, rawURL, token string, timeout, interval time.Duration, canRetry ...RetryFailedFunc) (*GatewayTransport, error) {
	parsed, err := url.Parse(rawURL)
	if err != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") || parsed.Hostname() == "" {
		return nil, fmt.Errorf("invalid Gateway URL")
	}
	if parsed.Scheme == "http" {
		host := parsed.Hostname()
		if host != "127.0.0.1" && host != "localhost" && host != "::1" {
			return nil, fmt.Errorf("unencrypted Gateway must use loopback")
		}
	}
	token = strings.TrimSpace(token)
	if token == "" || timeout <= 0 || interval <= 0 {
		return nil, fmt.Errorf("Gateway token and positive timeouts required")
	}
	if state == nil {
		state = make(map[string]any)
	}
	client := &http.Client{}
	transport := &GatewayTransport{
		State: state, Save: save, URL: rawURL, Token: token,
		Timeout: timeout, Interval: interval, Client: client,
		Clock: time.Now, Sleep: time.Sleep, cursor: make(map[string]int),
	}
	if len(canRetry) > 0 {
		transport.CanRetry = canRetry[0]
	}
	return transport, nil
}

func (g *GatewayTransport) save() error {
	if g.Save != nil {
		return g.Save(g.State)
	}
	return nil
}

func (g *GatewayTransport) request(node string, request map[string]any, deviceID any) (any, error) {
	payload, err := json.Marshal(map[string]any{
		"node": node, "device_id": deviceID, "request": request,
	})
	if err != nil {
		return nil, unresolved("Gateway request failed")
	}
	req, err := http.NewRequest(http.MethodPost, g.URL, bytes.NewReader(payload))
	if err != nil {
		return nil, unresolved("Gateway request failed")
	}
	req.Header.Set("Authorization", "Bearer "+g.Token)
	req.Header.Set("Content-Type", "application/json")

	timeout := 40 * time.Second
	if node == "node4" {
		timeout = 150 * time.Second
	}
	client := g.Client
	if client == nil {
		client = &http.Client{}
	}
	copyClient := *client
	copyClient.Timeout = timeout
	response, err := copyClient.Do(req)
	if err != nil {
		return nil, unresolved("Gateway request failed")
	}
	defer response.Body.Close()

	raw, err := io.ReadAll(io.LimitReader(response.Body, 4_000_001))
	if err != nil || len(raw) > 4_000_000 {
		return nil, unresolved("Gateway request failed")
	}
	var data any
	if err := json.Unmarshal(raw, &data); err != nil {
		return nil, unresolved("Gateway request failed")
	}
	resultMap, ok := stringMap(data)
	if !ok {
		return nil, unresolved("Gateway request failed")
	}
	result, exists := resultMap["result"]
	if !exists {
		return nil, unresolved("Gateway request failed")
	}
	if deviceID != nil && !pythonEqual(resultMap["device_id"], deviceID) {
		return nil, unresolved("Gateway request failed")
	}
	return result, nil
}

func (g *GatewayTransport) Available() (map[string]any, error) {
	result, err := g.request("node1", map[string]any{"operation": "availability"}, nil)
	if err != nil {
		return nil, err
	}
	m, ok := stringMap(result)
	if !ok {
		return nil, unresolved("invalid node availability")
	}
	return m, nil
}

func (g *GatewayTransport) release(original, entry map[string]any) error {
	if truthy(entry["released"]) {
		return nil
	}
	result, err := g.request(
		stringValue(original["selected_node"]),
		map[string]any{
			"operation": "release",
			"job_id": original["job_id"],
			"attempt_id": original["attempt_id"],
		},
		original["selected_device_id"],
	)
	if err != nil {
		var unresolvedErr *TransportUnresolved
		if errors.As(err, &unresolvedErr) {
			return nil
		}
		return err
	}
	resultMap, ok := stringMap(result)
	if !ok || resultMap["status"] != "released" {
		return nil
	}
	for _, key := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
		if !pythonEqual(resultMap[key], original[key]) {
			return nil
		}
	}
	entry["released"] = true
	return g.save()
}

type reconcileCandidate struct {
	key   string
	entry map[string]any
	job   map[string]any
}

// ReconcileNode führt eine begrenzte Statusprüfung aus und sendet bei der Wiederherstellung niemals execute.
func (g *GatewayTransport) ReconcileNode(node string, device any, budget int) (int, error) {
	if budget < 0 {
		budget = 0
	}
	entries, _ := stringMap(g.State["auftraege"])
	keys := make([]string, 0, len(entries))
	for key := range entries {
		keys = append(keys, key)
	}
	sort.Strings(keys)

	candidates := make([]reconcileCandidate, 0)
	for _, key := range keys {
		entry, ok := stringMap(entries[key])
		if !ok || truthy(entry["released"]) {
			continue
		}
		job, _ := stringMap(entry["job"])
		if job["selected_node"] != node || !pythonEqual(job["selected_device_id"], device) {
			continue
		}
		switch entry["status"] {
		case "submitted", "unknown", "completed", "failed", "rejected":
			candidates = append(candidates, reconcileCandidate{key, entry, job})
		}
	}
	for left, right := 0, len(candidates)-1; left < right; left, right = left+1, right-1 {
		candidates[left], candidates[right] = candidates[right], candidates[left]
	}

	old := []reconcileCandidate{}
	if len(candidates) > 4 {
		old = candidates[4:]
	}
	start := 0
	if len(old) > 0 {
		start = g.cursor[node] % len(old)
	}
	g.cursor[node] = start + maxInt(1, budget-4)

	ordered := append([]reconcileCandidate{}, candidates[:minInt(4, len(candidates))]...)
	if len(old) > 0 {
		ordered = append(ordered, old[start:]...)
		ordered = append(ordered, old[:start]...)
	}
	if len(ordered) > budget {
		ordered = ordered[:budget]
	}

	busy := 0
	for _, candidate := range ordered {
		entry, job := candidate.entry, candidate.job
		required := []string{"source_sha256", "target_language", "attempt_id", "job_id", "selected_node"}
		valid := true
		for _, key := range required {
			if !truthy(job[key]) {
				valid = false
				break
			}
		}
		if !valid || candidate.key != stringValue(job["source_sha256"])+":"+stringValue(job["target_language"]) {
			continue
		}
		source, ok := job["original_source_text"].(string)
		if !ok || source == "" {
			source, ok = job["source_text"].(string)
		}
		if !ok {
			continue
		}
		hash := sha256.Sum256([]byte(source))
		if hex.EncodeToString(hash[:]) != stringValue(job["source_sha256"]) {
			continue
		}
		statusValue, err := g.request(node, map[string]any{
			"operation": "status", "job_id": job["job_id"], "attempt_id": job["attempt_id"],
		}, device)
		if err != nil {
			var unresolvedErr *TransportUnresolved
			if errors.As(err, &unresolvedErr) {
				return 4, nil
			}
			return busy, err
		}
		status, ok := stringMap(statusValue)
		if !ok {
			continue
		}
		identityOK := true
		for _, key := range required[1:] {
			if !pythonEqual(status[key], job[key]) {
				identityOK = false
				break
			}
		}
		if !identityOK {
			continue
		}
		state := status["status"]
		if state == "running" {
			busy++
			continue
		}
		if state == "released" {
			switch entry["status"] {
			case "completed", "failed", "unknown", "rejected":
				entry["released"] = true
				if err := g.save(); err != nil {
					return busy, err
				}
			}
			continue
		}
		if state == "unknown" && status["reason"] != "node_process_restarted" {
			busy++
			continue
		}
		if state != "completed" && state != "failed" && state != "unknown" {
			continue
		}
		if entry["status"] == "submitted" || entry["status"] == "unknown" {
			_, consumeErr := g.consumeTerminal(job, entry, status)
			if consumeErr != nil {
				var unresolvedErr *TransportUnresolved
				if !errors.As(consumeErr, &unresolvedErr) {
					return busy, consumeErr
				}
				if entry["status"] != state {
					continue
				}
			}
			if state == "unknown" {
				entry["reconciliation"] = map[string]any{
					"worker_status": "unknown",
					"reason": "node_process_restarted",
					"observed_at": time.Now().UnixNano() / int64(time.Second),
				}
				if err := g.save(); err != nil {
					return busy, err
				}
			}
		}
		if entry["status"] == state || (state == "completed" && entry["status"] == "rejected") {
			if err := g.release(job, entry); err != nil {
				return busy, err
			}
		}
	}
	return busy, nil
}

func (g *GatewayTransport) ReleasePending() error {
	entries, _ := stringMap(g.State["auftraege"])
	for _, value := range entries {
		entry, ok := stringMap(value)
		if !ok || (entry["status"] != "completed" && entry["status"] != "rejected" && entry["status"] != "failed") {
			continue
		}
		job, ok := stringMap(entry["job"])
		if !ok {
			continue
		}
		if err := g.release(job, entry); err != nil {
			return err
		}
	}
	return nil
}

func (g *GatewayTransport) Reject(job map[string]any, reason any) error {
	key := stringValue(job["source_sha256"]) + ":" + stringValue(job["target_language"])
	entries, _ := stringMap(g.State["auftraege"])
	entry, ok := stringMap(entries[key])
	if !ok || entry["status"] != "completed" {
		return nil
	}
	previousJob, _ := stringMap(entry["job"])
	if !pythonEqual(previousJob["attempt_id"], job["attempt_id"]) {
		return unresolved("rejected attempt identity mismatch")
	}
	entry["status"] = "rejected"
	entry["validation_error"] = truncate(fmt.Sprint(reason), 500)
	return g.save()
}

func (g *GatewayTransport) Call(job map[string]any) (map[string]any, error) {
	if !truthy(job["source_sha256"]) || !truthy(job["target_language"]) || !truthy(job["selected_device_id"]) {
		return nil, fmt.Errorf("missing source identity")
	}
	key := stringValue(job["source_sha256"]) + ":" + stringValue(job["target_language"])
	entries, ok := stringMap(g.State["auftraege"])
	if !ok {
		entries = make(map[string]any)
		g.State["auftraege"] = entries
	}
	entry, entryExists := stringMap(entries[key])
	if !entryExists {
		entry = nil
	}
	nextPhase := false
	if g.CanRetry != nil {
		nextPhase = g.CanRetry(any(entry), job["model_phase"])
	}
	authorizedMissing := entry != nil && entry["status"] == "retry_authorized_missing"
	fresh := false

	if entry != nil && (entry["status"] == "rejected" || nextPhase || authorizedMissing) {
		if !authorizedMissing {
			previousJob, _ := stringMap(entry["job"])
			if err := g.release(previousJob, entry); err != nil {
				return nil, err
			}
			if !truthy(entry["released"]) {
				return nil, unresolved("previous attempt release is unresolved")
			}
		}
		previous := entry
		original := copyMap(job)
		original["attempt_id"] = uuid.NewString()
		previousJob, _ := stringMap(previous["job"])
		previousAttempts, _ := previous["previous_attempts"].([]any)
		previousAttempts = append(append([]any{}, previousAttempts...), map[string]any{
			"job_id": previousJob["job_id"],
			"attempt_id": previousJob["attempt_id"],
			"selected_node": previousJob["selected_node"],
			"status": previous["status"],
			"model_phase": previousJob["model_phase"],
			"validation_error": previous["validation_error"],
			"reconciliation": previous["reconciliation"],
		})
		entry = map[string]any{
			"job": original, "status": "submitted", "previous_attempts": previousAttempts,
		}
		entries[key] = entry
		if err := g.save(); err != nil {
			return nil, err
		}
		fresh = true
	} else {
		fresh = entry == nil
	}

	if entry == nil {
		original := copyMap(job)
		original["attempt_id"] = uuid.NewString()
		entry = map[string]any{"job": original, "status": "submitted"}
		entries[key] = entry
		if err := g.save(); err != nil {
			return nil, err
		}
	}
	original, ok := stringMap(entry["job"])
	if !ok {
		return nil, unresolved("attempt is unresolved")
	}
	for k, v := range original {
		job[k] = v
	}
	if truthy(entry["released"]) && entry["status"] == "unknown" {
		return nil, unresolved("attempt requires reconciliation")
	}
	if response, exists := entry["response"]; exists && response != nil {
		if err := g.release(original, entry); err != nil {
			return nil, err
		}
		responseMap, ok := stringMap(response)
		if !ok {
			return nil, unresolved("invalid translation result")
		}
		return responseMap, nil
	}
	if entry["status"] == "failed" {
		return nil, unresolved("attempt requires reconciliation")
	}

	var status any
	if fresh {
		status, _ = g.request(
			stringValue(original["selected_node"]),
			map[string]any{"operation": "execute", "job": original},
			original["selected_device_id"],
		)
	}

	deadline := g.clock().Add(g.Timeout)
	for {
		if status == nil {
			var err error
			status, err = g.request(
				stringValue(original["selected_node"]),
				map[string]any{
					"operation": "status",
					"job_id": original["job_id"],
					"attempt_id": original["attempt_id"],
				},
				original["selected_device_id"],
			)
			if err != nil {
				return nil, err
			}
		}
		statusMap, ok := stringMap(status)
		if !ok {
			return nil, unresolved("attempt is not known by the node")
		}
		for _, key := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
			if !pythonEqual(statusMap[key], original[key]) {
				return nil, unresolved("status identity mismatch")
			}
		}
		state := statusMap["status"]
		if state == "completed" || state == "failed" || state == "unknown" {
			return g.consumeTerminal(original, entry, statusMap)
		}
		if state != "running" || !g.clock().Before(deadline) {
			return nil, unresolved("attempt is unresolved")
		}
		g.sleep(g.Interval)
		status = nil
	}
}

func (g *GatewayTransport) consumeTerminal(original, entry, status map[string]any) (map[string]any, error) {
	state := status["status"]
	if state == "completed" {
		response, ok := stringMap(status["response"])
		if !ok || response["status"] != "ok" {
			return nil, unresolved("invalid translation result")
		}
		for _, key := range []string{"job_id", "selected_node", "target_language"} {
			if !pythonEqual(response[key], original[key]) {
				return nil, unresolved("invalid translation result")
			}
		}
		code, ok := response["code"].(string)
		if !ok || strings.TrimSpace(code) == "" {
			return nil, unresolved("invalid translation result")
		}
		entry["response"] = response
		entry["status"] = "completed"
		if err := g.save(); err != nil {
			return nil, err
		}
		LogDiagnostics(stringValue(original["selected_node"]), response)
		if err := g.release(original, entry); err != nil {
			return nil, err
		}
		return response, nil
	}
	if state == "failed" || state == "unknown" {
		entry["status"] = state
		entry["failure_reason"] = FailureReason(status)
		diagnostics := make([]any, 0)
		for _, item := range SafeDiagnostics(status) {
			diagnostics = append(diagnostics, item)
		}
		entry["diagnostics"] = diagnostics
		if state == "failed" {
			entry["failed_at"] = time.Now().UnixNano() / int64(time.Second)
		}
		if err := g.save(); err != nil {
			return nil, err
		}
		LogDiagnostics(stringValue(original["selected_node"]), status)
		if state == "failed" {
			if err := g.release(original, entry); err != nil {
				return nil, err
			}
		}
		return nil, unresolved("worker_" + stringValue(state) + ":" + stringValue(entry["failure_reason"]))
	}
	return nil, unresolved("attempt is unresolved")
}

func (g *GatewayTransport) clock() time.Time {
	if g.Clock != nil {
		return g.Clock()
	}
	return time.Now()
}

func (g *GatewayTransport) sleep(duration time.Duration) {
	if g.Sleep != nil {
		g.Sleep(duration)
		return
	}
	time.Sleep(duration)
}

func stringMap(value any) (map[string]any, bool) {
	switch m := value.(type) {
	case map[string]any:
		return m, true
	case map[string]interface{}:
		return m, true
	default:
		return nil, false
	}
}

func stringValue(value any) string {
	s, _ := value.(string)
	return s
}

func truthy(value any) bool {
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
	case int64:
		return v != 0
	case float64:
		return v != 0
	default:
		return true
	}
}

func integerValue(value any) (int64, bool) {
	switch v := value.(type) {
	case int:
		return int64(v), true
	case int8:
		return int64(v), true
	case int16:
		return int64(v), true
	case int32:
		return int64(v), true
	case int64:
		return v, true
	case float64:
		if v != float64(int64(v)) {
			return 0, false
		}
		return int64(v), true
	default:
		return 0, false
	}
}

func pythonEqual(a, b any) bool {
	if reflect.DeepEqual(a, b) {
		return true
	}
	ai, aok := integerValue(a)
	bi, bok := integerValue(b)
	return aok && bok && ai == bi
}

func copyMap(source map[string]any) map[string]any {
	result := make(map[string]any, len(source)+1)
	for key, value := range source {
		result[key] = value
	}
	return result
}

func truncate(value string, limit int) string {
	if len(value) <= limit {
		return value
	}
	return value[:limit]
}

func minInt(a, b int) int {
	if a < b {
		return a
	}
	return b
}

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

var _ = net.IPv6loopback
