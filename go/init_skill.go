// abstraction-provenance: {"artifact_sha256": "d0360d7c8d73b349dd0796061aaf7e6dbf15e8a317087f9b5c4220cb87228243", "source_sha256": "bcd6b802c400a9e89319844c6c3d965855c8b0555e982eb72cd4accb7ee67e3e", "target_language": "go"}
// init_skill.py — portiert nach go
// Quelle: python, OpenClaw@gateway1:skills/skill-creator/scripts/init_skill.py
// auch in: OpenClaw@gateway2:skills/skill-creator/scripts/init_skill.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

package main

import (
	"fmt"
	"io/ioutil"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"text/template"
)

const MAX_SKILL_NAME_LENGTH = 64

var ALLOWED_RESOURCES = map[string]bool{
	"scripts":    true,
	"references": true,
	"assets":     true,
}

const SKILL_TEMPLATE = `---
name: {{.SkillName}}
description: [TODO: Complete and informative explanation of what the skill does and when to use it. Include WHEN to use this skill - specific scenarios, file types, or tasks that trigger it.]
---

# {{.SkillTitle}}

## Overview

[TODO: 1-2 sentences explaining what this skill enables]

## Structuring This Skill

[TODO: Choose the structure that best fits this skill's purpose. Common patterns:

**1. Workflow-Based** (best for sequential processes)
- Works well when there are clear step-by-step procedures
- Example: DOCX skill with "Workflow Decision Tree" -> "Reading" -> "Creating" -> "Editing"
- Structure: ## Overview -> ## Workflow Decision Tree -> ## Step 1 -> ## Step 2...

**2. Task-Based** (best for tool collections)
- Works well when the skill offers different operations/capabilities
- Example: PDF skill with "Quick Start" -> "Merge PDFs" -> "Split PDFs" -> "Extract Text"
- Structure: ## Overview -> ## Quick Start -> ## Task Category 1 -> ## Task Category 2...

**3. Reference/Guidelines** (best for standards or specifications)
- Works well for brand guidelines, coding standards, or requirements
- Example: Brand styling with "Brand Guidelines" -> "Colors" -> "Typography" -> "Features"
- Structure: ## Overview -> ## Guidelines -> ## Specifications -> ## Usage...

**4. Capabilities-Based** (best for integrated systems)
- Works well when the skill provides multiple interrelated features
- Example: Product Management with "Core Capabilities" -> numbered capability list
- Structure: ## Overview -> ## Core Capabilities -> ### 1. Feature -> ### 2. Feature...

Patterns can be mixed and matched as needed. Most skills combine patterns (e.g., start with task-based, add workflow for complex operations).

Delete this entire "Structuring This Skill" section when done - it's just guidance.]

## [TODO: Replace with the first main section based on chosen structure]

[TODO: Add content here. See examples in existing skills:
- Code samples for technical skills
- Decision trees for complex workflows
- Concrete examples with realistic user requests
- References to scripts/templates/references as needed]

## Resources (optional)

Create only the resource directories this skill actually needs. Delete this section if no resources are required.

### scripts/
Executable code (Python/Bash/etc.) that can be run directly to perform specific operations.

**Examples from other skills:**
- PDF skill: ` + "`" + `fill_fillable_fields.py` + "`" + `, ` + "`" + `extract_form_field_info.py` + "`" + ` - utilities for PDF manipulation
- DOCX skill: ` + "`" + `document.py` + "`" + `, ` + "`" + `utilities.py` + "`" + ` - Python modules for document processing

**Appropriate for:** Python scripts, shell scripts, or any executable code that performs automation, data processing, or specific operations.

**Note:** Scripts may be executed without loading into context, but can still be read by Codex for patching or environment adjustments.

### references/
Documentation and reference material intended to be loaded into context to inform Codex's process and thinking.

**Examples from other skills:**
- Product management: ` + "`" + `communication.md` + "`" + `, ` + "`" + `context_building.md` + "`" + ` - detailed workflow guides
- BigQuery: API reference documentation and query examples
- Finance: Schema documentation, company policies

**Appropriate for:** In-depth documentation, API references, database schemas, comprehensive guides, or any detailed information that Codex should reference while working.

### assets/
Files not intended to be loaded into context, but rather used within the output Codex produces.

**Examples from other skills:**
- Brand styling: PowerPoint template files (.pptx), logo files
- Frontend builder: HTML/React boilerplate project directories
- Typography: Font files (.ttf, .woff2)

**Appropriate for:** Templates, boilerplate code, document templates, images, icons, fonts, or any files meant to be copied or used in the final output.

---

**Not every skill requires all three types of resources.**
`

const EXAMPLE_SCRIPT = `#!/usr/bin/env python3
"""
Example helper script for {{.SkillName}}

This is a placeholder script that can be executed directly.
Replace with actual implementation or delete if not needed.

Example real scripts from other skills:
- pdf/scripts/fill_fillable_fields.py - Fills PDF form fields
- pdf/scripts/convert_pdf_to_images.py - Converts PDF pages to images
"""

def main():
    print("This is an example script for {{.SkillName}}")
    # TODO: Add actual script logic here
    # This could be data processing, file conversion, API calls, etc.

if __name__ == "__main__":
    main()
`

