// abstraction-provenance: {"artifact_sha256": "c54903a6b72ee0215adf4ec1d7067eb48c6f60eb1b308ca458d2dfc1137a74b4", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "go"}
// check-plugin-extension-import-boundary.mjs — portiert nach go
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
)

const (
	BUNDLED_PLUGIN_PATH_PREFIX = "src/plugins/"
	repoRoot                   = "."
	baselinePath               = "test/fixtures/plugin-extension-import-boundary-inventory.json"
)

var (
	cachedInventory     []InventoryEntry
	cachedExpected      []InventoryEntry
	hasCachedInventory  = false
	hasCachedExpected   = false
	scanRoots           = []string{"src/plugins"}

	bundledWebSearchProviders = map[string]bool{
		"brave":     true,
		"firecrawl": true,
		"gemini":    true,
		"grok":      true,
		"kimi":      true,
		"perplexity": true,
	}

	bundledWebSearchPluginIds = map[string]bool{
		"brave":      true,
		"firecrawl":  true,
		"google":     true,
		"moonshot":   true,
		"perplexity": true,
		"xai":        true,
	}
)

type InventoryEntry struct {
	File         string `json:"file"`
	Line         int    `json:"line"`
	Kind         string `json:"kind"`
	Specifier    string `json:"specifier"`
	ResolvedPath string `json:"resolvedPath"`
	Reason       string `json:"reason"`
}

func normalizeRepoPath(root, filePath string) string {
	rel, err := filepath.Rel(root, filePath)
	if err != nil {
		return filePath
	}
	return rel
}

func resolveRepoSpecifier(root, specifier, filePath string) string {
	if strings.HasPrefix(specifier, BUNDLED_PLUGIN_PATH_PREFIX) {
		return specifier
	}
	
	specifierPath := specifier
	if strings.HasPrefix(specifier, "./") || strings.HasPrefix(specifier, "../") {
		dir := filepath.Dir(filePath)
		specifierPath = filepath.Join(dir, specifier)
	}
	
	specifierPath, err := filepath.Rel(root, specifierPath)
	if err != nil {
		return ""
	}
	
	return specifierPath
}

func compareEntries(left, right InventoryEntry) bool {
	if left.File != right.File {
		return left.File < right.File
	}
	if left.Line != right.Line {
		return left.Line < right.Line
	}
	if left.Kind != right.Kind {
		return left.Kind < right.Kind
	}
	if left.Specifier != right.Specifier {
		return left.Specifier < right.Specifier
	}
	return left.Reason < right.Reason
}

func classifyResolvedExtensionReason(kind, resolvedPath string) string {
	var verb string
	switch kind {
	case "export":
		verb = "re-exports"
	case "dynamic-import":
		verb = "dynamically imports"
	default:
		verb = "imports"
	}
	
	if matched, _ := regexp.MatchString(`^extensions/[^/]+/src/`, resolvedPath); matched {
		return fmt.Sprintf("%s extension implementation from src/plugins", verb)
	}
	
	if matched, _ := regexp.MatchString(`^extensions/[^/]+/index\.[^/]+$`, resolvedPath); matched {
		return fmt.Sprintf("%s extension entrypoint from src/plugins", verb)
	}
	
	return fmt.Sprintf("%s extension-owned file from src/plugins", verb)
}

func pushEntry(entries *[]InventoryEntry, entry InventoryEntry) {
	*entries = append(*entries, entry)
}

func visitModuleSpecifiers(filePath string, visitor func(kind, specifier string, line int)) error {
	file, err := os.Open(filePath)
	if err != nil {
		return err
	}
	defer file.Close()
	
	scanner := bufio.NewScanner(file)
	lineNumber := 0
	
	for scanner.Scan() {
		lineNumber++
		line := scanner.Text()
		
		// Simple regex matching for import statements
		importRegex := regexp.MustCompile(`(import\s+|from\s+|require\(\s*)["'](.*?src/plugins/[^"']*)["']`)
		matches := importRegex.FindAllStringSubmatch(line, -1)
		
		for _, match := range matches {
			kind := "import"
			if strings.Contains(match[1], "from") {
				kind = "import"
			} else if strings.Contains(match[1], "require") {
				kind = "dynamic-import"
			}
			visitor(kind, match[2], lineNumber)
		}
	}
	
	return scanner.Err()
}

