// abstraction-provenance: {"artifact_sha256": "6af7a5f28ec395f3e495f9b34be1e99b03cfa08187abcdfa86ed0a2e8fcc9aca", "source_sha256": "38476e9a299fa7e2f81820028a4b70ddb0e2fc16410a97cd30c4d688dca56843", "target_language": "go"}
// claude-cli.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway2:tools/claude-cli.js
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

// claude-cli.go - Command-line interface for Claude AI agent
// 
// Usage:
//   go run claude-cli.go "Your question here"
//   echo "Your question" | go run claude-cli.go
//   go run claude-cli.go --file prompt.txt
// 
// Environment:
//   ANTHROPIC_API_KEY - Required API key
//   CLAUDE_MODEL      - Optional model (default: claude-haiku-4-5)

package main

import (
	"bufio"
	"bytes"
	"context"
	"fmt"
	"io"
	"os"
	"strings"

	"github.com/anthropics/anthropic-sdk-go/anthropic"
)

func main() {
	model := os.Getenv("CLAUDE_MODEL")
	if model == "" {
		model = "claude-haiku-4-5"
	}

	// Check API key
	apiKey := os.Getenv("ANTHROPIC_API_KEY")
	if apiKey == "" {
		fmt.Fprintln(os.Stderr, "Error: ANTHROPIC_API_KEY environment variable is required")
		os.Exit(1)
	}

	client := anthropic.NewClient(apiKey)

	// Parse arguments
	var prompt string
	args := os.Args[1:]

	if contains(args, "--file") || contains(args, "-f") {
		var filePath string
		for i, arg := range args {
			if arg == "--file" || arg == "-f" {
				if i+1 < len(args) {
					filePath = args[i+1]
					break
				} else {
					fmt.Fprintln(os.Stderr, "Error: No file specified")
					os.Exit(1)
				}
			}
		}
		if filePath == "" {
			fmt.Fprintln(os.Stderr, "Error: No file specified")
			os.Exit(1)
		}
		content, err := os.ReadFile(filePath)
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error reading file: %v\n", err)
			os.Exit(1)
		}
		prompt = string(content)
	} else if len(args) > 0 {
		prompt = strings.Join(args, " ")
	} else if !isatty() {
		// Read from stdin
		var buf bytes.Buffer
		scanner := bufio.NewScanner(os.Stdin)
		for scanner.Scan() {
			buf.WriteString(scanner.Text())
			buf.WriteString("\n")
		}
		if err := scanner.Err(); err != nil {
			fmt.Fprintf(os.Stderr, "Error reading from stdin: %v\n", err)
			os.Exit(1)
		}
		prompt = buf.String()
	}

	if strings.TrimSpace(prompt) == "" {
		fmt.Fprintln(os.Stderr, "Error: No prompt provided")
		fmt.Fprintln(os.Stderr, `Usage: claude-cli "your question"`)
		os.Exit(1)
	}

	// Create message
	message := anthropic.Message{
		Model:     model,
		MaxTokens: 4096,
		Messages: []anthropic.MessagePart{
			{
				Role:    "user",
				Content: prompt,
			},
		},
	}

	response, err := client.CreateMessage(context.Background(), &message)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		os.Exit(1)
	}

	// Extract and print response text
	var texts []string
	for _, block := range response.Content {
		if block.Type == "text" {
			texts = append(texts, block.Text)
		}
	}
	
	fmt.Println(strings.Join(texts, "\n"))
}

func contains(slice []string, item string) bool {
	for _, s := range slice {
		if s == item {
			return true
		}
	}
	return false
}

func isatty() bool {
	fi, err := os.Stdin.Stat()
	if err != nil {
		return false
	}
	return fi.Mode()&os.ModeCharDevice != 0
}