const EXAMPLE_REFERENCE = `# Reference Documentation for {{.SkillTitle}}

This is a placeholder for detailed reference documentation.
Replace with actual reference content or delete if not needed.

Example real reference docs from other skills:
- product-management/references/communication.md - Comprehensive guide for status updates
- product-management/references/context_building.md - Deep-dive on gathering context
- bigquery/references/ - API references and query examples

## When Reference Docs Are Useful

Reference docs are ideal for:
- Comprehensive API documentation
- Detailed workflow guides
- Complex multi-step processes
- Information too lengthy for main SKILL.md
- Content that's only needed for specific use cases

## Structure Suggestions

### API Reference Example
- Overview
- Authentication
- Endpoints with examples
- Error codes
- Rate limits

### Workflow Guide Example
- Prerequisites
- Step-by-step instructions
- Common patterns
- Troubleshooting
- Best practices
`

const EXAMPLE_ASSET = `# Example Asset File

This placeholder represents where asset files would be stored.
Replace with actual asset files (templates, images, fonts, etc.) or delete if not needed.

Asset files are NOT intended to be loaded into context, but rather used within
the output Codex produces.

Example asset files from other skills:
- Brand guidelines: logo.png, slides_template.pptx
- Frontend builder: hello-world/ directory with HTML/React boilerplate
- Typography: custom-font.ttf, font-family.woff2
- Data: sample_data.csv, test_dataset.json

## Common Asset Types

- Templates: .pptx, .docx, boilerplate directories
- Images: .png, .jpg, .svg, .gif
- Fonts: .ttf, .otf, .woff, .woff2
- Boilerplate code: Project directories, starter files
- Icons: .ico, .svg
- Data files: .csv, .json, .xml, .yaml

Note: This is a text placeholder. Actual assets can be any file type.
`

func normalizeSkillName(skillName string) string {
	normalized := strings.ToLower(strings.TrimSpace(skillName))
	re := regexp.MustCompile(`[^a-z0-9]+`)
	normalized = re.ReplaceAllString(normalized, "-")
	normalized = strings.Trim(normalized, "-")
	re = regexp.MustCompile(`-{2,}`)
	normalized = re.ReplaceAllString(normalized, "-")
	return normalized
}

func titleCaseSkillName(skillName string) string {
	parts := strings.Split(skillName, "-")
	for i, part := range parts {
		if len(part) > 0 {
			parts[i] = strings.ToUpper(part[:1]) + strings.ToLower(part[1:])
		}
	}
	return strings.Join(parts, " ")
}

func parseResources(rawResources string) ([]string, error) {
	if rawResources == "" {
		return []string{}, nil
	}
	rawList := strings.Split(rawResources, ",")
	var resources []string
	seen := make(map[string]bool)
	for _, item := range rawList {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		if !ALLOWED_RESOURCES[item] {
			return nil, fmt.Errorf("unknown resource type: %s", item)
		}
		if !seen[item] {
			resources = append(resources, item)
			seen[item] = true
		}
	}
	return resources, nil
}

func createResourceDirs(skillDir, skillName, skillTitle string, resources []string, includeExamples bool) error {
	for _, resource := range resources {
		resourceDir := filepath.Join(skillDir, resource)
		if err := os.MkdirAll(resourceDir, 0755); err != nil {
			return err
		}

		if includeExamples {
			switch resource {
			case "scripts":
				exampleScript := filepath.Join(resourceDir, "example.py")
				tmpl, err := template.New("script").Parse(EXAMPLE_SCRIPT)
				if err != nil {
					return err
				}
				file, err := os.Create(exampleScript)
				if err != nil {
					return err
				}
				err = tmpl.Execute(file, struct{ SkillName string }{SkillName: skillName})
				file.Close()
				if err != nil {
					return err
				}
				if err := os.Chmod(exampleScript, 0755); err != nil {
					return err
				}
				fmt.Println("[OK] Created scripts/example.py")
			case "references":
				exampleReference := filepath.Join(resourceDir, "api_reference.md")
				tmpl, err := template.New("reference").Parse(EXAMPLE_REFERENCE)
				if err != nil {
					return err
				}
				file, err := os.Create(exampleReference)
				if err != nil {
					return err
				}
				err = tmpl.Execute(file, struct{ SkillTitle string }{SkillTitle: skillTitle})
				file.Close()
				if err != nil {
					return err
				}
				fmt.Println("[OK] Created references/api_reference.md")
			case "assets":
				exampleAsset := filepath.Join(resourceDir, "example_asset.txt")
				err := ioutil.WriteFile(exampleAsset, []byte(EXAMPLE_ASSET), 0644)
				if err != nil {
					return err
				}
				fmt.Println("[OK] Created assets/example_asset.txt")
			}
		} else {
			fmt.Printf("[OK] Created %s/\n", resource)
		}
	}
	return nil
}

