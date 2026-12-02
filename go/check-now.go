// abstraction-provenance: {"artifact_sha256": "52a0af0840d3bfffd96d41d76d6739374548380b334f914b621cc8db83e34ee0", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "go"}
// check-now.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"fmt"
	"os"
	"regexp"
	"strings"

	"github.com/Davincible/gowingest"
)

// @deprecated Legacy API probe. Not a canonical Live-status signal.
// See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

func main() {
	username := "example_creator"
	if len(os.Args) > 1 {
		username = os.Args[1]
	}
	
	// Remove leading @ symbols
	re := regexp.MustCompile(`^@+`)
	username = re.ReplaceAllString(username, "")

	conn := gowingest.NewWebcastPushConnection(username)

	getStreamUrl(conn)
}

func getStreamUrl(connection *gowingest.WebcastPushConnection) {
	state, err := connection.GetRoomInfo()
	if err != nil {
		fmt.Printf("ERROR: %s\n", err.Error())
		os.Exit(0)
	}

	if state.IsLive && state.StreamUrl != nil {
		flvURL := "NOT_FOUND"
		hlsURL := "NOT_FOUND"
		rtmpURL := "NOT_FOUND"

		if state.StreamUrl.FlvUrl != "" {
			flvURL = state.StreamUrl.FlvUrl
		}
		if state.StreamUrl.HlsUrl != "" {
			hlsURL = state.StreamUrl.HlsUrl
		}
		if state.StreamUrl.RtmpUrl != "" {
			rtmpURL = state.StreamUrl.RtmpUrl
		}

		fmt.Printf("FLV_URL: %s\n", flvURL)
		fmt.Printf("HLS_URL: %s\n", hlsURL)
		fmt.Printf("RTMP_URL: %s\n", rtmpURL)
	} else {
		fmt.Println("OFFLINE")
	}

	os.Exit(0)
}
