// abstraction-provenance: {"artifact_sha256": "91fe8951f9d9f3ccf00524becb04ffc29c80e1357366fb45b26e11dc6867eb9c", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "cpp"}
// check-plugin-sdk-exports.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <set>
#include <filesystem>
#include <regex>

namespace fs = std::filesystem;

// Simulating the pluginSdkSubpaths array from plugin-sdk-entries.mjs
const std::vector<std::string> pluginSdkSubpaths = {
    "context-engine",
    "diagnostic",
    "plugin-config"
};

int main() {
    // Get current directory and construct dist file path
    fs::path current_path = fs::current_path();
    fs::path distFile = current_path.parent_path() / "dist" / "plugin-sdk" / "index.js";

    if (!fs::exists(distFile)) {
        std::cerr << "ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first." << std::endl;
        return 1;
    }

    // Read file content
    std::ifstream file(distFile);
    std::stringstream buffer;
    buffer << file.rdbuf();
    std::string content = buffer.str();

    // Extract the final export statement from the compiled output.
    // Looking for export { ... } at the end of the file
    std::regex exportRegex(R"(export\s*\{([^}]+)\}\s*;?\s*$)");
    std::smatch exportMatch;
    
    if (!std::regex_search(content, exportMatch, exportRegex)) {
        std::cerr << "ERROR: Could not find export statement in dist/plugin-sdk/index.js" << std::endl;
        return 1;
    }

    // Parse exported names
    std::set<std::string> exportSet;
    std::string exportsPart = exportMatch[1].str();
    
    // Split by comma
    std::istringstream iss(exportsPart);
    std::string item;
    while (std::getline(iss, item, ',')) {
        // Trim whitespace
        item.erase(0, item.find_first_not_of(" \t\n\r\f\v"));
        item.erase(item.find_last_not_of(" \t\n\r\f\v") + 1);
        
        // Handle `foo as bar` aliases — the exported name is the `bar` part
        size_t asPos = item.find(" as ");
        if (asPos != std::string::npos) {
            item = item.substr(asPos + 4);
            item.erase(0, item.find_first_not_of(" \t\n\r\f\v"));
        }
        
        if (!item.empty()) {
            exportSet.insert(item);
        }
    }

    const std::vector<std::string> requiredRuntimeShimEntries = {"compat.js", "root-alias.cjs"};

    // The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
    // with src/plugin-sdk/index.ts runtime exports.
    const std::vector<std::string> requiredExports = {
        "emptyPluginConfigSchema",
        "onDiagnosticEvent",
        "registerContextEngine",
        "delegateCompactionToRuntime"
    };

    int missing = 0;
    
    // Check required exports
    for (const auto& name : requiredExports) {
        if (exportSet.find(name) == exportSet.end()) {
            std::cerr << "MISSING EXPORT: " << name << std::endl;
            missing++;
        }
    }

    // Check subpath files
    fs::path distBase = current_path.parent_path() / "dist" / "plugin-sdk";
    
    for (const auto& entry : pluginSdkSubpaths) {
        fs::path jsPath = distBase / (entry + ".js");
        fs::path dtsPath = distBase / (entry + ".d.ts");
        
        if (!fs::exists(jsPath)) {
            std::cerr << "MISSING SUBPATH JS: dist/plugin-sdk/" << entry << ".js" << std::endl;
            missing++;
        }
        if (!fs::exists(dtsPath)) {
            std::cerr << "MISSING SUBPATH DTS: dist/plugin-sdk/" << entry << ".d.ts" << std::endl;
            missing++;
        }
    }

    // Check runtime shim entries
    for (const auto& entry : requiredRuntimeShimEntries) {
        fs::path shimPath = distBase / entry;
        if (!fs::exists(shimPath)) {
            std::cerr << "MISSING RUNTIME SHIM: dist/plugin-sdk/" << entry << std::endl;
            missing++;
        }
    }

    if (missing > 0) {
        std::cerr << "\nERROR: " << missing << " required plugin-sdk artifact(s) missing (named exports or subpath files)." << std::endl;
        std::cerr << "This will break published plugin-sdk artifacts." << std::endl;
        std::cerr << "Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild." << std::endl;
        return 1;
    }

    std::cout << "OK: All " << requiredExports.size() << " required plugin-sdk exports verified." << std::endl;
    
    return 0;
}
