// abstraction-provenance: {"artifact_sha256": "f6e67b4808862100d9a662828ef47e94bbf5c1bee92ff8bbd67274f9da531af8", "source_sha256": "b2b002bec47846f7cfa5b0d63d41193bca1173b893884b0339d8263cd9abbc6a", "target_language": "go"}
// check_alive.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


/*
check_alive.go — One-shot TikTok room liveness check.

Part of the separate browser-free tiktok-monitor component.
Standalone tool. Go port of the browser-console check_alive snippet.
Takes a numeric room_id, calls webcast/room/check_alive, prints the
result as a flat JSON object to stdout.

Self-contained: no import of tt_live.py, no shared helpers.

Usage:
  check_alive.go <room_id>

Exit codes:
  0  room is alive
  1  room is NOT alive (offline / ended)
  2  error: usage, validation, HTTP fetch, or parse failure

stdout: one JSON object with these fields:
  room_id     (string, as passed in)
  alive       (bool)
  checked_at  (UTC ISO 8601, second precision)
*/

package main

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"
)

// ---------------------------------------------------------------------------
// Constants — match tt_live.py's values, intentionally duplicated to keep
// this tool standalone. If tt_live.py's constants change, mirror them here.
// ---------------------------------------------------------------------------

const REQUEST_TIMEOUT_SEC = 15
const TT_AID = "1988" // TikTok webcast app id

var USER_AGENT = strings.Join([]string{
	"Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
	"(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
}, " ")

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

// nowIso returns UTC ISO 8601 with trailing Z, second precision.
func nowIso() string {
	return time.Now().UTC().Format("2006-01-02T15:04:05Z")
}

// httpGet performs an HTTP GET request using stdlib net/http.
// Returns (status code, body bytes, error).
// On network/timeout errors, returns (0, nil, err).
func httpGet(url string) (int, []byte, error) {
	client := &http.Client{
		Timeout: REQUEST_TIMEOUT_SEC * time.Second,
	}

	req, err := http.NewRequest("GET", url, nil)
	if err != nil {
		return 0, nil, err
	}

	req.Header.Set("User-Agent", USER_AGENT)
	req.Header.Set("Accept", "text/html,application/json,*/*")
	req.Header.Set("Accept-Language", "en-US,en;q=0.9")
	req.Header.Set("Referer", "https://www.tiktok.com/")

	resp, err := client.Do(req)
	if err != nil {
		return 0, nil, err
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return resp.StatusCode, nil, err
	}

	return resp.StatusCode, body, nil
}

// checkAlive calls webcast/room/check_alive for a single room_id.
//
// Endpoint:
//   https://webcast.tiktok.com/webcast/room/check_alive/?aid=1988&room_ids=<id>
//
// Response shape:
//   { "data": [ { "alive": bool, "room_id": int } ], "status_code": 0, ... }
//
// Returns:
//   true   if data[0].alive is truthy
//   false  if data[0] exists and alive is falsy
//   nil    on any failure (non-200, JSON decode error, empty data array)
func checkAlive(roomID string) *bool {
	url := fmt.Sprintf(
		"https://webcast.tiktok.com/webcast/room/check_alive/?aid=%s&room_ids=%s",
		TT_AID, roomID,
	)

	status, body, err := httpGet(url)
	if err != nil || status != 200 || len(body) == 0 {
		return nil
	}

	var envelope map[string]interface{}
	if err := json.Unmarshal(body, &envelope); err != nil {
		return nil
	}

	data, ok := envelope["data"].([]interface{})
	if !ok || len(data) == 0 {
		return nil
	}

	first, ok := data[0].(map[string]interface{})
	if !ok {
		return nil
	}

	aliveVal, exists := first["alive"]
	if !exists {
		return nil
	}

	aliveBool, ok := aliveVal.(bool)
	if !ok {
		// Handle cases where alive might be a number (0 or 1)
		if aliveNum, numOk := aliveVal.(float64); numOk {
			result := aliveNum != 0
			return &result
		}
		return nil
	}

	return &aliveBool
}

// ---------------------------------------------------------------------------
// main
// ---------------------------------------------------------------------------

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintf(os.Stderr, "usage: check_alive.go <room_id>\n")
		os.Exit(2)
	}

	roomID := strings.TrimSpace(os.Args[1])
	if roomID == "" || !isNumeric(roomID) {
		fmt.Fprintf(os.Stderr, "error: invalid room_id (must be numeric): %q\n", os.Args[1])
		os.Exit(2)
	}

	alivePtr := checkAlive(roomID)
	if alivePtr == nil {
		fmt.Fprintf(os.Stderr, "error: failed to check room_id %s (HTTP, parse, or empty response)\n", roomID)
		os.Exit(2)
	}

	result := map[string]interface{}{
		"room_id":    roomID,
		"alive":      *alivePtr,
		"checked_at": nowIso(),
	}

	jsonBytes, err := json.MarshalIndent(result, "", "  ")
	if err != nil {
		fmt.Fprintf(os.Stderr, "error: JSON encoding failed: %v\n", err)
		os.Exit(2)
	}

	fmt.Println(string(jsonBytes))

	if *alivePtr {
		os.Exit(0)
	}
	os.Exit(1)
}

// isNumeric checks if a string contains only digits.
func isNumeric(s string) bool {
	_, err := strconv.Atoi(s)
	return err == nil
}