func initSkill(skillName, path string, resources []string, includeExamples bool) (string, error) {
	skillDir := filepath.Join(path, skillName)
	if _, err := os.Stat(skillDir); err == nil {
		return "", fmt.Errorf("skill directory already exists: %s", skillDir)
	}

	if err := os.MkdirAll(skillDir, 0755); err != nil {
		return "", fmt.Errorf("error creating directory: %v", err)
	}
	fmt.Printf("[OK] Created skill directory: %s\n", skillDir)

	skillTitle := titleCaseSkillName(skillName)
	tmpl, err := template.New("skill").Parse(SKILL_TEMPLATE)
	if err != nil {
		return "", err
	}
	skillMdPath := filepath.Join(skillDir, "SKILL.md")
	file, err := os.Create(skillMdPath)
	if err != nil {
		return "", err
	}
	err = tmpl.Execute(file, struct {
		SkillName   string
		SkillTitle  string
	}{SkillName: skillName, SkillTitle: skillTitle})
	file.Close()
	if err != nil {
		return "", fmt.Errorf("error creating SKILL.md: %v", err)
	}
	fmt.Println("[OK] Created SKILL.md")

	if len(resources) > 0 {
		if err := createResourceDirs(skillDir, skillName, skillTitle, resources, includeExamples); err != nil {
			return "", fmt.Errorf("error creating resource directories: %v", err)
		}
	}

	fmt.Printf("\n[OK] Skill '%s' initialized successfully at %s\n", skillName, skillDir)
	fmt.Println("\nNext steps:")
	fmt.Println("1. Edit SKILL.md to complete the TODO items and update the description")
	if len(resources) > 0 {
		if includeExamples {
			fmt.Println("2. Customize or delete the example files in scripts/, references/, and assets/")
		} else {
			fmt.Println("2. Add resources to scripts/, references/, and assets/ as needed")
		}
	} else {
		fmt.Println("2. Create resource directories only if needed (scripts/, references/, assets/)")
	}
	fmt.Println("3. Run the validator when ready to check the skill structure")

	return skillDir, nil
}

func main() {
	if len(os.Args) < 3 {
		fmt.Println("Usage: init_skill.go <skill-name> --path <path> [--resources scripts,references,assets] [--examples]")
		os.Exit(1)
	}

	var skillNameArg, pathArg, resourcesArg string
	var examples bool

	for i := 1; i < len(os.Args); i++ {
		arg := os.Args[i]
		if arg == "--path" && i+1 < len(os.Args) {
			pathArg = os.Args[i+1]
			i++
		} else if arg == "--resources" && i+1 < len(os.Args) {
			resourcesArg = os.Args[i+1]
			i++
		} else if arg == "--examples" {
			examples = true
		} else if !strings.HasPrefix(arg, "--") && skillNameArg == "" {
			skillNameArg = arg
		}
	}

	if pathArg == "" {
		fmt.Println("[ERROR] --path is required")
		os.Exit(1)
	}

	rawSkillName := skillNameArg
	skillName := normalizeSkillName(rawSkillName)
	if skillName == "" {
		fmt.Println("[ERROR] Skill name must include at least one letter or digit.")
		os.Exit(1)
	}
	if len(skillName) > MAX_SKILL_NAME_LENGTH {
		fmt.Printf("[ERROR] Skill name '%s' is too long (%d characters). Maximum is %d characters.\n", skillName, len(skillName), MAX_SKILL_NAME_LENGTH)
		os.Exit(1)
	}
	if skillName != rawSkillName {
		fmt.Printf("Note: Normalized skill name from '%s' to '%s'.\n", rawSkillName, skillName)
	}

	var resources []string
	var err error
	if resourcesArg != "" {
		resources, err = parseResources(resourcesArg)
		if err != nil {
			fmt.Printf("[ERROR] %v\n", err)
			allowed := []string{}
			for k := range ALLOWED_RESOURCES {
				allowed = append(allowed, k)
			}
			fmt.Printf("   Allowed: %s\n", strings.Join(allowed, ", "))
			os.Exit(1)
		}
	}

	if examples && len(resources) == 0 {
		fmt.Println("[ERROR] --examples requires --resources to be set.")
		os.Exit(1)
	}

	fmt.Printf("Initializing skill: %s\n", skillName)
	fmt.Printf("   Location: %s\n", pathArg)
	if len(resources) > 0 {
		fmt.Printf("   Resources: %s\n", strings.Join(resources, ", "))
		if examples {
			fmt.Println("   Examples: enabled")
		}
	} else {
		fmt.Println("   Resources: none (create as needed)")
	}
	fmt.Println()

	_, err = initSkill(skillName, pathArg, resources, examples)
	if err != nil {
		fmt.Printf("[ERROR] %v\n", err)
		os.Exit(1)
	}

	os.Exit(0)
}
