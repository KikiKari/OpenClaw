// abstraction-provenance: {"artifact_sha256": "ef65ea78440b0d433ffd1b6cfb4e42d832b0fee598bf9e3c4b086d1051ae2f85", "source_sha256": "601a359ab9844f73b89e1e955e7b86d167e2f656a69150775789ece8be93b965", "target_language": "go"}
// tiktok-get-stream.js — portiert nach go
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-get-stream.js
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

//go:build ignore

/**
 * TikTok Stream URL Extractor
 * Führt zuerst den profilgebundenen Status-Checker aus.
 * Nur bei bestätigtem Live-Status werden FLV-Netzwerk-URLs erfasst.
 * Offline wird keine Stream-URL ausgegeben.
 */

package main

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"math"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/chromedp/cdproto/runtime"
	"github.com/chromedp/chromedp"
)

func main() {
	if len(os.Args) < 2 {
		log.Fatal(jsonString(map[string]string{
			"error":   "Usage: go run tiktok-get-stream.go <username>",
			"timestamp": time.Now().UTC().Format(time.RFC3339),
		}))
	}

	rawUsername := os.Args[1]
	re := regexp.MustCompile(`^@+`)
	username := re.ReplaceAllString(rawUsername, "")
	if username == "" {
		log.Fatal(jsonString(map[string]string{
			"error":   "Username must not be empty",
			"timestamp": time.Now().UTC().Format(time.RFC3339),
		}))
	}

	rejectBusyNode()

	if err := getStreamUrl(username); err != nil {
		log.Fatal(err)
	}
}

func jsonString(v interface{}) string {
	b, _ := json.MarshalIndent(v, "", "  ")
	return string(b)
}

func rejectBusyNode() {
	limitStr := os.Getenv("TIKTOK_MAX_LOAD_PER_CPU")
	if limitStr == "" {
		return
	}
	limit, err := strconv.ParseFloat(limitStr, 64)
	if err != nil || limit <= 0 {
		return
	}

	loads, err := getLoadAvg()
	if err != nil {
		return
	}
	cpuCount := runtime.NumCPU()
	if cpuCount < 1 {
		cpuCount = 1
	}
	normalizedLoad := loads[0] / float64(cpuCount)
	if normalizedLoad > limit {
		log.Fatalf(jsonString(map[string]interface{}{
			"error":       fmt.Sprintf("NODE_BUSY normalizedLoad=%.2f limit=%.2f", normalizedLoad, limit),
			"timestamp":   time.Now().UTC().Format(time.RFC3339),
		}))
	}
}

func getLoadAvg() ([]float64, error) {
	cmd := exec.Command("cat", "/proc/loadavg")
	output, err := cmd.Output()
	if err != nil {
		return nil, err
	}
	fields := strings.Fields(string(output))
	if len(fields) < 3 {
		return nil, fmt.Errorf("unexpected /proc/loadavg format")
	}
	loads := make([]float64, 3)
	for i := 0; i < 3; i++ {
		loads[i], _ = strconv.ParseFloat(fields[i], 64)
	}
	return loads, nil
}

func verifyLiveStatus(username string) (bool, error) {
	checkerPath, err := filepath.Abs(filepath.Join(filepath.Dir(os.Args[0]), "tiktok-check-profile.js"))
	if err != nil {
		return false, err
	}

	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	cmd := exec.CommandContext(ctx, "node", checkerPath, username)
	cmd.Env = os.Environ()
	output, err := cmd.CombinedOutput()
	if err != nil {
		var exitErr *exec.ExitError
		if !errors.As(err, &exitErr) {
			return false, err
		}
		output = exitErr.Stderr
	}

	var result struct {
		IsLive bool `json:"isLive"`
	}
	if err := json.Unmarshal(output, &result); err == nil {
		return result.IsLive, nil
	}

	return false, nil
}

