// abstraction-provenance: {"artifact_sha256": "f60a891d1f89f8c094b5d08d7738ed440a878f66429a3923876952f0f0a29bf0", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "go"}
// check-sdk-package-extension-import-boundary.mjs — portiert nach go
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

const (
	BUNDLED_PLUGIN_PATH_PREFIX = "@bundled-plugin/"
	repoRoot                   = ".."
)

var (
	scanRoots               = []string{"src/plugin-sdk", "packages"}
	cachedInventoryPromise  []map[string]interface{}
	inventoryComputed       bool
)

type Entry struct {
	File         string `json:"file"`
	Line         int    `json:"line"`
	Kind         string `json:"kind"`
	Specifier    string `json:"specifier"`
	ResolvedPath string `json:"resolvedPath"`
	Reason       string `json:"reason"`
}

func compareEntries(left, right Entry) bool {
	if left.File != right.File {
		return left.File < right.File
	}
	if left.Line != right.Line {
		return left.Line < right.Line
	}
	if left.Kind != right.Kind {
		return left.Kind < right.Kind
	}
	return left.Specifier < right.Specifier
}

func classifyResolvedExtensionReason(kind string) string {
	var verb string
	switch kind {
	case "export":
		verb = "re-exports"
	case "dynamic-import":
		verb = "dynamically imports"
	default:
		verb = "imports"
	}
	return fmt.Sprintf("%s bundled plugin file from sdk/package boundary", verb)
}

func shouldSkipFile(filePath string) bool {
	relativeFile := normalizeRepoPath(filePath)
	return strings.HasPrefix(relativeFile, "packages/plugin-sdk/dist/")
}

func shouldParseSource(source string) bool {
	return strings.Contains(source, BUNDLED_PLUGIN_PATH_PREFIX)
}

func normalizeRepoPath(filePath string) string {
	absRepoRoot, _ := filepath.Abs(repoRoot)
	absFilePath, _ := filepath.Abs(filePath)
	relPath, _ := filepath.Rel(absRepoRoot, absFilePath)
	return filepath.ToSlash(relPath)
}

func resolveRepoSpecifier(specifier, filePath string) string {
	if strings.HasPrefix(specifier, BUNDLED_PLUGIN_PATH_PREFIX) {
		return specifier
	}
	return ""
}

func toLine(content string, node interface{}) int {
	// Simplified line number extraction
	return 1
}

func visitModuleSpecifiers(content string, visitor func(kind, specifier string, node interface{})) {
	lines := strings.Split(content, "\n")
	for i, line := range lines {
		if strings.Contains(line, "import") || strings.Contains(line, "from") {
			specifier := extractSpecifier(line)
			if specifier != "" {
				kind := "import"
				if strings.Contains(line, "export") {
					kind = "export"
				}
				visitor(kind, specifier, nil) // node placeholder
			}
		}
	}
}

func extractSpecifier(line string) string {
	parts := strings.Split(line, "'")
	if len(parts) >= 2 {
		return parts[1]
	}
	parts = strings.Split(line, `"`)
	if len(parts) >= 2 {
		return parts[1]
	}
	return ""
}

func scanImportBoundaryViolations(content, filePath string) []Entry {
	var entries []Entry
	relativeFile := normalizeRepoPath(filePath)

	visitModuleSpecifiers(content, func(kind, specifier string, specifierNode interface{}) {
		resolvedPath := resolveRepoSpecifier(specifier, filePath)
		if !strings.HasPrefix(resolvedPath, BUNDLED_PLUGIN_PATH_PREFIX) {
			return
		}
		entry := Entry{
			File:         relativeFile,
			Line:         toLine(content, specifierNode),
			Kind:         kind,
			Specifier:    specifier,
			ResolvedPath: resolvedPath,
			Reason:       classifyResolvedExtensionReason(kind),
		}
		entries = append(entries, entry)
	})

	return entries
}

