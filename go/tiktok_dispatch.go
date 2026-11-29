// abstraction-provenance: {"artifact_sha256": "1d77c7f05770086cd87f55c8a5173819d4b714a329ac001907a2edcab6402d53", "source_sha256": "45aea0585b505f4595b62dea70da07f9651b9a258792f87151bc4daad2591185", "target_language": "go"}
// tiktok_dispatch.py — portiert nach go
// Quelle: python, workspace@local:tiktok-monitor/tiktok_dispatch.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

const (
	EXIT_OFFLINE     = 1
	EXIT_TECHNICAL   = 2
	EXIT_USAGE       = 64
	EXIT_OVERLOADED  = 75
	MAX_CAPTURE      = 1024 * 1024
	DEFAULT_MAX_ACTIVE = 1
	OFFLINE_RECHECK_DELAY_SECONDS = 8
)

var (
	HANDLE_RE = regexp.MustCompile(`^[A-Za-z0-9._]{1,24}$`)
	URL_RE    = regexp.MustCompile(`https?://[^\s"'<>]+`)
	STREAM_USER_AGENT = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"
	
	QUALITY_LABELS = map[string]string{
		"origin": "Original", "uhd_60": "1080p60", "hd_60": "720p60",
		"hd": "720p", "sd": "540p", "ld": "360p", "ao": "Audio",
	}
	QUALITY_ORDER = []string{"origin", "uhd_60", "hd_60", "hd", "sd", "ld"}
)

type Result struct {
	Status     string                 `json:"status"`
	Method     string                 `json:"method"`
	ExitCode   int                    `json:"exit_code"`
	URL        string                 `json:"url,omitempty"`
	Info       map[string]interface{} `json:"info,omitempty"`
	Qualities  []interface{}          `json:"qualities,omitempty"`
	RoomID     string                 `json:"room_id,omitempty"`
	SourceData map[string]interface{} `json:"-"`
}

func maxActiveDispatchers() int {
	raw := os.Getenv("TIKTOK_DISPATCH_MAX_ACTIVE")
	if raw == "" {
		raw = strconv.Itoa(DEFAULT_MAX_ACTIVE)
	}
	val, err := strconv.Atoi(raw)
	if err != nil {
		return DEFAULT_MAX_ACTIVE
	}
	if val < 1 {
		return 1
	}
	if val > 32 {
		return 32
	}
	return val
}

func acquireDispatchSlot() (*os.File, error) {
	lockRoot := os.Getenv("TIKTOK_DISPATCH_LOCK_DIR")
	if lockRoot == "" {
		lockRoot = "/tmp"
	}
	os.MkdirAll(lockRoot, 0755)
	
	for slot := 0; slot < maxActiveDispatchers(); slot++ {
		lockPath := filepath.Join(lockRoot, fmt.Sprintf("openclaw-tiktok-dispatch-%d-%d.lock", os.Getuid(), slot))
		lockFile, err := os.OpenFile(lockPath, os.O_CREATE|os.O_RDWR, 0644)
		if err != nil {
			continue
		}
		
		err = syscall.Flock(int(lockFile.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
		if err == nil {
			return lockFile, nil
		}
		lockFile.Close()
	}
	return nil, fmt.Errorf("no slots available")
}

func payloadFor(result *Result) map[string]interface{} {
	payload := map[string]interface{}{
		"status": result.Status,
		"query_session": os.Getenv("TIKTOK_QUERY_SESSION_ID"),
		"execution": os.Getenv("TIKTOK_EXECUTION_CONTEXT"),
		"node": os.Getenv("TIKTOK_NODE_ID"),
		"method": result.Method,
		"exit_code": result.ExitCode,
	}
	
	if payload["execution"] == "" {
		payload["execution"] = "auto"
	}
	
	if result.URL != "" {
		payload["url"] = result.URL
	}
	if result.Info != nil {
		payload["info"] = result.Info
	}
	if result.Qualities != nil {
		payload["qualities"] = result.Qualities
	}
	if result.RoomID != "" {
		payload["room_id"] = result.RoomID
	}
	
	return payload
}

func normalizeHandle(raw string) (string, error) {
	value := strings.ToLower(strings.TrimLeft(strings.TrimSpace(raw), "@"))
	if !HANDLE_RE.MatchString(value) {
		return "", fmt.Errorf("invalid TikTok handle; expected 1-24 letters, digits, dots, or underscores")
	}
	return value, nil
}

func runBounded(command []string, timeout int) (int, string, string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), time.Duration(timeout)*time.Second)
	defer cancel()
	
	cmd := exec.CommandContext(ctx, command[0])
	if len(command) > 1 {
		cmd.Args = command
	}
	
	var stdoutBuf, stderrBuf bytes.Buffer
	cmd.Stdout = &stdoutBuf
	cmd.Stderr = &stderrBuf
	
	err := cmd.Run()
	
	stdout := stdoutBuf.String()
	stderr := stderrBuf.String()
	
	if ctx.Err() == context.DeadlineExceeded {
		return 0, stdout, fmt.Sprintf("timeout after %ds; %s", timeout, stderr), fmt.Errorf("timeout")
	}
	
	if err != nil {
		if exitErr, ok := err.(*exec.ExitError); ok {
			return exitErr.ExitCode(), stdout, stderr, nil
		}
		return 0, "", stderr, err
	}
	
	return 0, stdout, stderr, nil
}

