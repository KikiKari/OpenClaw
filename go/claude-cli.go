// abstraction-provenance: {"artifact_sha256": "a2f26d87e8090b171e9fd25db5fe66fcac2e513ddca2e58d89952936df87f300", "source_sha256": "a14498ce13cd2173723c59f53c62b8fee2daa9a666a53d60c43897e117dd9cf8", "target_language": "go"}
// claude-cli.js — portiert nach go
// Quelle: javascript, OpenClaw@gateway1:network/claude-cli.js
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
//   CLAUDE_MODEL      - Optional model (default: claude-fable-5)

package main

import (
	"bufio"
	"bytes"
	"context"
	"fmt"
	"io"
	"log"
	"os"
	"strings"

	"github.com/anthropics/anthropic-sdk-go/anthropic"
)

var MODEL = func() string {
	if model := os.Getenv("CLAUDE_MODEL"); model != "" {
		return model
	}
	return "claude-fable-5"
}()

func main() {
	// Check API key
	apiKey := os.Getenv("ANTHROPIC_API_KEY")
	if apiKey == "" {
		log.Fatal("Error: ANTHROPIC_API_KEY environment variable is required")
	}

	client := anthropic.NewClient(anthropic.WithAPIKey(apiKey))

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
					log.Fatal("Error: No file specified")
				}
			}
		}
		if filePath == "" {
			log.Fatal("Error: No file specified")
		}
		content, err := os.ReadFile(filePath)
		if err != nil {
			log.Fatalf("Error reading file: %v", err)
		}
		prompt = string(content)
	} else if len(args) > 0 {
		prompt = strings.Join(args, " ")
	} else if !isatty() {
		// Read from stdin
		reader := bufio.NewReader(os.Stdin)
		var buf bytes.Buffer
		_, err := io.Copy(&buf, reader)
		if err != nil {
			log.Fatalf("Error reading from stdin: %v", err)
		}
		prompt = buf.String()
	}

	if strings.TrimSpace(prompt) == "" {
		log.Fatal("Error: No prompt provided\nUsage: claude-cli \"your question\"")
	}

	// Create message request
	request := &anthropic.MessageRequest{
		Model:     MODEL,
		MaxTokens: 4096,
		Messages: []anthropic.Message{
			{
				Role:    "user",
				Content: prompt,
			},
		},
	}

	response, err := client.Messages.Create(context.Background(), request)
	if err != nil {
		log.Fatalf("Error: %v", err)
	}

	// Extract and print response text
	var texts []string
	for _, content := range response.Content {
		if content.Type == "text" {
			texts = append(texts, content.Text)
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
		return true
	}
	return (fi.Mode() & os.ModeCharDevice) != 0
}
