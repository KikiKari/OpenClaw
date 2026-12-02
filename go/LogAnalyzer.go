// abstraction-provenance: {"artifact_sha256": "86a596c2d3fb9c6399f1f2d364c19fcf06ad3a7157b55237727d51efacbb9cce", "source_sha256": "ec25e54f5742292c5e08814a4c0a4fcad165fd0f2eee4607e9d5fe063f54f92f", "target_language": "go"}
// LogAnalyzer.fs — portiert nach go
// Quelle: fsharp, OpenClaw@main:examples/LogAnalyzer.fs
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bufio"
	"fmt"
	"os"
	"regexp"
	"strings"
)

// OpenClaw log analyzer (Go) — parses gateway access logs from stdin
func main() {
	pattern := regexp.MustCompile(`^(\S+)\s+(INFO|WARN|ERROR)\s+(\S+)\s+(.+)$`)
	
	counts := make(map[string]int)
	for _, level := range []string{"INFO", "WARN", "ERROR"} {
		counts[level] = 0
	}
	
	scanner := bufio.NewScanner(os.Stdin)
	for scanner.Scan() {
		line := scanner.Text()
		matches := pattern.FindStringSubmatch(line)
		if matches != nil {
			level := matches[2]
			counts[level]++
			if level == "ERROR" {
				fmt.Printf("⚠ %s [%s] %s\n", matches[1], matches[3], matches[4])
			}
		}
	}
	
	fmt.Println("\n--- Summary ---")
	for _, level := range []string{"ERROR", "INFO", "WARN"} {
		fmt.Printf("%s: %d\n", level, counts[level])
	}
}
