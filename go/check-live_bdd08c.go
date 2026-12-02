// abstraction-provenance: {"artifact_sha256": "457a7e5c239be9005a9e434c40bb35099f36d6fba037f4703b4671717c9bbed2", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "go"}
// check-live.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


// LEGACY PROTOTYPE: retained for history only.
// Use tiktok-monitor/tiktok_dispatch.py for operational checks.

package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"time"
)

type RoomInfo struct {
	Data struct {
		RoomInfo struct {
			Status      int `json:"status"`
			RoomID      int `json:"room_id"`
			UserCount   int `json:"user_count"`
		} `json:"room_info"`
	} `json:"data"`
}

func main() {
	username := "example_creator"
	if len(os.Args) > 1 && os.Args[1] != "" {
		username = os.Args[1]
	}

	liveStatus, err := checkLiveStatus(username)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Fehler beim Prüfen des Status: %v\n", err)
		os.Exit(1)
	}

	if liveStatus.IsLive {
		fmt.Printf("✅ @%s IST LIVE!\n", username)
		fmt.Printf("Stream ID: %d\n", liveStatus.RoomID)
		fmt.Printf("Zuschauer: %d\n", liveStatus.ViewerCount)
		fmt.Printf("Startzeit: %s\n", time.Now().Format("02.01.2006, 15:04:05"))
	} else {
		fmt.Printf("❌ @%s ist NICHT live.\n", username)
	}
}

type LiveStatus struct {
	IsLive      bool
	RoomID      int
	ViewerCount int
}

func checkLiveStatus(username string) (*LiveStatus, error) {
	// First get user info to get the room ID
	userURL := fmt.Sprintf("https://www.tiktok.com/@%s", username)
	
	client := &http.Client{}
	req, err := http.NewRequest("GET", userURL, nil)
	if err != nil {
		return nil, err
	}
	
	// Set headers to mimic a browser request
	req.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
	
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	
	// For simplicity, we'll use the API approach
	apiURL := fmt.Sprintf("https://webcast.tiktok.com/webcast/room/info/?aid=1988&room_id=&uniqueId=%s", username)
	
	apiReq, err := http.NewRequest("GET", apiURL, nil)
	if err != nil {
		return nil, err
	}
	
	apiReq.Header.Set("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
	apiReq.Header.Set("Referer", "https://www.tiktok.com/")
	
	apiResp, err := client.Do(apiReq)
	if err != nil {
		return nil, err
	}
	defer apiResp.Body.Close()
	
	if apiResp.StatusCode != 200 {
		return nil, fmt.Errorf("HTTP %d", apiResp.StatusCode)
	}
	
	var roomInfo RoomInfo
	if err := json.NewDecoder(apiResp.Body).Decode(&roomInfo); err != nil {
		return nil, err
	}
	
	status := &LiveStatus{
		IsLive:      roomInfo.Data.RoomInfo.Status == 2, // 2 means live
		RoomID:      roomInfo.Data.RoomInfo.RoomID,
		ViewerCount: roomInfo.Data.RoomInfo.UserCount,
	}
	
	return status, nil
}