func jsonObject(texts ...string) map[string]interface{} {
	candidates := []string{}
	for _, text := range texts {
		candidates = append(candidates, text)
		lines := strings.Split(text, "\n")
		for i := len(lines) - 1; i >= 0; i-- {
			candidates = append(candidates, lines[i])
		}
	}
	
	for _, candidate := range candidates {
		candidate = strings.TrimSpace(candidate)
		if !strings.HasPrefix(candidate, "{") {
			continue
		}
		var value map[string]interface{}
		if json.Unmarshal([]byte(candidate), &value) == nil {
			return value
		}
	}
	return nil
}

func findURL(stdout string, data map[string]interface{}) string {
	if data != nil {
		for _, key := range []string{"url", "streamUrl", "stream_url"} {
			if value, ok := data[key].(string); ok && URL_RE.MatchString(value) {
				return value
			}
		}
		if streams, ok := data["streams"].([]interface{}); ok {
			for _, stream := range streams {
				if streamMap, ok := stream.(map[string]interface{}); ok {
					if value, ok := streamMap["url"].(string); ok && URL_RE.MatchString(value) {
						return value
					}
				}
			}
		}
	}
	
	lines := strings.Split(stdout, "\n")
	for i := len(lines) - 1; i >= 0; i-- {
		value := strings.TrimSpace(lines[i])
		if URL_RE.MatchString(value) {
			return value
		}
	}
	return ""
}

func streamURLIsPlayable(url string, timeout int) bool {
	if timeout < 1 {
		timeout = 1
	}
	if timeout > 15 {
		timeout = 15
	}
	
	client := &http.Client{
		Timeout: time.Duration(timeout) * time.Second,
	}
	
	req, err := http.NewRequest("GET", url, nil)
	if err != nil {
		return false
	}
	
	req.Header.Set("User-Agent", STREAM_USER_AGENT)
	req.Header.Set("Accept", "application/vnd.apple.mpegurl,application/x-mpegURL,*/*")
	req.Header.Set("Referer", "https://www.tiktok.com/")
	req.Header.Set("Range", "bytes=0-4095")
	
	resp, err := client.Do(req)
	if err != nil {
		return false
	}
	defer resp.Body.Close()
	
	sample := make([]byte, 4096)
	n, err := resp.Body.Read(sample)
	if err != nil && err != io.EOF {
		return false
	}
	
	if resp.StatusCode != 200 && resp.StatusCode != 206 {
		return false
	}
	
	if n == 0 {
		return false
	}
	
	if strings.Contains(strings.ToLower(url), ".m3u8") {
		return bytes.Contains(sample[:n], []byte("#EXTM3U"))
	}
	
	return true
}

