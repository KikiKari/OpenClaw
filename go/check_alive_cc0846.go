// abstraction-provenance: {"artifact_sha256": "40b056d245d5e24da4c3e1b8ec31be0fea6dcb38029cbaf9001e147513298ed5", "source_sha256": "cc0846b5b7cd039e07cf8556c16bf6203d0b3f74068f6f2da7f81cc273bbf377", "target_language": "go"}
// check_alive.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:tiktok-monitor/check_alive.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/*
check_alive.go — One-shot TikTok room liveness check.

Standalone tool. Go port of the browser-console check_alive snippet.
Takes a numeric room_id, calls webcast/room/check_alive, prints the
result as a flat JSON object to stdout.

Self-contained: no import of tt_live.go, no shared helpers.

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
// Constants — match tt_live.go's values, intentionally duplicated to keep
// this tool standalone. If tt_live.go's constants change, mirror them here.
// ---------------------------------------------------------------------------

const REQUEST_TIMEOUT_SEC = 15
const TT_AID = "1988" // TikTok webcast app id

const USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

// nowIso returns UTC ISO 8601 with trailing Z, second precision.
func nowIso() string {
	return time.Now().UTC().Format("2006-01-02T15:04:05Z")
}

// httpGet performs a GET request and returns (status, body).
// Returns (0, nil) on URL/network/timeout errors.
func httpGet(url string) (int, []byte) {
	client := &http.Client{
		Timeout: REQUEST_TIMEOUT_SEC * time.Second,
	}

	req, err := http.NewRequest("GET", url, nil)
	if err != nil {
		return 0, nil
	}

	req.Header.Set("User-Agent", USER_AGENT)
	req.Header.Set("Accept", "text/html,application/json,*/*")
	req.Header.Set("Accept-Language", "en-US,en;q=0.9")
	req.Header.Set("Referer", "https://www.tiktok.com/")

	resp, err := client.Do(req)
	if err != nil {
		return 0, nil
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return 0, nil
	}

	return resp.StatusCode, body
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
	url := fmt.Sprintf("https://webcast.tiktok.com/webcast/room/check_alive/?aid=%s&room_ids=%s", TT_AID, roomID)
	status, body := httpGet(url)

	if status != 200 || body == nil {
		return nil
	}

	var envelope struct {
		Data []struct {
			Alive  bool `json:"alive"`
			RoomID int  `json:"room_id"`
		} `json:"data"`
		StatusCode int `json:"status_code"`
	}

	if err := json.Unmarshal(body, &envelope); err != nil {
		return nil
	}

	if len(envelope.Data) == 0 {
		return nil
	}

	result := envelope.Data[0].Alive
	return &result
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

	alive := *alivePtr
	out := map[string]interface{}{
		"room_id":    roomID,
		"alive":      alive,
		"checked_at": nowIso(),
	}

	jsonData, err := json.MarshalIndent(out, "", "  ")
	if err != nil {
		fmt.Fprintf(os.Stderr, "error: failed to marshal JSON output\n")
		os.Exit(2)
	}

	fmt.Println(string(jsonData))
	if alive {
		os.Exit(0)
	} else {
		os.Exit(1)
	}
}

// isNumeric checks if a string contains only digits.
func isNumeric(s string) bool {
	_, err := strconv.Atoi(s)
	return err == nil
}
