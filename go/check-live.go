// abstraction-provenance: {"artifact_sha256": "504ee4806ad0ae7ba6b4dfa013c251cda1364a93e25f95614d42da7ee5827c1a", "source_sha256": "c359490b2e3dc4b36d5ecbf94f7303d0eb3cb5cf5531b040dbb34c26499aa85d", "target_language": "go"}
// check-live.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"time"
)

// @deprecated Legacy API probe. Not a canonical Live-status signal.
// See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

type RoomInfo struct {
	Data struct {
		RoomID      string `json:"roomId"`
		Status      int    `json:"status"`
		UserCount   int    `json:"user_count"`
		StartTime   int64  `json:"start_time"`
		OwnerInfo   OwnerInfo `json:"owner"`
	} `json:"data"`
}

type OwnerInfo struct {
	DisplayID string `json:"display_id"`
}

func main() {
	username := "example_creator"
	if len(os.Args) > 1 {
		username = strings.TrimLeft(os.Args[1], "@")
	}

	checkLiveStatus(username)
}

func checkLiveStatus(username string) {
	url := fmt.Sprintf("https://www.tiktok.com/api/live/detail/?aid=1988&roomID=%s&screen_resolution=1280%%2A720", username)
	
	client := &http.Client{Timeout: 10 * time.Second}
	req, err := http.NewRequest("GET", url, nil)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Fehler beim Prüfen des Status: %v\n", err)
		os.Exit(1)
		return
	}
	
	// Set headers to mimic browser request
	req.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
	req.Header.Set("Referer", "https://www.tiktok.com/")
	
	resp, err := client.Do(req)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Fehler beim Prüfen des Status: %v\n", err)
		os.Exit(1)
		return
	}
	defer resp.Body.Close()
	
	body, err := io.ReadAll(resp.Body)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Fehler beim Prüfen des Status: %v\n", err)
		os.Exit(1)
		return
	}
	
	var roomInfo RoomInfo
	err = json.Unmarshal(body, &roomInfo)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Fehler beim Prüfen des Status: %v\n", err)
		os.Exit(1)
		return
	}
	
	// Status 2 or 4 typically means live
	isLive := roomInfo.Data.Status == 2 || roomInfo.Data.Status == 4
	
	if isLive {
		fmt.Printf("✅ @%s IST LIVE!\n", username)
		fmt.Printf("Stream ID: %s\n", roomInfo.Data.RoomID)
		fmt.Printf("Zuschauer: %d\n", roomInfo.Data.UserCount)
		startTime := time.Unix(roomInfo.Data.StartTime, 0)
		fmt.Printf("Startzeit: %s\n", startTime.Format("02.01.2006, 15:04:05"))
	} else {
		fmt.Printf("❌ @%s ist NICHT live.\n", username)
	}
	
	os.Exit(0)
}