func restrictionText(texts ...string) bool {
	combined := strings.ToLower(strings.Join(texts, " "))
	markers := []string{
		"restricted", "age-restricted", "altersbeschränkt", "mature content",
		"login erforderlich", "stream became restricted",
	}
	
	for _, marker := range markers {
		if strings.Contains(combined, marker) {
			return true
		}
	}
	return false
}

func dependencyText(texts ...string) bool {
	combined := strings.ToLower(strings.Join(texts, " "))
	markers := []string{
		"cannot find module", "not installed", "command not found",
		"no such file", "executable doesn't exist",
	}
	
	for _, marker := range markers {
		if strings.Contains(combined, marker) {
			return true
		}
	}
	return false
}

func offlineText(texts ...string) bool {
	combined := strings.ToLower(strings.Join(texts, " "))
	markers := []string{
		"not currently live", "is not live", "user is offline", `"islive":false`,
	}
	
	for _, marker := range markers {
		if strings.Contains(combined, marker) {
			return true
		}
	}
	return false
}

func resolvedQualityFromURL(url string) string {
	for _, key := range QUALITY_ORDER {
		if strings.Contains(url, "_"+key+".") {
			return key
		}
	}
	if strings.Contains(url, "_uhd.") || strings.Contains(url, "_full_hd") {
		return "uhd_60"
	}
	return "unknown"
}

func qualitiesFromStreams(streams interface{}) []interface{} {
	merged := make(map[string]map[string]interface{})
	seen := make(map[string]bool)
	
	if streamsList, ok := streams.([]interface{}); ok {
		for _, stream := range streamsList {
			if streamMap, ok := stream.(map[string]interface{}); ok {
				url, _ := streamMap["url"].(string)
				if url == "" {
					continue
				}
				
				base := strings.Split(url, "?")[0]
				if seen[base] {
					continue
				}
				seen[base] = true
				
				key := ""
				if q, ok := streamMap["resolvedQuality"].(string); ok {
					key = q
				} else {
					key = resolvedQualityFromURL(url)
				}
				
				container := ""
				if c, ok := streamMap["container"].(string); ok {
					container = c
				} else if strings.Contains(url, ".m3u8") {
					container = "hls"
				} else {
					container = "flv"
				}
				
				if _, exists := merged[key]; !exists {
					merged[key] = map[string]interface{}{
						"key": key,
						"label": func() string {
							if label, ok := QUALITY_LABELS[key]; ok {
								return label
							}
							return key
						}(),
						"height": 0,
						"hls": nil,
						"flv": nil,
						"source": "playwright",
					}
				}
				
				entry := merged[key]
				if (container == "hls" || container == "flv") && entry[container] == nil {
					entry[container] = url
				}
			}
		}
	}
	
	order := make(map[string]int)
	for i, key := range QUALITY_ORDER {
		order[key] = i
	}
	
	result := make([]interface{}, 0, len(merged))
	keys := make([]string, 0, len(merged))
	for k := range merged {
		keys = append(keys, k)
	}
	
	sort.Slice(keys, func(i, j int) bool {
		keyI, keyJ := keys[i], keys[j]
		if keyI == "ao" {
			return false
		}
		if keyJ == "ao" {
			return true
		}
		if idxI, okI := order[keyI]; okI {
			if idxJ, okJ := order[keyJ]; okJ {
				return idxI < idxJ
			}
			return true
		}
		if _, okJ := order[keyJ]; okJ {
			return false
		}
		return keyI < keyJ
	})
	
	for _, key := range keys {
		result = append(result, merged[key])
	}
	
	return result
}

func mergeQualities(primary, secondary []interface{}) []interface{} {
	byKey := make(map[string]map[string]interface{})
	orderedKeys := []string{}
	
	allEntries := append(primary, secondary...)
	for _, entry := range allEntries {
		if entryMap, ok := entry.(map[string]interface{}); ok {
			if key, ok := entryMap["key"].(string); ok && key != "" {
				if _, exists := byKey[key]; !exists {
					newEntry := make(map[string]interface{})
					for k, v := range entryMap {
						newEntry[k] = v
					}
					byKey[key] = newEntry
					orderedKeys = append(orderedKeys, key)
				} else {
					existing := byKey[key]
					for _, container := range []string{"hls", "flv"} {
						if existing[container] == nil {
							if url, ok := entryMap[container].(string); ok && url != "" {
								existing[container] = url
							}
						}
					}
				}
			}
		}
	}
	
	result := make([]interface{}, len(orderedKeys))
	for i, key := range orderedKeys {
		result[i] = byKey[key]
	}
	return result
}

