// abstraction-provenance: {"artifact_sha256": "f057abbc214d157aa402386ff98f0fe6a1c404d53c5b48bc540030691c5f2e66", "source_sha256": "52d6d1d4069d14384532b4ca2506e00e112ec0ca541ea1bfc373d6236bb45acf", "target_language": "go"}
// gateway_transport.py — portiert nach go
// Quelle: python, Manager: gateway_transport.py
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

package gatewaytransport

import (
	"bytes"
	"context"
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
	"provider_billing":                           {},
	"provider_authentication":                    {},
	"provider_permission":                        {},
	"provider_rate_limit":                        {},
	"provider_invalid_request":                   {},
	"provider_model_unavailable":                 {},
	"provider_server_error":                      {},
	"provider_timeout":                           {},
	"provider_transport":                         {},
	"provider_invalid_response":                  {},
	"provider_http_error":                        {},
	"provider_response_too_large":                {},
	"provider_invalid_json":                      {},
	"provider_missing_fields":                    {},
	"provider_incomplete_finish":                 {},
	"provider_empty_content":                     {},
	"provider_usage_limit":                       {},
	"worker_failed":                              {},
	"worker_input_or_system":                     {},
	"worker_invalid_job":                         {},
	"worker_node_mismatch":                       {},
	"worker_credential_missing":                  {},
	"worker_invalid_settings":                    {},
	"worker_response_too_large":                  {},
	"worker_exit_nonzero":                        {},
	"worker_unavailable":                         {},
	"worker_job_already_admitted":                {},
	"worker_capacity":                            {},
	"node_process_restarted":                     {},
	"worker_invalid_response":                    {},
	"source_correction_unsupported":              {},
	"source_correction_source_hash_mismatch":     {},
	"source_correction_corrected_hash_mismatch":  {},
	"source_correction_rejected":                 {},
}

var (
	modelPattern = regexp.MustCompile(`^[A-Za-z0-9_.:/-]{1,160}$`)
	codePattern  = regexp.MustCompile(`^[A-Za-z0-9_][A-Za-z0-9_:.-]{0,127}$`)
	secretPattern = regexp.MustCompile(`(?i)^(sk[-_]|gh[pousr]_|github_pat_|tvly-|fc-|xox[baprs]-)`)
)

func FailureReason(status any) string {
	m, ok := status.(map[string]any)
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
	m, ok := status.(map[string]any)
	if !ok {
		return []map[string]any{}
	}
	raw, ok := m["diagnostics"].([]any)
	if !ok {
		return []map[string]any{}
	}
	if len(raw) > 48 {
		raw = raw[:48]
	}
	result := make([]map[string]any, 0, len(raw))
	for _, value := range raw {
		item, ok := value.(map[string]any)
		if !ok {
			continue
		}
		model, ok := item["model"].(string)
		if !ok || !modelPattern.MatchString(model) {
			continue
		}
		provider, ok := item["provider"].(string)
		if !ok || (provider != "openai" && provider != "openrouter" && provider != "ollama" && provider != "docker") {
			continue
		}
		reason, ok := item["reason"].(string)
		if !ok {
			continue
		}
		if _, ok := failureReasons[reason]; !ok {
			continue
		}

		detail := map[string]any{
			"model":    model,
			"provider": provider,
			"reason":   reason,
		}

		if code, ok := integerValue(item["http_status"]); ok && code >= 100 && code <= 599 {
			detail["http_status"] = code
		}

		switch code := item["error_code"].(type) {
		case int:
			if int64(code) >= -2147483648 && int64(code) <= 2147483647 {
				detail["error_code"] = code
			}
		case int8, int16, int32, int64:
			n, _ := integerValue(code)
			if n >= -2147483648 && n <= 2147483647 {
				detail["error_code"] = n
			}
		case float64:
			if n, ok := integerValue(code); ok && n >= -2147483648 && n <= 2147483647 {
				detail["error_code"] = n
			}
		case string:
			if codePattern.MatchString(code) && !secretPattern.MatchString(code) {
				detail["error_code"] = code
			}
		}

		if errorType, ok := item["error_type"].(string); ok && codePattern.MatchString(errorType) && !secretPattern.MatchString(errorType) {
			detail["error_type"] = errorType
		}

		result = append(result, detail)
	}
	return result
}

func integerValue(value any) (int, bool) {
	switch n := value.(type) {
	case int:
		return n, true
	case int8:
		return int(n), true
	case int16:
		return int(n), true
	case int32:
		return int(n), true
	case int64:
		if int64(int(n)) != n {
			return 0, false
		}
		return int(n), true
	case float64:
		if n != float64(int(n)) {
			return 0, false
		}
		return int(n), true
	case json.Number:
		i, err := n.Int64()
		if err != nil || int64(int(i)) != i {
			return 0, false
		}
		return int(i), true
	default:
		return 0, false
	}
}

