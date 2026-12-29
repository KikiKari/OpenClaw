// abstraction-provenance: {"artifact_sha256": "b2fc5f7d6c55fb7d4a7f3dffa0ef5acda9a733eb885cf92a9ba345ca1e41beda", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "go"}
// tiktok-check-profile.js — portiert nach go
// Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

//go:build ignore

// TikTok Live Status Checker
// Prüft ausschließlich profilgebundene Live-Indikatoren.
// Der allgemeine TikTok-Navigationspunkt "LIVE" ist kein Statussignal.
// Unterstützt @handle-Normalisierung und optionalen Node-Lastschutz
// via TIKTOK_MAX_LOAD_PER_CPU (Exit-Code 75 bei NODE_BUSY).

package main

import (
	"context"
	"encoding/json"
	"fmt"
	"math"
	"os"
	"os/exec"
	"regexp"
	"runtime"
	"strings"
	"time"

	"github.com/chromedp/cdproto/runtime"
	"github.com/chromedp/chromedp"
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "Usage: go run tiktok-check-profile.go <username>")
		os.Exit(1)
	}

	rawUsername := os.Args[1]
	re := regexp.MustCompile(`^@+`)
	username := re.ReplaceAllString(rawUsername, "")
	if username == "" {
		fmt.Fprintln(os.Stderr, "Username must not be empty")
		os.Exit(1)
	}

	if err := rejectBusyNode(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(75)
	}

	isLive, err := checkLiveStatus(username)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}

	if isLive {
		os.Exit(0)
	}
	os.Exit(1)
}

func rejectBusyNode() error {
	limitStr := os.Getenv("TIKTOK_MAX_LOAD_PER_CPU")
	if limitStr == "" {
		return nil
	}

	var limit float64
	_, err := fmt.Sscanf(limitStr, "%f", &limit)
	if err != nil || limit <= 0 {
		return nil
	}

	cpuCount := runtime.NumCPU()
	if cpuCount < 1 {
		cpuCount = 1
	}

	// Load average (1 minute) from /proc/loadavg
	loadAvg, err := getLoadAvg()
	if err != nil {
		return fmt.Errorf("failed to get load average: %w", err)
	}

	normalizedLoad := loadAvg / float64(cpuCount)
	if normalizedLoad > limit {
		return fmt.Errorf("NODE_BUSY normalizedLoad=%.2f limit=%.2f", normalizedLoad, limit)
	}

	return nil
}

func getLoadAvg() (float64, error) {
	data, err := os.ReadFile("/proc/loadavg")
	if err != nil {
		return 0, err
	}
	parts := strings.Fields(string(data))
	if len(parts) < 1 {
		return 0, fmt.Errorf("unexpected /proc/loadavg format")
	}
	return strconvToFloat64(parts[0])
}

func strconvToFloat64(s string) (float64, error) {
	var f float64
	_, err := fmt.Sscanf(s, "%f", &f)
	return f, err
}