func pythonFirst(operation, handle string, timeout int) *Result {
	scriptDir := filepath.Dir(os.Args[0])
	monitorScript := filepath.Join(filepath.Dir(scriptDir), "tiktok-monitor", "tt-live.sh")
	
	command := []string{"bash", monitorScript, operation, handle}
	if operation == "url" {
		command = append(command, "--verbose", "--json")
	}
	
	code, stdout, stderr, _ := runBounded(command, timeout)
	data := jsonObject(stdout, stderr)
	url := findURL(stdout, data)
	source := "python_api"
	
	re := regexp.MustCompile(`# source:\s*([A-Za-z0-9_-]+)`)
	if match := re.FindStringSubmatch(stderr); len(match) > 1 {
		source = "python_" + strings.ReplaceAll(match[1], "-", "_")
	} else if data != nil {
		if src, ok := data["source"].(string); ok {
			source = "python_" + strings.ReplaceAll(src, "-", "_")
		}
	}
	
	if operation == "url" && code == 0 && url != "" {
		var info map[string]interface{}
		var qualities []interface{}
		var roomID string
		
		if data != nil {
			if i, ok := data["info"].(map[string]interface{}); ok {
				info = i
			}
			if q, ok := data["qualities"].([]interface{}); ok {
				qualities = q
			}
			if rid, ok := data["room_id"].(string); ok {
				roomID = rid
			} else if rid, ok := data["room_id"].(float64); ok {
				roomID = fmt.Sprintf("%.0f", rid)
			}
		}
		
		return &Result{
			Status:    "live",
			Method:    source,
			ExitCode:  0,
			URL:       url,
			Info:      info,
			Qualities: qualities,
			RoomID:    roomID,
		}
	}
	
	if operation == "check" && data != nil {
		live := data["live"]
		if live == true && code == 0 {
			return &Result{
				Status:   "live",
				Method:   "python_webcast",
				ExitCode: 0,
			}
		}
		if live == false && code == EXIT_OFFLINE {
			return &Result{
				Status:   "offline",
				Method:   "python_webcast",
				ExitCode: EXIT_OFFLINE,
			}
		}
	}
	
	if code == EXIT_OFFLINE {
		return &Result{
			Status:   "offline",
			Method:   source,
			ExitCode: EXIT_OFFLINE,
		}
	}
	
	status := "technical_error"
	if dependencyText(stdout, stderr) {
		status = "dependency_missing"
	}
	
	return &Result{
		Status:   status,
		Method:   source,
		ExitCode: EXIT_TECHNICAL,
	}
}

func directMediaFallback(handle string, timeout int) *Result {
	candidates := [][]string{
		{
			"streamlink", "--stream-url",
			fmt.Sprintf("https://www.tiktok.com/@%s/live", handle),
			"720p,best,480p,360p,worst",
		},
		{
			"yt-dlp", "-g", "-f", "best[height<=720]/best",
			fmt.Sprintf("https://www.tiktok.com/@%s/live", handle),
		},
	}
	
	available := false
	for _, command := range candidates {
		method := ""
		if command[0] == "streamlink" {
			method = "direct_streamlink"
		} else {
			method = "direct_yt_dlp"
		}
		
		localTimeout := timeout
		if localTimeout > 45 {
			localTimeout = 45
		}
		
		code, stdout, stderr, _ := runBounded(command, localTimeout)
		if code != 0 && dependencyText(stderr) {
			continue
		}
		
		available = true
		data := jsonObject(stdout, stderr)
		url := findURL(stdout, data)
		
		if code == 0 && url != "" && streamURLIsPlayable(url, timeout) {
			return &Result{
				Status:   "live",
				Method:   method,
				ExitCode: 0,
				URL:      url,
			}
		}
	}
	
	exitCode := EXIT_TECHNICAL
	if !available {
		exitCode = 0 // dependency_missing doesn't use technical exit code
	}
	
	return &Result{
		Status:   func() string {
			if available {
				return "technical_error"
			}
			return "dependency_missing"
		}(),
		Method:   "direct_media_fallbacks",
		ExitCode: exitCode,
	}
}

