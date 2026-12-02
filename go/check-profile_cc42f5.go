// abstraction-provenance: {"artifact_sha256": "dd104ee6de405e06a88ae0b6583a092ee73f9c8bf30820c2ec9b7761cb4333f3", "source_sha256": "cc42f5ac5bb81f85f36374ef4f2b53d7c2f9837b601cde5059849a307c543c5b", "target_language": "go"}
// check-profile.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-profile.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"strings"
	"time"

	"github.com/chromedp/chromedp"
	"github.com/chromedp/cdproto/runtime"
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "Usage: check-profile <username>")
		os.Exit(1)
	}
	username := os.Args[1]

	// Create context with timeout
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()

	// Create chrome instance with custom options
	opts := append(chromedp.DefaultExecAllocatorOptions[:],
		chromedp.UserAgent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"),
		chromedp.WindowSize(1920, 1080),
	)
	allocCtx, allocCancel := chromedp.NewExecAllocator(ctx, opts...)
	defer allocCancel()

	// Create context for browser
	browserCtx, browserCancel := chromedp.NewContext(allocCtx)
	defer browserCancel()

	var result struct {
		Username    string `json:"username"`
		IsLive      bool   `json:"isLive"`
		URL         string `json:"url"`
		Timestamp   string `json:"timestamp"`
		Indicators  struct {
			LiveIcon     bool `json:"liveIcon"`
			LiveBadge    bool `json:"liveBadge"`
			LiveBorder   bool `json:"liveBorder"`
			LiveLink     bool `json:"liveLink"`
			LiveIndicator bool `json:"liveIndicator"`
		} `json:"indicators"`
	}

	result.Username = username
	result.Timestamp = time.Now().UTC().Format(time.RFC3339)

	url := fmt.Sprintf("https://www.tiktok.com/@%s", username)

	err := chromedp.Run(browserCtx,
		// Navigate to page
		chromedp.Navigate(url),
		chromedp.WaitReady("body", chromedp.ByQuery),
		chromedp.Sleep(2*time.Second),

		// Close cookie banner
		chromedp.ActionFunc(func(ctx context.Context) error {
			selectors := []string{
				`button:has-text("Verstanden")`,
				`[data-e2e="cookie-banner-accept"]`,
				`button:has-text("Accept")`,
				`button:has-text("Akzeptieren")`,
				`button:has-text("Alle akzeptieren")`,
				`button:has-text("Allow all")`,
				`button:has-text("Accept all")`,
			}

			for _, selector := range selectors {
				var found bool
				err := chromedp.Run(ctx,
					chromedp.Click(selector, chromedp.ByQuery, chromedp.Optional),
				)
				if err == nil {
					found = true
				}
				if found {
					chromedp.Run(ctx, chromedp.Sleep(1*time.Second))
					break
				}
			}
			return nil
		}),

		// Wait for full load
		chromedp.Sleep(3*time.Second),
		chromedp.ActionFunc(func(ctx context.Context) error {
			_ = chromedp.Run(ctx, chromedp.WaitReady("body", chromedp.ByQuery, chromedp.Timeout(5*time.Second)))
			return nil
		}),
		chromedp.Sleep(2*time.Second),

		// Get current URL
		chromedp.Location(&result.URL),

		// Check 1: data-e2e="live-icon"
		chromedp.ActionFunc(func(ctx context.Context) error {
			var nodes []*runtime.RemoteObject
			err := chromedp.Run(ctx, chromedp.Nodes(`[data-e2e="live-icon"]`, &nodes, chromedp.ByQuery))
			result.Indicators.LiveIcon = err == nil && len(nodes) > 0
			return nil
		}),

		// Check 2: LIVE Badge
		chromedp.ActionFunc(func(ctx context.Context) error {
			var visible bool
			err := chromedp.Run(ctx,
				chromedp.EvaluateAsDevTools(`document.evaluate('//text()[normalize-space()="LIVE"]', document, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null).snapshotLength > 0`, &visible),
			)
			result.Indicators.LiveBadge = visible && err == nil
			return nil
		}),

		// Check 3: Red border around profile image
		chromedp.ActionFunc(func(ctx context.Context) error {
			selectors := []string{
				`img[data-e2e="avatar"]`,
				`div[data-e2e="profile-avatar"] img`,
				`[class*="avatar"] img`,
			}

			for _, selector := range selectors {
				var styles map[string]string
				err := chromedp.Run(ctx,
					chromedp.EvaluateAsDevTools(fmt.Sprintf(`
						(function() {
							const el = document.querySelector('%s');
							if (!el) return null;
							const computed = window.getComputedStyle(el);
							const parent = el.parentElement;
							const parentComputed = parent ? window.getComputedStyle(parent) : null;
							return {
								borderColor: computed.borderColor,
								outlineColor: computed.outlineColor,
								boxShadow: computed.boxShadow,
								parentBorderColor: parentComputed ? parentComputed.borderColor : null
							};
						})()
					`, selector), &styles),
				)

				if err == nil && styles != nil {
					redIndicators := []string{styles["borderColor"], styles["outlineColor"], styles["parentBorderColor"]}
					for _, color := range redIndicators {
						if strings.Contains(color, "255") || strings.Contains(color, "fe2c55") || strings.Contains(color, "#fe2c") {
							result.Indicators.LiveBorder = true
							return nil
						}
					}
					if strings.Contains(styles["boxShadow"], "255") || strings.Contains(styles["boxShadow"], "254") {
						result.Indicators.LiveBorder = true
						return nil
					}
				}
			}
			return nil
		}),

		// Check 4: Live link
		chromedp.ActionFunc(func(ctx context.Context) error {
			var nodes []*runtime.RemoteObject
			err := chromedp.Run(ctx, chromedp.Nodes(`a[href*="/live"]`, &nodes, chromedp.ByQuery))
			result.Indicators.LiveLink = err == nil && len(nodes) > 0
			return nil
		}),

		// Check 5: Live indicator class
		chromedp.ActionFunc(func(ctx context.Context) error {
			var nodes []*runtime.RemoteObject
			err := chromedp.Run(ctx, chromedp.Nodes(`[class*="live-indicator"], div[class*="LiveBadge"]`, &nodes, chromedp.ByQuery))
			result.Indicators.LiveIndicator = err == nil && len(nodes) > 0
			return nil
		}),
	)

	if err != nil {
		errorResponse := map[string]interface{}{
			"error":   true,
			"message": err.Error(),
		}
		jsonData, _ := json.Marshal(errorResponse)
		fmt.Fprintln(os.Stderr, string(jsonData))
		os.Exit(1)
	}

	// Determine if live
	result.IsLive = result.Indicators.LiveIcon || result.Indicators.LiveBadge || result.Indicators.LiveBorder || result.Indicators.LiveLink || result.Indicators.LiveIndicator

	jsonData, err := json.MarshalIndent(result, "", "  ")
	if err != nil {
		log.Fatal(err)
	}

	fmt.Println(string(jsonData))

	if result.IsLive {
		os.Exit(0)
	} else {
		os.Exit(1)
	}
}