func LogDiagnostics(node string, status any) {
	switch node {
	case "node1", "node2", "node3", "node4", "node5", "node6":
	default:
		return
	}
	for _, item := range SafeDiagnostics(status) {
		httpStatus := any(0)
		if value, ok := item["http_status"]; ok {
			httpStatus = value
		}
		errorCode := any("unknown")
		codeKind := "string"
		if value, ok := item["error_code"]; ok {
			errorCode = value
			if _, ok := integerValue(value); ok {
				codeKind = "integer"
			}
		}
		errorType := any("unknown")
		if value, ok := item["error_type"]; ok {
			errorType = value
		}
		log.Printf("provider_detail node=%s model=%s provider=%s reason=%s http=%v code=%v error_type=%v code_kind=%s",
			node, item["model"], item["provider"], item["reason"], httpStatus, errorCode, errorType, codeKind)
	}
}

func GatewayToken() string {
	token := strings.TrimSpace(os.Getenv("OPENCLAW_GATEWAY_TOKEN"))
	if token != "" {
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

	data, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	var config map[string]any
	if err := json.Unmarshal(data, &config); err != nil {
		return ""
	}
	gateway, ok := config["gateway"].(map[string]any)
	if !ok {
		return ""
	}
	auth, ok := gateway["auth"].(map[string]any)
	if !ok {
		return ""
	}
	token, ok = auth["token"].(string)
	if !ok || strings.HasPrefix(token, "${") {
		return ""
	}
	return strings.TrimSpace(token)
}

type SaveFunc func(map[string]any) error

type TransportOption func(*GatewayTransport)

func WithTimeout(timeout time.Duration) TransportOption {
	return func(t *GatewayTransport) {
		t.timeout = timeout
	}
}

func WithInterval(interval time.Duration) TransportOption {
	return func(t *GatewayTransport) {
		t.interval = interval
	}
}

func WithHTTPClient(client *http.Client) TransportOption {
	return func(t *GatewayTransport) {
		if client != nil {
			t.client = client
		}
	}
}

func WithClock(clock func() time.Time) TransportOption {
	return func(t *GatewayTransport) {
		if clock != nil {
			t.clock = clock
		}
	}
}

func WithSleep(sleep func(time.Duration)) TransportOption {
	return func(t *GatewayTransport) {
		if sleep != nil {
			t.sleep = sleep
		}
	}
}

type GatewayTransport struct {
	state    map[string]any
	save     SaveFunc
	url      string
	token    string
	timeout  time.Duration
	interval time.Duration
	client   *http.Client
	clock    func() time.Time
	sleep    func(time.Duration)
	cursor   map[string]int
}

func NewGatewayTransport(state map[string]any, save SaveFunc, rawURL, token string, options ...TransportOption) (*GatewayTransport, error) {
	parsed, err := url.Parse(rawURL)
	if err != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") || parsed.Hostname() == "" {
		return nil, errors.New("invalid Gateway URL")
	}
	if parsed.Scheme == "http" {
		host := strings.Trim(parsed.Hostname(), "[]")
		ip := net.ParseIP(host)
		isLoopback := host == "localhost" || (ip != nil && ip.IsLoopback())
		if !isLoopback {
			return nil, errors.New("unencrypted Gateway must use loopback")
		}
	}
	token = strings.TrimSpace(token)
	if token == "" {
		return nil, errors.New("Gateway token and positive timeouts required")
	}
	if save == nil {
		return nil, errors.New("save callback is required")
	}

	t := &GatewayTransport{
		state:    state,
		save:     save,
		url:      rawURL,
		token:    token,
		timeout:  3900 * time.Second,
		interval: 3 * time.Second,
		client:   http.DefaultClient,
		clock:    time.Now,
		sleep:    time.Sleep,
		cursor:   make(map[string]int),
	}
	for _, option := range options {
		option(t)
	}
	if t.timeout <= 0 || t.interval <= 0 {
		return nil, errors.New("Gateway token and positive timeouts required")
	}
	if t.state == nil {
		t.state = make(map[string]any)
	}
	return t, nil
}

