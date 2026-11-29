// abstraction-provenance: {"artifact_sha256": "52d03886bf301eadf4ad7a00b955cc756e109c4bbf6e0b1e7959238b436cb178", "source_sha256": "b77d7ac77e305afea60b0aa9579426471649732bc9d7cb3bce3f14575d0d0bb6", "target_language": "cpp"}
// check-no-raw-window-open.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-raw-window-open.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <set>
#include <filesystem>
#include <cstdlib>

// Dummy implementations for the utilities used in the original script
// These would need to be properly implemented or replaced with C++ equivalents

namespace fs = std::filesystem;

// Placeholder for TypeScript AST functionality - C++ does not have native TS parsing
// This would require a TypeScript parser library or custom implementation
struct TypeScriptParser {
    static bool isRawWindowOpenCall(const std::string& code) {
        // Simplified check - in reality this needs proper AST parsing
        return code.find("window.open") != std::string::npos || 
               code.find("globalThis.open") != std::string::npos;
    }
    
    static std::vector<int> findRawWindowOpenLines(const std::string& content) {
        std::vector<int> lines;
        int lineNumber = 1;
        
        size_t pos = 0;
        while ((pos = content.find("\n", pos)) != std::string::npos) {
            std::string line = content.substr(pos - (content.substr(0, pos).find_last_of("\n") != std::string::npos ? 
                                                     content.substr(0, pos).find_last_of("\n") + 1 : 0),
                                              pos - (content.substr(0, pos).find_last_of("\n") != std::string::npos ? 
                                                    content.substr(0, pos).find_last_of("\n") + 1 : 0));
            
            if (isRawWindowOpenCall(line)) {
                lines.push_back(lineNumber);
            }
            
            pos++;
            lineNumber++;
        }
        
        // Check last line if file doesn't end with newline
        if (!content.empty() && content.back() != '\n') {
            std::string lastLine = content.substr(content.find_last_of("\n") != std::string::npos ? 
                                                  content.find_last_of("\n") + 1 : 0);
            if (isRawWindowOpenCall(lastLine)) {
                lines.push_back(lineNumber);
            }
        }
        
        return lines;
    }
};

std::string resolveRepoRoot() {
    // This should determine the repository root based on the current path
    // For now returning a placeholder
    return fs::current_path().string();
}

std::vector<std::string> collectTypeScriptFiles(const std::string& dir) {
    std::vector<std::string> files;
    
    try {
        for (const auto& entry : fs::recursive_directory_iterator(dir)) {
            if (entry.path().extension() == ".ts" || entry.path().extension() == ".tsx") {
                // Skip test files unless they match specific patterns
                std::string pathStr = entry.path().string();
                if (pathStr.find(".test.ts") == std::string::npos || 
                    pathStr.find(".browser.test.ts") != std::string::npos ||
                    pathStr.find(".node.test.ts") != std::string::npos) {
                    files.push_back(entry.path().string());
                }
            }
        }
    } catch (...) {
        // Ignore missing directories
    }
    
    return files;
}

std::string readFile(const std::string& filePath) {
    std::ifstream file(filePath);
    std::string content((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    return content;
}

std::string relativePath(const std::string& from, const std::string& to) {
    // Simplified relative path calculation
    return fs::relative(to, from).string();
}

int main() {
    std::string repoRoot = resolveRepoRoot();
    std::string uiSourceDir = repoRoot + "/ui/src/ui";
    std::set<std::string> allowedCallsites = {uiSourceDir + "/open-external-url.ts"};
    
    auto files = collectTypeScriptFiles(uiSourceDir);
    std::vector<std::string> violations;
    
    for (const auto& filePath : files) {
        if (allowedCallsites.find(filePath) != allowedCallsites.end()) {
            continue;
        }
        
        try {
            std::string content = readFile(filePath);
            auto lines = TypeScriptParser::findRawWindowOpenLines(content);
            
            for (int line : lines) {
                std::string relPath = relativePath(repoRoot, filePath);
                violations.push_back(relPath + ":" + std::to_string(line));
            }
        } catch (...) {
            // Continue with other files if one fails to read
        }
    }
    
    if (violations.empty()) {
        return 0;
    }
    
    std::cerr << "Found raw window.open usage outside safe helper:" << std::endl;
    for (const auto& violation : violations) {
        std::cerr << "- " << violation << std::endl;
    }
    std::cerr << "Use openExternalUrlSafe(...) from ui/src/ui/open-external-url.ts instead." << std::endl;
    
    return 1;
}