func scanImportBoundaryViolations(filePath string) ([]InventoryEntry, error) {
	entries := []InventoryEntry{}
	relativeFile := normalizeRepoPath(repoRoot, filePath)
	
	err := visitModuleSpecifiers(filePath, func(kind, specifier string, line int) {
		resolvedPath := resolveRepoSpecifier(repoRoot, specifier, filePath)
		if resolvedPath == "" || !strings.HasPrefix(resolvedPath, BUNDLED_PLUGIN_PATH_PREFIX) {
			return
		}
		
		pushEntry(&entries, InventoryEntry{
			File:         relativeFile,
			Line:         line,
			Kind:         kind,
			Specifier:    specifier,
			ResolvedPath: resolvedPath,
			Reason:       classifyResolvedExtensionReason(kind, resolvedPath),
		})
	})
	
	if err != nil {
		return nil, err
	}
	
	return entries, nil
}

func scanWebSearchRegistrySmells(filePath string) ([]InventoryEntry, error) {
	relativeFile := normalizeRepoPath(repoRoot, filePath)
	if relativeFile != "src/plugins/web-search-providers.ts" {
		return []InventoryEntry{}, nil
	}
	
	entries := []InventoryEntry{}
	file, err := os.Open(filePath)
	if err != nil {
		return nil, err
	}
	defer file.Close()
	
	scanner := bufio.NewScanner(file)
	lineNumber := 0
	
	for scanner.Scan() {
		lineNumber++
		line := scanner.Text()
		
		if strings.Contains(line, "web-search-plugin-factory.js") {
			pushEntry(&entries, InventoryEntry{
				File:         relativeFile,
				Line:         lineNumber,
				Kind:         "registry-smell",
				Specifier:    "../agents/tools/web-search-plugin-factory.js",
				ResolvedPath: "src/agents/tools/web-search-plugin-factory.js",
				Reason:       "imports core-owned web search provider factory into plugin registry",
			})
		}
		
		pluginRegex := regexp.MustCompile(`pluginId:\s*"([^"]+)"`)
		pluginMatch := pluginRegex.FindStringSubmatch(line)
		if len(pluginMatch) > 1 {
			if _, exists := bundledWebSearchPluginIds[pluginMatch[1]]; exists {
				pushEntry(&entries, InventoryEntry{
					File:         relativeFile,
					Line:         lineNumber,
					Kind:         "registry-smell",
					Specifier:    pluginMatch[1],
					ResolvedPath: relativeFile,
					Reason:       "hardcodes bundled web search plugin ownership in core registry",
				})
			}
		}
		
		providerRegex := regexp.MustCompile(`id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"`)
		providerMatch := providerRegex.FindStringSubmatch(line)
		if len(providerMatch) > 1 {
			if _, exists := bundledWebSearchProviders[providerMatch[1]]; exists {
				pushEntry(&entries, InventoryEntry{
					File:         relativeFile,
					Line:         lineNumber,
					Kind:         "registry-smell",
					Specifier:    providerMatch[1],
					ResolvedPath: relativeFile,
					Reason:       "hardcodes bundled web search provider metadata in core registry",
				})
			}
		}
	}
	
	return entries, scanner.Err()
}

func shouldSkipFile(filePath string) bool {
	relativeFile := normalizeRepoPath(repoRoot, filePath)
	
	if relativeFile == "src/plugins/bundled-web-search-registry.ts" {
		return true
	}
	
	if strings.HasPrefix(relativeFile, "src/plugins/contracts/") {
		return true
	}
	
	matched, _ := regexp.MatchString(`^src/plugins/runtime/runtime-[^/]+-contract\.[cm]?[jt]s$`, relativeFile)
	return matched
}

func collectTypeScriptFilesFromRoots(roots []string) ([]string, error) {
	var files []string
	
	for _, root := range roots {
		err := filepath.Walk(root, func(path string, info os.FileInfo, err error) error {
			if err != nil {
				return err
			}
			
			if !info.IsDir() && (strings.HasSuffix(path, ".ts") || strings.HasSuffix(path, ".tsx")) {
				files = append(files, path)
			}
			
			return nil
		})
		
		if err != nil {
			return nil, err
		}
	}
	
	sort.Strings(files)
	return files, nil
}