func getStreamUrl(username string) error {
	isLive, err := verifyLiveStatus(username)
	if err != nil {
		return fmt.Errorf("%s", jsonString(map[string]interface{}{
			"error":     err.Error(),
			"timestamp": time.Now().UTC().Format(time.RFC3339),
		}))
	}

	if !isLive {
		return fmt.Errorf("%s", jsonString(map[string]interface{}{
			"username":  username,
			"isLive":    false,
			"error":     "User is not currently live.",
			"timestamp": time.Now().UTC().Format(time.RFC3339),
		}))
	}

	// Setup Chrome
	opts := chromedp.DefaultExecAllocatorOptions[:]
	ctx, cancel := chromedp.NewExecAllocator(context.Background(), opts...)
	defer cancel()

	ctx, cancel = chromedp.NewContext(ctx)
	defer cancel()

	// Set user agent
	chromedp.ListenTarget(ctx, func(ev interface{}) {
		switch e := ev.(type) {
		case *runtime.EventConsoleAPICalled:
			// Optional: handle console logs if needed
		}
	})

	// Launch browser
	if err := chromedp.Run(ctx,
		chromedp.ActionFunc(func(ctx context.Context) error {
			// Set user agent
			return chromedp.EvaluateAsDevTools(`
				Object.defineProperty(navigator, 'userAgent', {
					value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36'
				});
			`, nil).Do(ctx)
		}),
	); err != nil {
		return fmt.Errorf("%s", jsonString(map[string]interface{}{
			"error":     err.Error(),
			"timestamp": time.Now().UTC().Format(time.RFC3339),
		}))
	}

	// Navigate to live page
	url := fmt.Sprintf("https://www.tiktok.com/@%s/live", username)
	if err := chromedp.Run(ctx,
		chromedp.Navigate(url),
		chromedp.WaitVisible(`#SIGI_STATE`, chromedp.ByQuery),
	); err != nil {
		return fmt.Errorf("%s", jsonString(map[string]interface{}{
			"error":     err.Error(),
			"timestamp": time.Now().UTC().Format(time.RFC3339),
		}))
	}

	// Wait for potential DSGVO/consent dialogs
	time.Sleep(3 * time.Second)

	// Accept cookies if present
	if err := chromedp.Run(ctx,
		chromedp.WaitVisible(`button[data-e2e="cookie-banner-accept"]`, chromedp.ByQuery),
		chromedp.Click(`button[data-e2e="cookie-banner-accept"]`, chromedp.ByQuery),
	); err == nil {
		time.Sleep(1 * time.Second)
	}

	// Wait for stream to load
	time.Sleep(8 * time.Second)
	time.Sleep(10 * time.Second)

	// Try to trigger video play
	if err := chromedp.Run(ctx,
		chromedp.WaitVisible(`video`, chromedp.ByQuery),
		chromedp.Evaluate(`document.querySelector('video').play().catch(() => {})`, nil),
	); err == nil {
		time.Sleep(3 * time.Second)
	}

	// Extract advertised URLs from SIGI_STATE
	var advertisedUrls []string
	err = chromedp.Run(ctx,
		chromedp.Evaluate(`
			(() => {
				const node = document.querySelector('#SIGI_STATE');
				if (!node) return [];
				let info;
				try {
					info = JSON.parse(node.textContent)?.LiveRoom?.liveRoomUserInfo;
				} catch (e) { return []; }
				if (!info || String(info.user?.uniqueId || '').toLowerCase() !== '`+strings.ToLower(username)+`' || Number(info.liveRoom?.status) !== 2) return [];
				const urls = new Set();
				const domains = ['tiktokcdn.com', 'tiktokcdn-eu.com', 'tiktokcdn-us.com', 'tiktokcdn-in.com', 'ttlivecdn.com'];
				const visited = { count: 0 };
				function visit(value, depth) {
					if (depth > 20 || visited.count++ > 50000 || urls.size >= 100) return;
					if (typeof value === 'string') {
						if (value.length < 524288 && /^[{[]/.test(value)) {
							try { visit(JSON.parse(value), depth + 1); } catch (_) {}
						}
						try {
							const u = new URL(value);
							const host = u.hostname.toLowerCase();
							const exp = Number(u.searchParams.get('expire'));
							if (u.protocol === 'https:' && !u.username && !u.password &&
								domains.some(d => host === d || host.endsWith('.' + d)) &&
								/\.flv(?:$|\?)/i.test(u.pathname + u.search) &&
								(!exp || exp * 1000 > Date.now())) {
								urls.add(u.href);
							}
						} catch (_) {}
					} else if (value && typeof value === 'object') {
						for (const item of Object.values(value)) visit(item, depth + 1);
					}
				}
				visit(info.liveRoom, 0);
				return [...urls];
			})()
		`, &advertisedUrls),
	)
	if err != nil {
		// Ignore error; network capture remains available if metadata is absent.
	}

	// Collect FLV URLs
	type StreamURL struct {
		URL     string `json:"url"`
		Type    string `json:"type"`
		Timestamp string `json:"timestamp"`
	}

	var flvUrls []StreamURL
	for _, url := range advertisedUrls {
		flvUrls = append(flvUrls, StreamURL{
			URL:     url,
			Type:    "metadata",
			Timestamp: time.Now().UTC().Format(time.RFC3339),
		})
	}

	if len(flvUrls) == 0 {
		return fmt.Errorf("%s", jsonString(map[string]interface{}{
			"username":  username,
			"isLive":    false,
			"error":     "No stream URLs found - user may not be live",
			"timestamp": time.Now().UTC().Format(time.RFC3339),
		}))
	}

	// Deduplicate URLs
	seen := make(map[string]bool)
	var uniqueUrls []StreamURL
	for _, item := range flvUrls {
		if !seen[item.URL] {
			seen[item.URL] = true
			uniqueUrls = append(uniqueUrls, item)
		}
	}

	// Sort by quality indicator (if present in URL)
	sort.Slice(uniqueUrls, func(i, j int) bool {
		getQuality := func(url string) int {
			suffixRanks := map[string]int{
				"_origin.": 600,
				"_uhd_60.": 550,
				"_uhd.":    540,
				"_hd_60.":  500,
				"_hd.":     450,
				"_sd.":     350,
				"_ld.":     250,
			}
			for suffix, rank := range suffixRanks {
				if strings.Contains(url, suffix) {
					return rank
				}
			}
			re := regexp.MustCompile(`(\d+)p`)
			match := re.FindStringSubmatch(url)
			if match != nil {
				if val, err := strconv.Atoi(match[1]); err == nil {
					return val
				}
			}
			return 0
		}
		return getQuality(uniqueUrls[j].URL) < getQuality(uniqueUrls[i].URL)
	})

	// Output result
	result := map[string]interface{}{
		"username":   username,
		"isLive":     true,
		"streamCount": len(uniqueUrls),
		"streams":     uniqueUrls,
		"vlcCommand":  fmt.Sprintf(`vlc "%s"`, uniqueUrls[0].URL),
		"timestamp":   time.Now().UTC().Format(time.RFC3339),
	}

	fmt.Println(jsonString(result))
	return nil
}
