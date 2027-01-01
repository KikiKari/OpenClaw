// abstraction-provenance: {"artifact_sha256": "e92750d478c48eb59a343b85fc928ab2c5c4bb2a65da5f17b1a139554633cd5f", "source_sha256": "699e55f009a641b1e2d4731339209c67edf668d4eb64fbac2f747528954b8ca9", "target_language": "go"}
// plugin-sdk-entries.mjs — portiert nach go
// Quelle: javascript, Manager: plugin-sdk-entries.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

//go:build ignore

package main

import (
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
)

type pluginSdkEntryList []string

func main() {
	data, err := os.ReadFile("plugin-sdk-entrypoints.json")
	if err != nil {
		panic(err)
	}

	var entries pluginSdkEntryList
	if err := json.Unmarshal(data, &entries); err != nil {
		panic(err)
	}

	pluginSdkEntrypoints := entries

	pluginSdkSubpaths := []string{}
	for _, entry := range pluginSdkEntrypoints {
		if entry != "index" {
			pluginSdkSubpaths = append(pluginSdkSubpaths, entry)
		}
	}

	buildPluginSdkEntrySources := func() map[string]string {
		result := map[string]string{}
		for _, entry := range pluginSdkEntrypoints {
			result[entry] = "src/plugin-sdk/" + entry + ".ts"
		}
		return result
	}

	buildPluginSdkSpecifiers := func() []string {
		result := []string{}
		for _, entry := range pluginSdkEntrypoints {
			if entry == "index" {
				result = append(result, "openclaw/plugin-sdk")
			} else {
				result = append(result, "openclaw/plugin-sdk/"+entry)
			}
		}
		return result
	}

	buildPluginSdkPackageExports := func() map[string]map[string]string {
		result := map[string]map[string]string{}
		for _, entry := range pluginSdkEntrypoints {
			specifier := "./plugin-sdk"
			if entry != "index" {
				specifier = "./plugin-sdk/" + entry
			}
			result[specifier] = map[string]string{
				"types": "./dist/plugin-sdk/" + entry + ".d.ts",
				"default": "./dist/plugin-sdk/" + entry + ".js",
			}
		}
		return result
	}

	listPluginSdkDistArtifacts := func() []string {
		result := []string{}
		for _, entry := range pluginSdkEntrypoints {
			result = append(result, "dist/plugin-sdk/"+entry+".js")
			result = append(result, "dist/plugin-sdk/"+entry+".d.ts")
		}
		return result
	}

	_ = filepath
	_ = strings
}
