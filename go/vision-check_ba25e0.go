// abstraction-provenance: {"artifact_sha256": "db0bbeec86bb6663ea09240269fbc967b32de762f7cc0a652500ae074aba194d", "source_sha256": "ba25e0062f053531eb81db51a723bac0eba81b1baba5991a6851f1aeb7114dd7", "target_language": "go"}
// vision-check.html — portiert nach go
// Quelle: html, Manager: vision-check.html
// Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"os"
	"path/filepath"
)

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintf(os.Stderr, "Verwendung: %s <Ausgabedatei>\n", filepath.Base(os.Args[0]))
		os.Exit(2)
	}

	document, err := os.ReadFile("vision-check.html")
	if err != nil {
		fmt.Fprintf(os.Stderr, "vision-check.html kann nicht gelesen werden: %v\n", err)
		os.Exit(1)
	}

	if err := os.WriteFile(os.Args[1], document, 0644); err != nil {
		fmt.Fprintf(os.Stderr, "Ausgabedatei kann nicht geschrieben werden: %v\n", err)
		os.Exit(1)
	}
}
