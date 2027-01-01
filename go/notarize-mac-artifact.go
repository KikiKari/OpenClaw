// abstraction-provenance: {"artifact_sha256": "633fa5e86fd23f1ccfb471be1cf98ce62c45c9a4359005b260f6832f12c21f11", "source_sha256": "8efc75d62670dadcb8e085c754c26b48d241d96c51ae4f1c6742a4e894282492", "target_language": "go"}
// notarize-mac-artifact.sh — portiert nach go
// Quelle: shell, Manager: notarize-mac-artifact.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "Usage: notarize-mac-artifact.sh <artifact>")
		os.Exit(1)
	}

	artifact := os.Args[1]
	stapleAppPath := ""
	for i := 2; i < len(os.Args); i++ {
		if os.Args[i] == "--staple-app" && i+1 < len(os.Args) {
			stapleAppPath = os.Args[i+1]
			break
		}
	}

	if !filepath.Exists(artifact) {
		fmt.Fprintf(os.Stderr, "Error: artifact not found: %s\n", artifact)
		os.Exit(1)
	}

	cmd := exec.Command("xcrun", "notarytool", "submit", artifact)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr

	if err := cmd.Run(); err != nil {
		fmt.Fprintf(os.Stderr, "Error: notarization failed\n")
		os.Exit(1)
	}

	ext := filepath.Ext(artifact)
	switch ext {
	case ".dmg", ".pkg":
		fmt.Printf("📌 Stapling artifact: %s\n", artifact)
		stapleCmd := exec.Command("xcrun", "stapler", "staple", artifact)
		stapleCmd.Stdout = os.Stdout
		stapleCmd.Stderr = os.Stderr
		if err := stapleCmd.Run(); err != nil {
			fmt.Fprintf(os.Stderr, "Error: stapling artifact failed\n")
			os.Exit(1)
		}

		validateCmd := exec.Command("xcrun", "stapler", "validate", artifact)
		validateCmd.Stdout = os.Stdout
		validateCmd.Stderr = os.Stderr
		if err := validateCmd.Run(); err != nil {
			fmt.Fprintf(os.Stderr, "Error: validating artifact failed\n")
			os.Exit(1)
		}
	case "":
		break
	}

	if stapleAppPath != "" {
		if _, err := os.Stat(stapleAppPath); os.IsNotExist(err) {
			fmt.Fprintf(os.Stderr, "Warn: STAPLE_APP_PATH not found: %s\n", stapleAppPath)
		} else {
			fmt.Printf("📌 Stapling app: %s\n", stapleAppPath)
			stapleCmd = exec.Command("xcrun", "stapler", "staple", stapleAppPath)
			stapleCmd.Stdout = os.Stdout
			stapleCmd.Stderr = os.Stderr
			if err := stapleCmd.Run(); err != nil {
				fmt.Fprintf(os.Stderr, "Error: stapling app failed\n")
				os.Exit(1)
			}

			validateCmd = exec.Command("xcrun", "stapler", "validate", stapleAppPath)
			validateCmd.Stdout = os.Stdout
			validateCmd.Stderr = os.Stderr
			if err := validateCmd.Run(); err != nil {
				fmt.Fprintf(os.Stderr, "Error: validating app failed\n")
				os.Exit(1)
			}
		}
	}

	fmt.Println("✅ Notarization complete")
}
