// abstraction-provenance: {"artifact_sha256": "2ee30eed698c56a9df1c6b8106dcf8814fe5ed9e5504a4aa5f18dc94c6ab2c7c", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "go"}
// check-plugin-sdk-subpath-exports.mjs — portiert nach go
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"

	"github.com/golang/mock/gomock"
)

// Violation represents a violation of the plugin-sdk export rules
type Violation struct {
	File       string   `json:"file"`
	Line       int      `json:"line"`
	Kind       string   `json:"kind"`
	Specifier  string   `json:"specifier"`
	Subpath    string   `json:"subpath"`
	MissingFrom []string `json:"missingFrom"`
}

// compareEntries compares two violations for sorting
func compareEntries(left, right Violation) bool {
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
	return left.Subpath < right.Subpath
}

// readPackageExports reads the package.json and extracts plugin-sdk exports
func readPackageExports(repoRoot string) (map[string]bool, error) {
	packageJSONPath := filepath.Join(repoRoot, "package.json")
	data, err := os.ReadFile(packageJSONPath)
	if err != nil {
		return nil, fmt.Errorf("failed to read package.json: %v", err)
	}

	var packageJSON map[string]interface{}
	if err := json.Unmarshal(data, &packageJSON); err != nil {
		return nil, fmt.Errorf("failed to parse package.json: %v", err)
	}

	exports := make(map[string]bool)
	if exp, ok := packageJSON["exports"].(map[string]interface{}); ok {
		for key := range exp {
			if strings.HasPrefix(key, "./plugin-sdk/") {
				subpath := strings.TrimPrefix(key, "./plugin-sdk/")
				if subpath != "" {
					exports[subpath] = true
				}
			}
		}
	}

	return exports, nil
}

// readEntrypoints reads the plugin-sdk-entrypoints.json file
func readEntrypoints(repoRoot string) (map[string]bool, error) {
	entrypointsPath := filepath.Join(repoRoot, "scripts/lib/plugin-sdk-entrypoints.json")
	data, err := os.ReadFile(entrypointsPath)
	if err != nil {
		return nil, fmt.Errorf("failed to read plugin-sdk-entrypoints.json: %v", err)
	}

	var entrypoints []string
	if err := json.Unmarshal(data, &entrypoints); err != nil {
		return nil, fmt.Errorf("failed to parse plugin-sdk-entrypoints.json: %v", err)
	}

	result := make(map[string]bool)
	for _, entry := range entrypoints {
		if entry != "index" {
			result[entry] = true
		}
	}

	return result, nil
}

// parsePluginSdkSubpath extracts the subpath from a plugin-sdk import specifier
func parsePluginSdkSubpath(specifier string) string {
	if !strings.HasPrefix(specifier, "openclaw/plugin-sdk/") {
		return ""
	}
	subpath := strings.TrimPrefix(specifier, "openclaw/plugin-sdk/")
	return subpath
}

// normalizeRepoPath normalizes a file path relative to the repository root
func normalizeRepoPath(repoRoot, filePath string) string {
	relPath, err := filepath.Rel(repoRoot, filePath)
	if err != nil {
		return filePath
	}
	return relPath
}