func (t *GatewayTransport) request(node string, request map[string]any, deviceID any) (any, error) {
	payload, err := json.Marshal(map[string]any{
		"node":      node,
		"device_id": deviceID,
		"request":   request,
	})
	if err != nil {
		return nil, unresolved("Gateway request failed")
	}

	ctx, cancel := context.WithTimeout(context.Background(), 40*time.Second)
	if node == "node4" {
		cancel()
		ctx, cancel = context.WithTimeout(context.Background(), 150*time.Second)
	}
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, t.url, bytes.NewReader(payload))
	if err != nil {
		return nil, unresolved("Gateway request failed")
	}
	req.Header.Set("Authorization", "Bearer "+t.token)
	req.Header.Set("Content-Type", "application/json")

	result, err := t.client.Do(req)
	if err != nil {
		return nil, unresolved("Gateway request failed")
	}
	defer result.Body.Close()

	raw, err := io.ReadAll(io.LimitReader(result.Body, 4_000_001))
	if err != nil || len(raw) > 4_000_000 {
		return nil, unresolved("Gateway request failed")
	}

	var data map[string]any
	if err := json.Unmarshal(raw, &data); err != nil {
		return nil, unresolved("Gateway request failed")
	}
	value, exists := data["result"]
	if !exists {
		return nil, unresolved("Gateway request failed")
	}
	if deviceID != nil && !reflect.DeepEqual(data["device_id"], deviceID) {
		return nil, unresolved("Gateway request failed")
	}
	return value, nil
}

func (t *GatewayTransport) Available() (map[string]any, error) {
	result, err := t.request("node1", map[string]any{"operation": "availability"}, nil)
	if err != nil {
		return nil, err
	}
	value, ok := result.(map[string]any)
	if !ok {
		return nil, unresolved("invalid node availability")
	}
	return value, nil
}

func (t *GatewayTransport) release(original, entry map[string]any) {
	if truthy(entry["released"]) {
		return
	}
	resultValue, err := t.request(stringValue(original["selected_node"]), map[string]any{
		"operation":  "release",
		"job_id":     original["job_id"],
		"attempt_id": original["attempt_id"],
	}, original["selected_device_id"])
	if err != nil {
		return
	}
	result, ok := resultValue.(map[string]any)
	if !ok || result["status"] != "released" {
		return
	}
	for _, key := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
		if !reflect.DeepEqual(result[key], original[key]) {
			return
		}
	}
	entry["released"] = true
	_ = t.save(t.state)
}

