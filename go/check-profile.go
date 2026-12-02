// abstraction-provenance: {"artifact_sha256": "9669dbe1810c031904707304406e4520bc9e6fdf35d97c6000ab22ad1493d53b", "source_sha256": "88a5f9a4aff0e1b8e6e4e360625cee96c265ef41648fe27846945d2aea686943", "target_language": "go"}
// check-profile.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-profile.js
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
	"github.com/chromedp/cdp/runtime"
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "Usage: go run check-profile.go <username>")
		os.Exit(1)
	}
	
	username := os.Args[1]
	
	// Create context
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	
	// Create chrome instance with options
	opts := append(chromedp.DefaultExecAllocatorOptions[:],
		chromedp.Flag("headless", true),
		chromedp.UserAgent("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"),
		chromedp.WindowSize(1920, 1080),
	)
	
	allocCtx, allocCancel := chromedp.NewExecAllocator(ctx, opts...)
	defer allocCancel()
	
	taskCtx, taskCancel := chromedp.NewContext(allocCtx)
	defer taskCancel()
	
	// Set timeout
	taskCtx, cancel = context.WithTimeout(taskCtx, 60*time.Second)
	defer cancel()
	
	var result Result
	result.Username = username
	result.Timestamp = time.Now().UTC().Format(time.RFC3339)
	
	err := chromedp.Run(taskCtx,
		chromedp.Navigate(fmt.Sprintf("https://www.tiktok.com/@%s", username)),
		chromedp.WaitReady("body", chromedp.ByQuery),
		chromedp.Sleep(2*time.Second),
		
		// Close cookie banner
		chromedp.ActionFunc(func(ctx context.Context) error {
			selectors := []string{
				`button:contains("Verstanden")`,
				`[data-e2e="cookie-banner-accept"]`,
				`button:contains("Accept")`,
				`button:contains("Akzeptieren")`,
				`button:contains("Alle akzeptieren")`,
				`button:contains("Allow all")`,
				`button:contains("Accept all")`,
			}
			
			for _, selector := range selectors {
				var nodes []*runtime.RemoteObject
				err := chromedp.Evaluate(fmt.Sprintf(`
					document.querySelectorAll('%s').length > 0
				`, selector), &nodes).Do(ctx)
				
				if err == nil && len(nodes) > 0 {
					chromedp.Click(selector, chromedp.ByQuery).Do(ctx)
					time.Sleep(1 * time.Second)
					break
				}
			}
			return nil
		}),
		
		chromedp.Sleep(3*time.Second),
		
		// Get current URL
		chromedp.Location(&result.URL),
		
		// Check indicators
		chromedp.ActionFunc(func(ctx context.Context) error {
			// Check 1: data-e2e="live-icon"
			var liveIconNodes []*runtime.RemoteObject
			chromedp.Evaluate(`
				document.querySelectorAll('[data-e2e="live-icon"]').length > 0
			`, &liveIconNodes).Do(ctx)
			result.Indicators.LiveIcon = len(liveIconNodes) > 0
			
			// Check 2: LIVE Badge
			var liveBadgeVisible bool
			chromedp.Evaluate(`
				(function() {
					const elements = document.querySelectorAll('*');
					for (let el of elements) {
						if (el.textContent && el.textContent.trim() === 'LIVE') {
							const style = window.getComputedStyle(el);
							return style.display !== 'none' && style.visibility !== 'hidden';
						}
					}
					return false;
				})()
			`, &liveBadgeVisible).Do(ctx)
			result.Indicators.LiveBadge = liveBadgeVisible
			
			// Check 3: Red border around profile image
			chromedp.Evaluate(`
				(function() {
					const selectors = [
						'img[data-e2e="avatar"]',
						'div[data-e2e="profile-avatar"] img',
						'[class*="avatar"] img'
					];
					
					for (let selector of selectors) {
						const img = document.querySelector(selector);
						if (img) {
							const computed = window.getComputedStyle(img);
							const parent = img.parentElement;
							const parentComputed = parent ? window.getComputedStyle(parent) : null;
							
							const redIndicators = [
								computed.borderColor,
								computed.outlineColor,
								parentComputed ? parentComputed.borderColor : null
							];
							
							for (let color of redIndicators) {
								if (color && (color.includes('255') || color.includes('fe2c55') || color.includes('#fe2c'))) {
									return true;
								}
							}
							
							if (computed.boxShadow && (computed.boxShadow.includes('255') || computed.boxShadow.includes('254'))) {
								return true;
							}
						}
					}
					return false;
				})()
			`, &result.Indicators.LiveBorder).Do(ctx)
			
			// Check 4: Live link
			var liveLinkNodes []*runtime.RemoteObject
			chromedp.Evaluate(`
				document.querySelectorAll('a[href*="/live"]').length > 0
			`, &liveLinkNodes).Do(ctx)
			result.Indicators.LiveLink = len(liveLinkNodes) > 0
			
			// Check 5: Live indicator class
			var liveIndicatorNodes []*runtime.RemoteObject
			chromedp.Evaluate(`
				document.querySelectorAll('[class*="live-indicator"], div[class*="LiveBadge"]').length > 0
			`, &liveIndicatorNodes).Do(ctx)
			result.Indicators.LiveIndicator = len(liveIndicatorNodes) > 0
			
			// Determine if live
			result.IsLive = result.Indicators.LiveIcon || 
				result.Indicators.LiveBadge || 
				result.Indicators.LiveBorder || 
				result.Indicators.LiveLink || 
				result.Indicators.LiveIndicator
				
			return nil
		}),
	)
	
	if err != nil {
		errorResult := ErrorResult{
			Error:   true,
			Message: err.Error(),
		}
		jsonData, _ := json.MarshalIndent(errorResult, "", "  ")
		fmt.Println(string(jsonData))
		os.Exit(1)
	}
	
	jsonData, _ := json.MarshalIndent(result, "", "  ")
	fmt.Println(string(jsonData))
	
	if result.IsLive {
		os.Exit(0)
	} else {
		os.Exit(1)
	}
}

type Indicators struct {
	LiveIcon      bool `json:"liveIcon"`
	LiveBadge     bool `json:"liveBadge"`
	LiveBorder    bool `json:"liveBorder"`
	LiveLink      bool `json:"liveLink"`
	LiveIndicator bool `json:"liveIndicator"`
}

type Result struct {
	Username    string     `json:"username"`
	IsLive      bool       `json:"isLive"`
	URL         string     `json:"url"`
	Timestamp   string     `json:"timestamp"`
	Indicators  Indicators `json:"indicators"`
}

type ErrorResult struct {
	Error   bool   `json:"error"`
	Message string `json:"message"`
}