func nodeFallback(operation, handle, quality string, timeout int) *Result {
	scriptDir := filepath.Dir(os.Args[0])
	pwEnhanced := filepath.Join(filepath.Dir(scriptDir), "skills", "tiktok-live-mon")
	pwBasic := filepath.Join(filepath.Dir(scriptDir), "skills", "tiktok-live", "scripts")
	
	var candidates [][]interface{}
	if operation == "check" {
		candidates = [][]interface{}{
			{"playwright_enhanced", filepath.Join(pwEnhanced, "tiktok-check-profile.js"), []string{handle}},
			{"playwright_basic", filepath.Join(pwBasic, "tiktok-check-profile.js"), []string{handle}},
		}
	} else {
		candidates = [][]interface{}{
			{"playwright_streamlink_ytdlp", filepath.Join(pwEnhanced, "tiktok-get-stream.js"), []string{handle, quality, "--json"}},
			{"playwright_network_basic", filepath.Join(pwBasic, "tiktok-get-stream.js"), []string{handle, "--json"}},
		}
	}
	
	statuses := []string{}
	for _, candidate := range candidates {
		method := candidate[0].(string)
		script := candidate[1].(string)
		extra := candidate[2].([]string)
		
		command := append([]string{"node", script}, extra...)
		code, stdout, stderr, _ := runBounded(command, timeout)
		data := jsonObject(stdout, stderr)
		url := findURL(stdout, data)
		
		jsonData, _ := json.Marshal(data)
		if restrictionText(stdout, stderr, string(jsonData)) {
			return &Result{
				Status:     "restricted",
				Method:     method,
				ExitCode:   EXIT_OFFLINE,
				SourceData: data,
			}
		}
		
		if code == 0 && operation == "url" && url != "" {
			if streamURLIsPlayable(url, timeout) {
				qualities := []interface{}{}
				if data != nil {
					if streams, ok := data["streams"]; ok {
						qualities = qualitiesFromStreams(streams)
					}
				}
				return &Result{
					Status:     "live",
					Method:     method,
					ExitCode:   0,
					URL:        url,
					Qualities:  qualities,
					SourceData: data,
				}
			}
			statuses = append(statuses, "technical_error")
			continue
		}
		
		if data != nil {
			live := data["live"]
			if live == nil {
				live = data["isLive"]
			}
			if live == false {
				// recordIdentity would go here but we don't have the implementation
				statuses = append(statuses, "offline")
				continue
			}
			if code == 0 && operation == "check" {
				if live == true {
					return &Result{
						Status:     "live",
						Method:     method,
						ExitCode:   0,
						SourceData: data,
					}
				}
			}
		}
		
		jsonData, _ = json.Marshal(data)
		if offlineText(stdout, stderr, string(jsonData)) {
			statuses = append(statuses, "offline")
			continue
		}
		
		if dependencyText(stdout, stderr) {
			statuses = append(statuses, "dependency_missing")
		} else {
			statuses = append(statuses, "technical_error")
		}
	}
	
	if len(statuses) > 0 {
		allOffline := true
		allDependencyMissing := true
		
		for _, status := range statuses {
			if status != "offline" {
				allOffline = false
			}
			if status != "dependency_missing" {
				allDependencyMissing = false
			}
		}
		
		if allOffline {
			return &Result{
				Status:   "offline",
				Method:   "all_node_fallbacks",
				ExitCode: EXIT_OFFLINE,
			}
		}
		
		if allDependencyMissing {
			return &Result{
				Status:   "dependency_missing",
				Method:   "all_node_fallbacks",
				ExitCode: EXIT_TECHNICAL,
			}
		}
	}
	
	return &Result{
		Status:   "technical_error",
		Method:   "all_available_methods",
		ExitCode: EXIT_TECHNICAL,
	}
}

