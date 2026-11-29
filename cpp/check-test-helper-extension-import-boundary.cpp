// abstraction-provenance: {"artifact_sha256": "db142f095c89c957f3116956474b4584bcd38464179e1d7ed8cf809598aa521b", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "cpp"}
// check-test-helper-extension-import-boundary.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <memory>
#include <nlohmann/json.hpp>
#include <string>
#include <vector>

// Forward declarations for utility functions (assumed to be defined elsewhere)
namespace fs = std::filesystem;
using json = nlohmann::json;

// Mock implementations for assumed utilities
const std::string BUNDLED_PLUGIN_PATH_PREFIX = "/bundled-plugins/";

std::vector<std::string> resolveSourceRoots(const std::string& repoRoot, const std::vector<std::string>& roots) {
    std::vector<std::string> result;
    for (const auto& root : roots) {
        result.push_back(fs::path(repoRoot) / root);
    }
    return result;
}

std::vector<std::string> collectTypeScriptFilesFromRoots(const std::vector<std::string>& scanRoots) {
    std::vector<std::string> files;
    for (const auto& root : scanRoots) {
        if (fs::exists(root) && fs::is_directory(root)) {
            for (const auto& entry : fs::recursive_directory_iterator(root)) {
                if (entry.path().extension() == ".ts") {
                    files.push_back(entry.path().string());
                }
            }
        }
    }
    return files;
}

std::string normalizeRepoPath(const std::string& repoRoot, const std::string& filePath) {
    return fs::relative(filePath, repoRoot).string();
}

std::string resolveRepoSpecifier(const std::string& repoRoot, const std::string& specifier, const std::string& filePath) {
    // Simplified resolution logic
    if (specifier.find(BUNDLED_PLUGIN_PATH_PREFIX) == 0) {
        return specifier;
    }
    return "";
}

void writeLine(std::ostream& stream, const std::string& line) {
    stream << line << std::endl;
}

struct Entry {
    std::string file;
    int line;
    std::string kind;
    std::string specifier;
    std::string resolvedPath;
    std::string reason;
};

bool compareEntries(const Entry& left, const Entry& right) {
    if (left.file != right.file) return left.file < right.file;
    if (left.line != right.line) return left.line < right.line;
    if (left.kind != right.kind) return left.kind < right.kind;
    return left.specifier < right.specifier;
}

std::string classifyResolvedExtensionReason(const std::string& kind) {
    if (kind == "export") {
        return "re-exports bundled plugin file from test helper boundary";
    } else if (kind == "dynamic-import") {
        return "dynamically imports bundled plugin file from test helper boundary";
    } else {
        return "imports bundled plugin file from test helper boundary";
    }
}

std::vector<Entry> scanImportBoundaryViolations(const std::string& filePath) {
    std::vector<Entry> entries;
    // In a real implementation, this would parse the TypeScript file and analyze imports
    // This is a placeholder implementation
    std::ifstream file(filePath);
    if (!file.is_open()) return entries;

    std::string lineStr;
    int lineNumber = 0;
    while (std::getline(file, lineStr)) {
        ++lineNumber;
        // Placeholder detection logic
        if (lineStr.find("import") != std::string::npos && 
            lineStr.find(BUNDLED_PLUGIN_PATH_PREFIX) != std::string::npos) {
            
            size_t pos = lineStr.find(BUNDLED_PLUGIN_PATH_PREFIX);
            size_t endPos = lineStr.find("\"", pos);
            if (endPos == std::string::npos) endPos = lineStr.find("'", pos);
            if (endPos == std::string::npos) continue;
            
            std::string specifier = lineStr.substr(pos, endPos - pos);
            std::string resolvedPath = resolveRepoSpecifier("", specifier, filePath);
            
            if (!resolvedPath.empty()) {
                entries.push_back({
                    normalizeRepoPath("", filePath),
                    lineNumber,
                    "import",
                    specifier,
                    resolvedPath,
                    classifyResolvedExtensionReason("import")
                });
            }
        }
    }
    
    return entries;
}

std::vector<Entry> collectTestHelperExtensionImportBoundaryInventory() {
    static std::vector<Entry> cachedInventory;
    if (!cachedInventory.empty()) {
        return cachedInventory;
    }

    std::string repoRoot = fs::current_path().parent_path().string();
    auto scanRoots = resolveSourceRoots(repoRoot, {"test/helpers"});
    
    auto files = collectTypeScriptFilesFromRoots(scanRoots);
    std::sort(files.begin(), files.end(), [&](const std::string& a, const std::string& b) {
        return normalizeRepoPath(repoRoot, a) < normalizeRepoPath(repoRoot, b);
    });

    for (const auto& file : files) {
        auto entries = scanImportBoundaryViolations(file);
        cachedInventory.insert(cachedInventory.end(), entries.begin(), entries.end());
    }
    
    std::sort(cachedInventory.begin(), cachedInventory.end(), compareEntries);
    return cachedInventory;
}

std::string formatInventoryHuman(const std::vector<Entry>& inventory) {
    if (inventory.empty()) {
        return "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found.";
    }

    std::vector<std::string> lines = {
        "Rule: test/helpers/** must not import bundled plugin files directly",
        "Test-helper extension import boundary inventory:"
    };
    
    std::string activeFile = "";
    for (const auto& entry : inventory) {
        if (entry.file != activeFile) {
            activeFile = entry.file;
            lines.push_back(activeFile);
        }
        lines.push_back("  - line " + std::to_string(entry.line) + " [" + entry.kind + "] " + entry.reason);
        lines.push_back("    specifier: " + entry.specifier);
        lines.push_back("    resolved: " + entry.resolvedPath);
    }
    
    std::string result;
    for (size_t i = 0; i < lines.size(); ++i) {
        result += lines[i];
        if (i < lines.size() - 1) result += "\n";
    }
    return result;
}

int main(int argc, char* argv[]) {
    bool jsonOutput = false;
    for (int i = 1; i < argc; ++i) {
        if (std::string(argv[i]) == "--json") {
            jsonOutput = true;
            break;
        }
    }

    try {
        auto inventory = collectTestHelperExtensionImportBoundaryInventory();

        if (jsonOutput) {
            json j = json::array();
            for (const auto& entry : inventory) {
                j.push_back({
                    {"file", entry.file},
                    {"line", entry.line},
                    {"kind", entry.kind},
                    {"specifier", entry.specifier},
                    {"resolvedPath", entry.resolvedPath},
                    {"reason", entry.reason}
                });
            }
            std::cout << j.dump(2) << std::endl;
        } else {
            std::cout << formatInventoryHuman(inventory) << std::endl;
            std::cout << (inventory.empty() ? "Boundary is clean." : "Boundary has violations.") << std::endl;
        }

        return inventory.empty() ? 0 : 1;
    } catch (const std::exception& e) {
        std::cerr << "Error: " << e.what() << std::endl;
        return 1;
    }
}
