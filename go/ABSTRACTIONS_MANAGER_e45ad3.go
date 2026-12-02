// abstraction-provenance: {"artifact_sha256": "2f4d6a28f5cba8594e9f509ea3a85b85e6b4f3049331fe6650a84997c8547d50", "source_sha256": "e45ad3f76644881e552858a435e133f2d7b303ae118b2ff872c4de7845436b6c", "target_language": "go"}
// ABSTRACTIONS_MANAGER.py — portiert nach go
// Quelle: python, OpenClaw@gateway2:ABSTRACTIONS_MANAGER.py
// Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

/* Kompatibilitaetseinstieg fuer den kanonischen Abstractions Manager. */

package main

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"os/exec"
)

const KANONISCHER_MANAGER = "/home/openclaw/.openclaw/workspace/abstractions/ABSTRACTIONS_MANAGER.py"

func main() {
	// Pruefe ob die Datei existiert
	if _, err := os.Stat(KANONISCHER_MANAGER); os.IsNotExist(err) {
		fmt.Fprintf(os.Stderr, "Kanonischer Abstractions Manager fehlt: %s\n", KANONISCHER_MANAGER)
		os.Exit(1)
	}

	// Fuehre das Python-Skript aus
	cmd := exec.Command("python3", KANONISCHER_MANAGER)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	cmd.Stdin = os.Stdin

	if err := cmd.Run(); err != nil {
		if exitError, ok := err.(*exec.ExitError); ok {
			os.Exit(exitError.ExitCode())
		} else {
			fmt.Fprintf(os.Stderr, "Fehler beim Ausfuehren des Skripts: %v\n", err)
			os.Exit(1)
		}
	}
}