// collectViolations scans TypeScript files and collects violations
func collectViolations(repoRoot string, scanRoots []string) ([]Violation, error) {
	entrypoints, err := readEntrypoints(repoRoot)
	if err != nil {
		return nil, err
	}

	exports, err := readPackageExports(repoRoot)
	if err != nil {
		return nil, err
	}

	// Collect all TypeScript files
	var files []string
	for _, root := range scanRoots {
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
			return nil, fmt.Errorf("failed to walk directory %s: %v", root, err)
		}
	}

	// Sort files by normalized path
	sort.Slice(files, func(i, j int) bool {
		return normalizeRepoPath(repoRoot, files[i]) < normalizeRepoPath(repoRoot, files[j])
	})

	var violations []Violation

	// Process each file
	for _, filePath := range files {
		sourceText, err := os.ReadFile(filePath)
		if err != nil {
			return nil, fmt.Errorf("failed to read file %s: %v", filePath, err)
		}

		// In Go, we would need a TypeScript parser library like github.com/go-toolsmith/strparse
		// or implement our own simple parsing logic for demonstration purposes.
		// For now, let's assume we have a function that can extract module specifiers.
		specifiers := extractModuleSpecifiers(string(sourceText))

		for _, specifier := range specifiers {
			subpath := parsePluginSdkSubpath(specifier.Value)
			if subpath == "" {
				continue
			}

			var missingFrom []string
			if !entrypoints[subpath] {
				missingFrom = append(missingFrom, "scripts/lib/plugin-sdk-entrypoints.json")
			}
			if !exports[subpath] {
				missingFrom = append(missingFrom, "package.json exports")
			}
			if len(missingFrom) == 0 {
				continue
			}

			violations = append(violations, Violation{
				File:        normalizeRepoPath(repoRoot, filePath),
				Line:        specifier.Line,
				Kind:        specifier.Kind,
				Specifier:   specifier.Value,
				Subpath:     subpath,
				MissingFrom: missingFrom,
			})
		}
	}

	// Sort violations
	sort.Slice(violations, func(i, j int) bool {
		return compareEntries(violations[i], violations[j])
	})

	return violations, nil
}

// Simple specifier structure for demonstration
type Specifier struct {
	Value string
	Line  int
	Kind  string
}

// extractModuleSpecifiers is a placeholder for actual TypeScript parsing logic
// This would need to be implemented with a proper TypeScript AST parser
func extractModuleSpecifiers(sourceText string) []Specifier {
	// This is a simplified implementation that just finds import statements
	// A real implementation would use a TypeScript parser
	var specifiers []Specifier
	
	lines := strings.Split(sourceText, "\n")
	for i, line := range lines {
		// Find import statements
		if strings.Contains(line, "from \"openclaw/plugin-sdk/") {
			start := strings.Index(line, "\"openclaw/plugin-sdk/")
			if start >= 0 {
				end := strings.Index(line[start:], "\"")
				if end > 0 {
					specifier := line[start+1 : start+end]
					if strings.HasPrefix(specifier, "openclaw/plugin-sdk/") {
						specifiers = append(specifiers, Specifier{
							Value: specifier,
							Line:  i + 1,
							Kind:  "import",
						})
					}
				}
			}
		}
		// Also check require statements
		if strings.Contains(line, "require(\"openclaw/plugin-sdk/") {
			start := strings.Index(line, "\"openclaw/plugin-sdk/")
			if start >= 0 {
				end := strings.Index(line[start:], "\"")
				if end > 0 {
					specifier := line[start+1 : start+end]
					if strings.HasPrefix(specifier, "openclaw/plugin-sdk/") {
						specifiers = append(specifiers, Specifier{
							Value: specifier,
							Line:  i + 1,
							Kind:  "require",
						})
					}
				}
			}
		}
	}
	
	return specifiers
}

func main() {
	// Get the directory of this script
	scriptPath, err := os.Executable()
	if err != nil {
		fmt.Fprintf(os.Stderr, "Failed to get executable path: %v\n", err)
		os.Exit(1)
	}
	
	scriptDir := filepath.Dir(scriptPath)
	repoRoot := filepath.Dir(scriptDir)
	
	scanRoots := []string{
		filepath.Join(repoRoot, "src"),
		filepath.Join(repoRoot, "extensions"),
		filepath.Join(repoRoot, "scripts"),
		filepath.Join(repoRoot, "test"),
	}

	violations, err := collectViolations(repoRoot, scanRoots)
	if err != nil {
		fmt.Fprintf(os.Stderr, "Error collecting violations: %v\n", err)
		os.Exit(1)
	}

	if len(violations) == 0 {
		fmt.Println("OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.")
		return
	}

	fmt.Println("Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.")
	for _, violation := range violations {
		fmt.Printf("- %s:%d [%s] %s missing from %s\n", 
			violation.File, 
			violation.Line, 
			violation.Kind, 
			violation.Specifier, 
			strings.Join(violation.MissingFrom, " and "))
	}
	os.Exit(1)
}
