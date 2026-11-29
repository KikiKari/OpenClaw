// abstraction-provenance: {"artifact_sha256": "4b38d3624a9e727e6b51b6dce9c1ba98a6b52f35b5949b90273caeb52c9c9500", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "go"}
// check-plugin-sdk-exports.mjs — portiert nach go
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bufio"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

// pluginSdkSubpaths simulates the imported pluginSdkSubpaths array
var pluginSdkSubpaths = []string{
	"context-engine",
	"diagnostic",
	"plugin-config",
	"runtime-delegate",
}

func main() {
	// Get the directory of this script
	ex, err := os.Executable()
	if err != nil {
		panic(err)
	}
	scriptDir := filepath.Dir(ex)
	distDir := filepath.Join(scriptDir, "..", "dist", "plugin-sdk")
	distFile := filepath.Join(distDir, "index.js")

	// Check if dist file exists
	if _, err := os.Stat(distFile); os.IsNotExist(err) {
		fmt.Fprintln(os.Stderr, "ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first.")
		os.Exit(1)
	}

	// Read the dist file content
	contentBytes, err := os.ReadFile(distFile)
	if err != nil {
		fmt.Fprintf(os.Stderr, "ERROR: Could not read %s\n", distFile)
		os.Exit(1)
	}
	content := string(contentBytes)

	// Extract the final export statement using regex
	exportRegex := regexp.MustCompile(`export\s*\{([^}]+)\}\s*;?\s*$`)
	exportMatch := exportRegex.FindStringSubmatch(content)
	if len(exportMatch) == 0 {
		fmt.Fprintln(os.Stderr, "ERROR: Could not find export statement in dist/plugin-sdk/index.js")
		os.Exit(1)
	}

	// Parse exported names
	exportedNames := strings.Split(exportMatch[1], ",")
	exportSet := make(map[string]bool)
	for _, name := range exportedNames {
		trimmed := strings.TrimSpace(name)
		// Handle `foo as bar` aliases — the exported name is the `bar` part
		parts := strings.Split(trimmed, " as ")
		finalName := strings.TrimSpace(parts[len(parts)-1])
		if finalName != "" {
			exportSet[finalName] = true
		}
	}

	requiredRuntimeShimEntries := []string{"compat.js", "root-alias.cjs"}

	// Required exports that must be present
	requiredExports := []string{
		"emptyPluginConfigSchema",
		"onDiagnosticEvent",
		"registerContextEngine",
		"delegateCompactionToRuntime",
	}

	missing := 0
	// Check for missing required exports
	for _, name := range requiredExports {
		if !exportSet[name] {
			fmt.Printf("MISSING EXPORT: %s\n", name)
			missing++
		}
	}

	// Check for missing subpath files (.js and .d.ts)
	for _, entry := range pluginSdkSubpaths {
		jsPath := filepath.Join(distDir, entry+".js")
		dtsPath := filepath.Join(distDir, entry+".d.ts")
		
		if _, err := os.Stat(jsPath); os.IsNotExist(err) {
			fmt.Printf("MISSING SUBPATH JS: dist/plugin-sdk/%s.js\n", entry)
			missing++
		}
		if _, err := os.Stat(dtsPath); os.IsNotExist(err) {
			fmt.Printf("MISSING SUBPATH DTS: dist/plugin-sdk/%s.d.ts\n", entry)
			missing++
		}
	}

	// Check for missing runtime shim files
	for _, entry := range requiredRuntimeShimEntries {
		shimPath := filepath.Join(distDir, entry)
		if _, err := os.Stat(shimPath); os.IsNotExist(err) {
			fmt.Printf("MISSING RUNTIME SHIM: dist/plugin-sdk/%s\n", entry)
			missing++
		}
	}

	// If any missing items found, exit with error
	if missing > 0 {
		fmt.Printf("\nERROR: %d required plugin-sdk artifact(s) missing (named exports or subpath files).\n", missing)
		fmt.Println("This will break published plugin-sdk artifacts.")
		fmt.Println("Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild.")
		os.Exit(1)
	}

	fmt.Printf("OK: All %d required plugin-sdk exports verified.\n", len(requiredExports))
}