func checkLiveStatus(username string) (bool, error) {
	ctx, cancel := chromedp.NewContext(context.Background())
	defer cancel()

	// Set up browser options
	opts := append(chromedp.DefaultExecAllocatorOptions[:],
		chromedp.Flag("headless", true),
		chromedp.Flag("no-sandbox", true),
		chromedp.Flag("disable-gpu", true),
	)
	allocCtx, cancel := chromedp.NewExecAllocator(context.Background(), opts...)
	defer cancel()

	// Create browser context
	ctx, cancel = chromedp.NewContext(allocCtx, chromedp.WithLogf(func(format string, args ...interface{}) {
		// silence logs
	}))
	defer cancel()

	// Set user agent and viewport
	chromedp.ListenTarget(ctx, func(ev interface{}) {
		switch e := ev.(type) {
		case *runtime.EventConsoleAPICalled:
			// ignore console logs
		}
	})

	var isLive bool
	var indicators struct {
		LiveIcon      bool `json:"liveIcon"`
		LiveBadge     bool `json:"liveBadge"`
		LiveBorder    bool `json:"liveBorder"`
		LiveLink      bool `json:"liveLink"`
		LiveIndicator bool `json:"liveIndicator"`
	}

	err := chromedp.Run(ctx,
		chromedp.Navigate(`https://www.tiktok.com/@`+username),
		chromedp.WaitVisible(`[data-e2e="creator-page-header"]`, chromedp.ByQuery),
		chromedp.Sleep(2*time.Second),
		// Try to close cookie banner
		chromedp.WaitVisible(`button:has-text("Verstanden")`, chromedp.ByQuery),
		chromedp.Click(`button:has-text("Verstanden")`, chromedp.ByQuery, chromedp.NodeVisible),
		chromedp.Sleep(1*time.Second),
		chromedp.WaitVisible(`button:has-text("Akzeptieren")`, chromedp.ByQuery),
		chromedp.Click(`button:has-text("Akzeptieren")`, chromedp.ByQuery, chromedp.NodeVisible),
		chromedp.Sleep(500*time.Millisecond),
		chromedp.WaitVisible(`button:has-text("Alle akzeptieren")`, chromedp.ByQuery),
		chromedp.Click(`button:has-text("Alle akzeptieren")`, chromedp.ByQuery, chromedp.NodeVisible),
		chromedp.Sleep(3*time.Second),
		chromedp.WaitLoad(`networkidle`, chromedp.ByQuery),
		chromedp.Sleep(2*time.Second),
		// Screenshot if DEBUG=1
		chromedp.ActionFunc(func(ctx context.Context) error {
			if os.Getenv("DEBUG") == "1" {
				// capture screenshot
				buf, _, err := chromedp.CaptureScreenshot(ctx).Do(ctx)
				if err != nil {
					return err
				}
				err = os.WriteFile("/tmp/tiktok-"+username+".png", buf, 0644)
				if err != nil {
					return err
				}
			}
			return nil
		}),
		// Check live icon
		chromedp.WaitVisible(`[data-e2e="live-icon"]`, chromedp.ByQuery, chromedp.NodeVisible),
		chromedp.ActionFunc(func(ctx context.Context) error {
			var visible bool
			err := chromedp.Run(ctx,
				chromedp.WaitVisible(`[data-e2e="live-icon"]`, chromedp.ByQuery, chromedp.NodeVisible),
				chromedp.Evaluate(`document.querySelector('[data-e2e="live-icon"]') !== null`, &visible),
			)
			if err != nil {
				indicators.LiveIcon = false
			} else {
				indicators.LiveIcon = visible
			}
			return nil
		}),
		// Check live badge
		chromedp.WaitVisible(`[data-e2e="creator-page-header"]`, chromedp.ByQuery),
		chromedp.ActionFunc(func(ctx context.Context) error {
			var badgeVisible bool
			err := chromedp.Run(ctx,
				chromedp.WaitVisible(`[data-e2e="creator-page-header"]`, chromedp.ByQuery),
				chromedp.Evaluate(`Array.from(document.querySelectorAll('[data-e2e="creator-page-header"]')).some(el => el.textContent.trim().toUpperCase() === 'LIVE')`, &badgeVisible),
			)
			if err != nil {
				indicators.LiveBadge = false
			} else {
				indicators.LiveBadge = badgeVisible
			}
			return nil
		}),
		// Check live border
		chromedp.ActionFunc(func(ctx context.Context) error {
			var hasLiveBorder bool
			err := chromedp.Run(ctx,
				chromedp.WaitVisible(`img[data-e2e="avatar"]`, chromedp.ByQuery),
				chromedp.Evaluate(`
					(() => {
						const el = document.querySelector('img[data-e2e="avatar"]');
						if (!el) return false;
						const style = window.getComputedStyle(el);
						const parent = el.parentElement;
						const parentStyle = parent ? window.getComputedStyle(parent) : null;
						const colors = [style.borderColor, style.outlineColor, parentStyle ? parentStyle.borderColor : null];
						for (const c of colors) {
							if (c && (c.includes('255') || c.includes('red') || c.includes('rgb(254') || c.includes('fe2c55') || c.includes('#fe2c'))) return true;
						}
						if (style.boxShadow && (style.boxShadow.includes('255') || style.boxShadow.includes('254'))) return true;
						return false;
					})()
				`, &hasLiveBorder),
			)
			if err != nil {
				hasLiveBorder = false
			}
			indicators.LiveBorder = hasLiveBorder
			return nil
		}),
		// Check live link
		chromedp.ActionFunc(func(ctx context.Context) error {
			var hasLiveLink bool
			err := chromedp.Run(ctx,
				chromedp.WaitVisible(`a[href*="/@`+username+`/live"]`, chromedp.ByQuery),
				chromedp.Evaluate(`document.querySelector('a[href*="/@`+username+`/live"]') !== null`, &hasLiveLink),
			)
			if err != nil {
				hasLiveLink = false
			}
			indicators.LiveLink = hasLiveLink
			return nil
		}),
		// Check live indicator
		chromedp.ActionFunc(func(ctx context.Context) error {
			var indicatorVisible bool
			err := chromedp.Run(ctx,
				chromedp.WaitVisible(`[class*="live-indicator"], div[class*="LiveBadge"]`, chromedp.ByQuery),
				chromedp.Evaluate(`document.querySelector('[class*="live-indicator"], div[class*="LiveBadge"]') !== null`, &indicatorVisible),
			)
			if err != nil {
				indicatorVisible = false
			}
			indicators.LiveIndicator = indicatorVisible
			return nil
		}),
		chromedp.ActionFunc(func(ctx context.Context) error {
			isLive = indicators.LiveIcon || indicators.LiveBadge || indicators.LiveBorder || indicators.LiveLink || indicators.LiveIndicator
			return nil
		}),
	)

	if err != nil {
		return false, fmt.Errorf("chromedp error: %w", err)
	}

	result := map[string]interface{}{
		"username":  username,
		"isLive":    isLive,
		"timestamp": time.Now().UTC().Format(time.RFC3339),
		"indicators": indicators,
	}

	jsonBytes, _ := json.MarshalIndent(result, "", "  ")
	fmt.Println(string(jsonBytes))

	return isLive, nil
}