func dispatch(operation, handle, quality string, timeout int, outputJSON bool) int {
	slot, err := acquireDispatchSlot()
	if err != nil {
		final := &Result{
			Status:   "overloaded",
			Method:   "concurrency_preflight",
			ExitCode: EXIT_OVERLOADED,
		}
		payload := payloadFor(final)
		json.NewEncoder(os.Stdout).Encode(payload)
		return final.ExitCode
	}
	defer slot.Close()
	defer syscall.Flock(int(slot.Fd()), syscall.LOCK_UN)
	
	first := pythonFirst(operation, handle, timeout)
	var final *Result
	
	if operation == "url" && first.Status == "live" && first.URL != "" {
		final = first
	} else {
		var direct *Result
		if operation == "url" && first.Status == "offline" {
			direct = directMediaFallback(handle, timeout)
		}
		
		var fallback *Result
		if direct != nil && direct.Status == "live" {
			fallback = direct
		} else {
			fallback = nodeFallback(operation, handle, quality, timeout)
		}
		
		if first.Status == "offline" && fallback.Status == "offline" {
			time.Sleep(OFFLINE_RECHECK_DELAY_SECONDS * time.Second)
			recheck := pythonFirst(operation, handle, timeout)
			if recheck.Status == "live" {
				fallback = recheck
			} else if recheck.Status != "offline" {
				fallback = &Result{
					Status:   "technical_error",
					Method:   "offline_recheck_inconclusive",
					ExitCode: EXIT_TECHNICAL,
				}
			} else if operation == "url" {
				directRecheck := directMediaFallback(handle, timeout)
				if directRecheck.Status == "live" {
					fallback = directRecheck
				}
			}
		}
		
		if fallback.Status == "offline" && first.Status != "offline" {
			final = &Result{
				Status:   "technical_error",
				Method:   "source_disagreement",
				ExitCode: EXIT_TECHNICAL,
			}
		} else if fallback.Status == "live" || fallback.Status == "offline" || fallback.Status == "restricted" {
			final = fallback
		} else if first.Status == "live" {
			final = first
		} else {
			final = fallback
		}
	}
	
	payload := payloadFor(final)
	if outputJSON || operation == "check" || final.Status == "overloaded" {
		json.NewEncoder(os.Stdout).Encode(payload)
	} else if final.URL != "" {
		fmt.Println(final.URL)
	}
	
	if outputJSON && (final.Status == "offline" || final.Status == "restricted") {
		return 0
	}
	return final.ExitCode
}

func main() {
	if len(os.Args) < 3 {
		fmt.Fprintf(os.Stderr, "Usage: %s <check|url> <handle> [--json] [--quality <quality>] [--timeout <seconds>]\n", os.Args[0])
		os.Exit(EXIT_USAGE)
	}
	
	operation := os.Args[1]
	if operation != "check" && operation != "url" {
		fmt.Fprintf(os.Stderr, "Operation must be 'check' or 'url'\n")
		os.Exit(EXIT_USAGE)
	}
	
	handle, err := normalizeHandle(os.Args[2])
	if err != nil {
		fmt.Fprintf(os.Stderr, "Invalid handle: %v\n", err)
		os.Exit(EXIT_USAGE)
	}
	
	quality := "hd"
	timeout := 45
	outputJSON := false
	
	for i := 3; i < len(os.Args); i++ {
		arg := os.Args[i]
		if arg == "--json" {
			outputJSON = true
		} else if arg == "--quality" && i+1 < len(os.Args) {
			quality = os.Args[i+1]
			i++
		} else if arg == "--timeout" && i+1 < len(os.Args) {
			if t, err := strconv.Atoi(os.Args[i+1]); err == nil && t >= 1 && t <= 120 {
				timeout = t
			}
			i++
		}
	}
	
	os.Exit(dispatch(operation, handle, quality, timeout, outputJSON))
}
