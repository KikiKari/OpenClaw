// abstraction-provenance: {"artifact_sha256": "0cba6b0f8aeaa9414e9450f7a590075c512b599229b0c4d731e411e5d6c1877a", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "go"}
// check-web-fetch-provider-boundaries.mjs — portiert nach go
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py


package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"sort"
	"strings"
)

var (
	repoRoot          = filepath.Join(filepath.Dir(os.Args[0]), "..")
	scanExtensions    = map[string]bool{".go": true}
	ignoredDirNames   = map[string]bool{".git": true, "build": true, "dist": true, "vendor": true}
	allowedFiles      = map[string]bool{
		"src/agents/tools/web-fetch.test-harness.go": true,
		"src/config/legacy-web-fetch.go":            true,
		"src/config/zod-schema.agent-runtime.go":    true,
		"src/secrets/target-registry-data.go":        true,
	}
	suspiciousPatterns = []*regexp.Regexp{
		regexp.MustCompile(`fetchFirecrawlContent`),
		regexp.MustCompile(`firecrawl-fetch-provider\.go`),
		regexp.MustCompile(`createFirecrawlWebFetchProvider`),
		regexp.MustCompile(`providerId:\s*"firecrawl"`),
		regexp.MustCompile(`provider:\s*"firecrawl"`),
		regexp.MustCompile(`id:\s*"firecrawl"`),
	}
)

type Violation struct {
	File   string `json:"file"`
	Line   int    `json:"line"`
	Reason string `json:"reason"`
}

func collectSourceFileContents(scanRoots []string) ([]struct{ RelativeFile, Content string }, error) {
	var files []struct{ RelativeFile, Content string }

	err := filepath.Walk(repoRoot, func(path string, info os.FileInfo, err error) error {
		if err != nil {
			return err
		}
		if info.IsDir() {
			relDir, _ := filepath.Rel(repoRoot, path)
			if ignoredDirNames[filepath.Base(relDir)] {
				return filepath.SkipDir
			}
			return nil
		}
		ext := filepath.Ext(path)
		if !scanExtensions[ext] {
			return nil
		}
		content, err := os.ReadFile(path)
		if err != nil {
			return err
		}
		relFile, _ := filepath.Rel(repoRoot, path)
		files = append(files, struct{ RelativeFile, Content string }{relFile, string(content)})
		return nil
	})
	return files, err
}

func collectWebFetchProviderBoundaryViolations() ([]Violation, error) {
	var violations []Violation
	files, err := collectSourceFileContents([]string{"src"})
	if err != nil {
		return nil, err
	}
	for _, file := range files {
		if allowedFiles[file.RelativeFile] || strings.Contains(file.RelativeFile, ".test.") {
			continue
		}
		lines := strings.Split(file.Content, "\n")
		for i, line := range lines {
			if !strings.Contains(line, "firecrawl") && !strings.Contains(line, "Firecrawl") {
				continue
			}
			for _, pattern := range suspiciousPatterns {
				if pattern.MatchString(line) {
					violations = append(violations, Violation{
						File:   file.RelativeFile,
						Line:   i + 1,
						Reason: "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic",
					})
					break
				}
			}
		}
	}
	sort.Slice(violations, func(i, j int) bool {
		if violations[i].File == violations[j].File {
			return violations[i].Line < violations[j].Line
		}
		return violations[i].File < violations[j].File
	})
	return violations, nil
}

func mainFunc(argv []string, stdout, stderr *os.File) int {
	jsonOutput := false
	for _, arg := range argv {
		if arg == "--json" {
			jsonOutput = true
			break
		}
	}
	violations, err := collectWebFetchProviderBoundaryViolations()
	if err != nil {
		fmt.Fprintf(stderr, "Error: %v\n", err)
		return 1
	}
	if jsonOutput {
		encoder := json.NewEncoder(stdout)
		encoder.SetIndent("", "  ")
		if err := encoder.Encode(violations); err != nil {
			fmt.Fprintf(stderr, "JSON encoding error: %v\n", err)
			return 1
		}
	} else if len(violations) > 0 {
		writer := bufio.NewWriter(stderr)
		defer writer.Flush()
		for _, violation := range violations {
			fmt.Fprintf(writer, "%s:%d %s\n", violation.File, violation.Line, violation.Reason)
		}
	}
	if len(violations) == 0 {
		return 0
	}
	return 1
}

func main() {
	os.Exit(mainFunc(os.Args[1:], os.Stdout, os.Stderr))
}