func collectTypeScriptFilesFromRoots(roots []string) []string {
	var files []string
	for _, root := range roots {
		err := filepath.Walk(root, func(path string, info os.FileInfo, err error) error {
			if err != nil {
				return err
			}
			if !info.IsDir() && strings.HasSuffix(info.Name(), ".ts") {
				files = append(files, path)
			}
			return nil
		})
		if err != nil {
			fmt.Fprintf(os.Stderr, "Error walking %s: %v\n", root, err)
		}
	}
	return files
}

func collectTypeScriptInventory(files []string) []Entry {
	var allEntries []Entry
	for _, filePath := range files {
		if shouldSkipFile(filePath) {
			continue
		}
		contentBytes, err := os.ReadFile(filePath)
		if err != nil {
			continue
		}
		content := string(contentBytes)
		if !shouldParseSource(content) {
			continue
		}
		entries := scanImportBoundaryViolations(content, filePath)
		allEntries = append(allEntries, entries...)
	}

	sort.Slice(allEntries, func(i, j int) bool {
		return compareEntries(allEntries[i], allEntries[j])
	})

	return allEntries
}

func collectSdkPackageExtensionImportBoundaryInventory() ([]Entry, error) {
	if inventoryComputed {
		return cachedInventoryPromise, nil
	}

	defer func() {
		inventoryComputed = true
	}()

	files := collectTypeScriptFilesFromRoots(scanRoots)
	sort.Slice(files, func(i, j int) bool {
		return normalizeRepoPath(files[i]) < normalizeRepoPath(files[j])
	})

	inventory := collectTypeScriptInventory(files)
	cachedInventoryPromise = make([]map[string]interface{}, len(inventory))
	for i, entry := range inventory {
		cachedInventoryPromise[i] = map[string]interface{}{
			"file":         entry.File,
			"line":         entry.Line,
			"kind":         entry.Kind,
			"specifier":    entry.Specifier,
			"resolvedPath": entry.ResolvedPath,
			"reason":       entry.Reason,
		}
	}

	return inventory, nil
}

func formatInventoryHuman(inventory []Entry) string {
	if len(inventory) == 0 {
		return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found."
	}

	var lines []string
	lines = append(lines, "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files")
	lines = append(lines, "SDK/package extension import boundary inventory:")
	activeFile := ""

	for _, entry := range inventory {
		if entry.File != activeFile {
			activeFile = entry.File
			lines = append(lines, activeFile)
		}
		lines = append(lines, fmt.Sprintf("  - line %d [%s] %s", entry.Line, entry.Kind, entry.Reason))
		lines = append(lines, fmt.Sprintf("    specifier: %s", entry.Specifier))
		lines = append(lines, fmt.Sprintf("    resolved: %s", entry.ResolvedPath))
	}
	return strings.Join(lines, "\n")
}

func writeLine(writer *os.File, content string) {
	fmt.Fprintln(writer, content)
}

func mainFunc(args []string, stdout, stderr *os.File) int {
	jsonOutput := false
	for _, arg := range args {
		if arg == "--json" {
			jsonOutput = true
		}
	}

	inventory, err := collectSdkPackageExtensionImportBoundaryInventory()
	if err != nil {
		writeLine(stderr, fmt.Sprintf("Error collecting inventory: %v", err))
		return 1
	}

	if jsonOutput {
		jsonData, _ := json.MarshalIndent(inventory, "", "  ")
		writeLine(stdout, string(jsonData))
	} else {
		writeLine(stdout, formatInventoryHuman(inventory))
		status := "Boundary is clean."
		if len(inventory) > 0 {
			status = "Boundary has violations."
		}
		writeLine(stdout, status)
	}

	if len(inventory) == 0 {
		return 0
	}
	return 1
}

func main() {
	os.Exit(mainFunc(os.Args[1:], os.Stdout, os.Stderr))
}
