// abstraction-provenance: {"artifact_sha256": "400bcc4225dac698c99e1fd0df1932ed924df8a3976c73facd5f8be9a69797d2", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "go"}
// check-src-extension-import-boundary.mjs — portiert nach go
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"io"
	"os"
	"path/filepath"
	"sort"
	"strings"
)

const (
	BUNDLED_PLUGIN_PATH_PREFIX = "@bundled-plugins/"
)

var (
	repoRoot               string
	scanRoots              []string
	cachedInventoryPromise []InventoryEntry
)

type InventoryEntry struct {
	File         string `json:"file"`
	Line         int    `json:"line"`
	Kind         string `json:"kind"`
	Specifier    string `json:"specifier"`
	ResolvedPath string `json:"resolvedPath"`
	Reason       string `json:"reason"`
}

type ImportEntry struct {
	Kind         string
	Specifier    string
	SpecifierNode ast.Node
}

func init() {
	var err error
	repoRoot, err = filepath.Abs(filepath.Dir(os.Args[0]))
	if err != nil {
		panic(err)
	}
	
	for _, root := range []string{"src"} {
		scanRoots = append(scanRoots, filepath.Join(repoRoot, root))
	}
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
	return fmt.Sprintf("%s bundled plugin file from src boundary", verb)
}

func shouldSkipFile(filePath string) bool {
	relativeFile := normalizeRepoPath(repoRoot, filePath)
	return strings.HasSuffix(relativeFile, ".test.ts") ||
		strings.HasSuffix(relativeFile, ".test.tsx") ||
		strings.HasSuffix(relativeFile, ".e2e.test.ts") ||
		strings.HasSuffix(relativeFile, ".e2e.test.tsx")
}

func shouldParseSource(source string) bool {
	return strings.Contains(source, BUNDLED_PLUGIN_PATH_PREFIX)
}

func scanImportBoundaryViolations(sourceFile *ast.File, filePath string) []InventoryEntry {
	var entries []InventoryEntry
	relativeFile := normalizeRepoPath(repoRoot, filePath)

	ast.Inspect(sourceFile, func(n ast.Node) bool {
		switch x := n.(type) {
		case *ast.ImportDecl:
			spec := x.Path.Value
			spec = spec[1 : len(spec)-1] // remove quotes
			
			resolvedPath := resolveRepoSpecifier(repoRoot, spec, filePath)
			if !strings.HasPrefix(resolvedPath, BUNDLED_PLUGIN_PATH_PREFIX) {
				return true
			}
			
			entries = append(entries, InventoryEntry{
				File:         relativeFile,
				Line:         x.Pos().Line,
				Kind:         "import",
				Specifier:    spec,
				ResolvedPath: resolvedPath,
				Reason:       classifyResolvedExtensionReason("import"),
			})
		}
		return true
	})

	return entries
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
	
	return files, nil
}

func collectSrcExtensionImportBoundaryInventory() ([]InventoryEntry, error) {
	if cachedInventoryPromise != nil {
		return cachedInventoryPromise, nil
	}

	files, err := collectTypeScriptFilesFromRoots(scanRoots)
	if err != nil {
		return nil, err
	}

	// Filter files
	var filteredFiles []string
	for _, filePath := range files {
		if !shouldSkipFile(filePath) {
			filteredFiles = append(filteredFiles, filePath)
		}
	}

	// Sort files
	sort.Slice(filteredFiles, func(i, j int) bool {
		return normalizeRepoPath(repoRoot, filteredFiles[i]) < normalizeRepoPath(repoRoot, filteredFiles[j])
	})

	var allEntries []InventoryEntry
	fset := token.NewFileSet()

	for _, filePath := range filteredFiles {
		content, err := os.ReadFile(filePath)
		if err != nil {
			continue
		}

		source := string(content)
		if !shouldParseSource(source) {
			continue
		}

		astFile, err := parser.ParseFile(fset, filePath, source, parser.ParseComments)
		if err != nil {
			continue
		}

		entries := scanImportBoundaryViolations(astFile, filePath)
		allEntries = append(allEntries, entries...)
	}

	// Sort entries
	sort.Slice(allEntries, func(i, j int) bool {
		return compareEntries(allEntries[i], allEntries[j])
	})

	cachedInventoryPromise = allEntries
	return allEntries, nil
}

func formatInventoryHuman(inventory []InventoryEntry) string {
	if len(inventory) == 0 {
		return "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found."
	}

	lines := []string{
		"Rule: production src/** must not import bundled plugin files",
		"Src extension import boundary inventory:",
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

func writeLine(w io.Writer, text string) {
	fmt.Fprintln(w, text)
}

func normalizeRepoPath(repoRoot, filePath string) string {
	rel, err := filepath.Rel(repoRoot, filePath)
	if err != nil {
		return filePath
	}
	return rel
}

func resolveRepoSpecifier(repoRoot, specifier, filePath string) string {
	if strings.HasPrefix(specifier, BUNDLED_PLUGIN_PATH_PREFIX) {
		return specifier
	}
	
	if strings.HasPrefix(specifier, ".") || strings.HasPrefix(specifier, "/") {
		dir := filepath.Dir(filePath)
		resolved := filepath.Join(dir, specifier)
		rel, err := filepath.Rel(repoRoot, resolved)
		if err == nil {
			return "./" + filepath.ToSlash(rel)
		}
	}
	
	return specifier
}

func mainFunc(argv []string, stdout, stderr io.Writer) int {
	jsonFlag := false
	for _, arg := range argv {
		if arg == "--json" {
			jsonFlag = true
			break
		}
	}

	inventory, err := collectSrcExtensionImportBoundaryInventory()
	if err != nil {
		writeLine(stderr, fmt.Sprintf("Error: %v", err))
		return 1
	}

	if jsonFlag {
		data, _ := json.MarshalIndent(inventory, "", "  ")
		writeLine(stdout, string(data))
	} else {
		writeLine(stdout, formatInventoryHuman(inventory))
		if len(inventory) == 0 {
			writeLine(stdout, "Boundary is clean.")
		} else {
			writeLine(stdout, "Boundary has violations.")
		}
	}

	if len(inventory) == 0 {
		return 0
	}
	return 1
}

func main() {
	os.Exit(mainFunc(os.Args[1:], os.Stdout, os.Stderr))
}
