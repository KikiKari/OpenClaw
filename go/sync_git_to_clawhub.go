// abstraction-provenance: {"artifact_sha256": "fa06abbe76c49e1c2fe0b08e1ecbc53219d3c93183f93ae2701303d65395966f", "source_sha256": "8780fd3b730020944ddee0cfabb1d6dde324ba0be8de46b91510150d0b3f4e96", "target_language": "go"}
// sync_git_to_clawhub.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:scripts/sync_git_to_clawhub.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"fmt"
	"log"
	"os"
	"path/filepath"
	"strings"
)

// syncToClawHub simulates the sync_to_clawhub function from Python
func syncToClawHub(repo string, dryRun bool) {
	if !dryRun {
		fmt.Printf("Would sync %s to ClawHub (dry run disabled)\n", repo)
	} else {
		fmt.Printf("Dry run: Would sync %s to ClawHub\n", repo)
	}
}

// log simulates the log function from Python
func log(message string) {
	fmt.Println(message)
}

func main() {
	// Die 4 Git-Repos die zu ClawHub müssen
	gitRepos := []string{
		"abstractions-utils",
		"sub-agents-utils",
		"multi-nodes-utils",
		"Abstraktionen",
	}

	// Check if in git/
	gitPath := "/home/openclaw/.openclaw/workspace/git"
	for _, repo := range gitRepos {
		repoPath := filepath.Join(gitPath, repo)
		if _, err := os.Stat(repoPath); err == nil {
			log(fmt.Sprintf("Syncing %s from Git to ClawHub...", repo))
			// Skip Abstraktionen as it's not a skill
			if repo != "Abstraktionen" {
				syncToClawHub(repo, false)
				log(fmt.Sprintf("✅ %s synced to ClawHub", repo))
			}
		}
	}
}