func collectPluginExtensionImportBoundaryInventory() ([]InventoryEntry, error) {
	if hasCachedInventory {
		return cachedInventory, nil
	}
	
	files, err := collectTypeScriptFilesFromRoots(scanRoots)
	if err != nil {
		return nil, err
	}
	
	var filteredFiles []string
	for _, filePath := range files {
		if !shouldSkipFile(filePath) {
			filteredFiles = append(filteredFiles, filePath)
		}
	}
	
	sort.Slice(filteredFiles, func(i, j int) bool {
		return normalizeRepoPath(repoRoot, filteredFiles[i]) < normalizeRepoPath(repoRoot, filteredFiles[j])
	})
	
	var allEntries []InventoryEntry
	
	for _, filePath := range filteredFiles {
		violationEntries, err := scanImportBoundaryViolations(filePath)
		if err != nil {
			return nil, err
		}
		
		smellEntries, err := scanWebSearchRegistrySmells(filePath)
		if err != nil {
			return nil, err
		}
		
		allEntries = append(allEntries, violationEntries...)
		allEntries = append(allEntries, smellEntries...)
	}
	
	sort.Slice(allEntries, func(i, j int) bool {
		return compareEntries(allEntries[i], allEntries[j])
	})
	
	cachedInventory = allEntries
	hasCachedInventory = true
	
	return allEntries, nil
}

func readExpectedInventory() ([]InventoryEntry, error) {
	if hasCachedExpected {
		return cachedExpected, nil
	}
	
	file, err := os.Open(baselinePath)
	if err != nil {
		return nil, err
	}
	defer file.Close()
	
	bytes, err := io.ReadAll(file)
	if err != nil {
		return nil, err
	}
	
	var entries []InventoryEntry
	err = json.Unmarshal(bytes, &entries)
	if err != nil {
		return nil, err
	}
	
	cachedExpected = entries
	hasCachedExpected = true
	
	return entries, nil
}

func diffInventoryEntries(expected, actual []InventoryEntry, compareFunc func(InventoryEntry, InventoryEntry) bool) (added, removed []InventoryEntry) {
	expectedMap := make(map[string]InventoryEntry)
	actualMap := make(map[string]InventoryEntry)
	
	for _, entry := range expected {
		key := fmt.Sprintf("%s:%d:%s:%s", entry.File, entry.Line, entry.Kind, entry.Specifier)
		expectedMap[key] = entry
	}
	
	for _, entry := range actual {
		key := fmt.Sprintf("%s:%d:%s:%s", entry.File, entry.Line, entry.Kind, entry.Specifier)
		actualMap[key] = entry
	}
	
	for key, entry := range actualMap {
		if _, exists := expectedMap[key]; !exists {
			added = append(added, entry)
		}
	}
	
	for key, entry := range expectedMap {
		if _, exists := actualMap[key]; !exists {
			removed = append(removed, entry)
		}
	}
	
	return added, removed
}

func formatInventoryHuman(inventory []InventoryEntry) string {
	if len(inventory) == 0 {
		return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found."
	}
	
	lines := []string{
		"Rule: src/plugins/** must not import bundled plugin files",
		"Plugin extension import boundary inventory:",
	}
	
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

func formatEntry(entry InventoryEntry) string {
	return fmt.Sprintf("%s:%d [%s] %s (%s -> %s)", entry.File, entry.Line, entry.Kind, entry.Reason, entry.Specifier, entry.ResolvedPath)
}

func runBaselineInventoryCheck(collectActual func() ([]InventoryEntry, error), readExpected func() ([]InventoryEntry, error)) (int, error) {
	actual, err := collectActual()
	if err != nil {
		return 1, err
	}
	
	expected, err := readExpected()
	if err != nil {
		return 1, err
	}
	
	added, removed := diffInventoryEntries(expected, actual, compareEntries)
	
	if len(added) == 0 && len(removed) == 0 {
		fmt.Println("No plugin import boundary violations found.")
		return 0, nil
	}
	
	if len(added) > 0 {
		fmt.Println("New plugin import boundary violations detected:")
		for _, entry := range added {
			fmt.Printf("  %s\n", formatEntry(entry))
		}
	}
	
	if len(removed) > 0 {
		fmt.Println("Fixed plugin import boundary violations:")
		for _, entry := range removed {
			fmt.Printf("  %s\n", formatEntry(entry))
		}
	}
	
	return 1, nil
}

func main() {
	exitCode, err := runBaselineInventoryCheck(collectPluginExtensionImportBoundaryInventory, readExpectedInventory)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error: %v\n", err)
		os.Exit(1)
	}
	
	if exitCode != 0 {
		os.Exit(exitCode)
	}
}