func (t *GatewayTransport) ReconcileNode(node string, device any, budget int) int {
	if budget < 0 {
		budget = 0
	}
	entries := mapAt(t.state, "auftraege")
	type candidate struct {
		key   string
		entry map[string]any
		job   map[string]any
	}
	candidates := make([]candidate, 0)
	keys := make([]string, 0, len(entries))
	for key := range entries {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	for _, key := range keys {
		entry, ok := entries[key].(map[string]any)
		if !ok || truthy(entry["released"]) {
			continue
		}
		job := mapAt(entry, "job")
		status := stringValue(entry["status"])
		if job["selected_node"] == node && reflect.DeepEqual(job["selected_device_id"], device) &&
			(status == "submitted" || status == "unknown" || status == "completed" || status == "failed" || status == "rejected") {
			candidates = append(candidates, candidate{key: key, entry: entry, job: job})
		}
	}
	for left, right := 0, len(candidates)-1; left < right; left, right = left+1, right-1 {
		candidates[left], candidates[right] = candidates[right], candidates[left]
	}

	current := any(nil)
	if cycle := mapAt(t.state, "modellzyklus"); cycle != nil {
		current = cycle["start"]
	}
	if current != nil {
		sort.SliceStable(candidates, func(i, j int) bool {
			return reflect.DeepEqual(candidates[i].job["model_cycle"], current) &&
				!reflect.DeepEqual(candidates[j].job["model_cycle"], current)
		})
	}

	old := candidates
	if len(candidates) > 4 {
		old = candidates[4:]
	} else {
		old = nil
	}
	start := 0
	if len(old) > 0 {
		start = t.cursor[node] % len(old)
	}
	t.cursor[node] = start + maxInt(1, budget-4)

	ordered := make([]candidate, 0, len(candidates))
	ordered = append(ordered, candidates[:minInt(4, len(candidates))]...)
	if len(old) > 0 {
		ordered = append(ordered, old[start:]...)
		ordered = append(ordered, old[:start]...)
	}
	if len(ordered) > budget {
		ordered = ordered[:budget]
	}

	busy := 0
	for _, item := range ordered {
		key, entry, job := item.key, item.entry, item.job
		required := []string{"source_sha256", "target_language", "attempt_id", "job_id", "selected_node"}
		valid := true
		for _, field := range required {
			if !truthy(job[field]) {
				valid = false
				break
			}
		}
		if !valid || key != stringValue(job["source_sha256"])+":"+stringValue(job["target_language"]) {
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

		statusValue, err := t.request(node, map[string]any{
			"operation":  "status",
			"job_id":     job["job_id"],
			"attempt_id": job["attempt_id"],
		}, device)
		if err != nil {
			return 4
		}
		status, ok := statusValue.(map[string]any)
		if !ok {
			continue
		}
		identityMatches := true
		for _, field := range required[1:] {
			if !reflect.DeepEqual(status[field], job[field]) {
				identityMatches = false
				break
			}
		}
		if !identityMatches {
			continue
		}

		state := stringValue(status["status"])
		entryStatus := stringValue(entry["status"])
		switch state {
		case "running":
			busy++
			continue
		case "released":
			if entryStatus == "completed" || entryStatus == "failed" || entryStatus == "unknown" || entryStatus == "rejected" {
				entry["released"] = true
				_ = t.save(t.state)
			}
			continue
		case "unknown":
			if status["reason"] != "node_process_restarted" {
				busy++
				continue
			}
		case "completed", "failed":
		default:
			continue
		}

		if entryStatus == "submitted" || entryStatus == "unknown" {
			_, consumeErr := t.consumeTerminal(job, entry, status)
			if consumeErr != nil && stringValue(entry["status"]) != state {
				continue
			}
			if state == "unknown" {
				entry["reconciliation"] = map[string]any{
					"worker_status": "unknown",
					"reason":        "node_process_restarted",
					"observed_at":   float64(time.Now().UnixNano()) / float64(time.Second),
				}
				_ = t.save(t.state)
			}
		}
		if stringValue(entry["status"]) == state || (state == "completed" && stringValue(entry["status"]) == "rejected") {
			t.release(job, entry)
		}
	}
	return busy
}

func (t *GatewayTransport) ReleasePending() {
	for _, value := range mapAt(t.state, "auftraege") {
		entry, ok := value.(map[string]any)
		if !ok {
			continue
		}
		status := stringValue(entry["status"])
		if (status == "completed" || status == "rejected" || status == "failed") {
			if job, ok := entry["job"].(map[string]any); ok {
				t.release(job, entry)
			}
		}
	}
}

func (t *GatewayTransport) Reject(job map[string]any, reason any) error {
	key := stringValue(job["source_sha256"]) + ":" + stringValue(job["target_language"])
	entry, ok := mapAt(t.state, "auftraege")[key].(map[string]any)
	if !ok || entry["status"] != "completed" {
		return nil
	}
	previousJob := mapAt(entry, "job")
	if !reflect.DeepEqual(previousJob["attempt_id"], job["attempt_id"]) {
		return unresolved("rejected attempt identity mismatch")
	}
	entry["status"] = "rejected"
	entry["validation_error"] = truncate(fmt.Sprint(reason), 500)
	return t.save(t.state)
}

func (t *GatewayTransport) Call(job map[string]any) (map[string]any, error) {
	if !truthy(job["source_sha256"]) || !truthy(job["target_language"]) || !truthy(job["selected_device_id"]) {
		return nil, errors.New("missing source identity")
	}
	key := stringValue(job["source_sha256"]) + ":" + stringValue(job["target_language"])
	entries := mapAt(t.state, "auftraege")
	if entries == nil {
		entries = make(map[string]any)
		t.state["auftraege"] = entries
	}

	entry, exists := entries[key].(map[string]any)
	if !exists {
		entry = nil
	}
	nextPhase := canRetryFailed(entry, job["model_phase"])
	authorizedMissing := entry != nil && entry["status"] == "retry_authorized_missing"

	fresh := false
	if entry != nil && (entry["status"] == "rejected" || nextPhase || authorizedMissing) {
		if !authorizedMissing {
			t.release(mapAt(entry, "job"), entry)
			if !truthy(entry["released"]) {
				return nil, unresolved("previous attempt release is unresolved")
			}
		}
		previous := entry
		original := cloneMap(job)
		original["attempt_id"] = uuid.NewString()
		previousAttempts, _ := previous["previous_attempts"].([]any)
		previousJob := mapAt(previous, "job")
		record := map[string]any{
			"job_id":      previousJob["job_id"],
			"attempt_id":  previousJob["attempt_id"],
			"selected_node": previousJob["selected_node"],
			"status":      previous["status"],
			"model_phase": previousJob["model_phase"],
		}
		if value, ok := previous["validation_error"]; ok {
			record["validation_error"] = value
		}
		if value, ok := previous["reconciliation"]; ok {
			record["reconciliation"] = value
		}
		history := append(append([]any{}, previousAttempts...), record)
		entry = map[string]any{
			"job":              original,
			"status":           "submitted",
			"previous_attempts": history,
		}
		entries[key] = entry
		if err := t.save(t.state); err != nil {
			return nil, err
		}
		fresh = true
	} else {
		fresh = entry == nil
	}

	if entry == nil {
		original := cloneMap(job)
		original["attempt_id"] = uuid.NewString()
		entry = map[string]any{"job": original, "status": "submitted"}
		entries[key] = entry
		if err := t.save(t.state); err != nil {
			return nil, err
		}
	}

	original := mapAt(entry, "job")
	for key, value := range original {
		job[key] = value
	}
	if truthy(entry["released"]) && entry["status"] == "unknown" {
		return nil, unresolved("attempt requires reconciliation")
	}
	if response, ok := entry["response"]; ok && response != nil {
		t.release(original, entry)
		result, ok := response.(map[string]any)
		if !ok {
			return nil, unresolved("invalid translation result")
		}
		return result, nil
	}
	if entry["status"] == "failed" {
		return nil, unresolved("attempt requires reconciliation")
	}

	var status any
	if fresh {
		status, _ = t.request(stringValue(original["selected_node"]), map[string]any{
			"operation": "execute",
			"job":       original,
		}, original["selected_device_id"])
	}

	deadline := t.clock().Add(t.timeout)
	for {
		if status == nil {
			var err error
			status, err = t.request(stringValue(original["selected_node"]), map[string]any{
				"operation":  "status",
				"job_id":     original["job_id"],
				"attempt_id": original["attempt_id"],
			}, original["selected_device_id"])
			if err != nil {
				return nil, err
			}
		}
		statusMap, ok := status.(map[string]any)
		if !ok {
			return nil, unresolved("attempt is not known by the node")
		}
		for _, field := range []string{"job_id", "attempt_id", "selected_node", "target_language"} {
			if !reflect.DeepEqual(statusMap[field], original[field]) {
				return nil, unresolved("status identity mismatch")
			}
		}
		state := stringValue(statusMap["status"])
		if state == "completed" || state == "failed" || state == "unknown" {
			return t.consumeTerminal(original, entry, statusMap)
		}
		if state != "running" || !t.clock().Before(deadline) {
			return nil, unresolved("attempt is unresolved")
		}
		t.sleep(t.interval)
		status = nil
	}
}

func (t *GatewayTransport) consumeTerminal(original, entry, status map[string]any) (map[string]any, error) {
	state := stringValue(status["status"])
	if state == "completed" {
		response, ok := status["response"].(map[string]any)
		if !ok || response["status"] != "ok" {
			return nil, unresolved("invalid translation result")
		}
		for _, field := range []string{"job_id", "selected_node", "target_language"} {
			if !reflect.DeepEqual(response[field], original[field]) {
				return nil, unresolved("invalid translation result")
			}
		}
		code, ok := response["code"].(string)
		if !ok || strings.TrimSpace(code) == "" {
			return nil, unresolved("invalid translation result")
		}
		entry["response"] = response
		entry["status"] = "completed"
		if err := t.save(t.state); err != nil {
			return nil, err
		}
		LogDiagnostics(stringValue(original["selected_node"]), response)
		t.release(original, entry)
		return response, nil
	}
	if state == "failed" || state == "unknown" {
		entry["status"] = state
		entry["failure_reason"] = FailureReason(status)
		entry["diagnostics"] = SafeDiagnostics(status)
		if state == "failed" {
			entry["failed_at"] = float64(t.clock().UnixNano()) / float64(time.Second)
		}
		if err := t.save(t.state); err != nil {
			return nil, err
		}
		LogDiagnostics(stringValue(original["selected_node"]), status)
		if state == "failed" {
			t.release(original, entry)
		}
		return nil, unresolved("worker_" + state + ":" + stringValue(entry["failure_reason"]))
	}
	return nil, unresolved("attempt is unresolved")
}

func canRetryFailed(entry map[string]any, requestedPhase any) bool {
	if entry == nil || entry["status"] != "failed" {
		return false
	}
	if !truthy(requestedPhase) {
		return false
	}
	previousJob := mapAt(entry, "job")
	previousPhase := previousJob["model_phase"]
	return !reflect.DeepEqual(previousPhase, requestedPhase)
}

func mapAt(value map[string]any, key string) map[string]any {
	if value == nil {
		return nil
	}
	result, _ := value[key].(map[string]any)
	return result
}

func cloneMap(source map[string]any) map[string]any {
	result := make(map[string]any, len(source)+1)
	for key, value := range source {
		result[key] = value
	}
	return result
}

func stringValue(value any) string {
	result, _ := value.(string)
	return result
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
