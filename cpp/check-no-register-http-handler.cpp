// abstraction-provenance: {"artifact_sha256": "00b79b7b8899b18931930f9e80da9187768b959828707859cdcd1606ee5d4e83", "source_sha256": "a01dcf18c06d5aeb081cedf0088a13b316c08622615e4de86febe2deaee2596d", "target_language": "cpp"}
// check-no-register-http-handler.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-register-http-handler.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <algorithm>
#include <regex>

// Simulating TypeScript AST functionality with string-based parsing
// This is a simplified approach since C++ doesn't have TypeScript's compiler API

namespace fs = std::filesystem;

const std::vector<std::string> sourceRoots = {"src", "extensions"};

bool isDeprecatedRegisterHttpHandlerCall(const std::string& expression) {
    // Simplified check for registerHttpHandler calls
    // In a real implementation, you'd need a proper TypeScript parser
    return expression.find("registerHttpHandler") != std::string::npos &&
           expression.find(".") != std::string::npos;
}

std::vector<int> collectCallExpressionLines(const std::string& content) {
    std::vector<int> lines;
    std::istringstream stream(content);
    std::string line;
    int lineNumber = 1;
    
    // Simple regex to find potential call expressions
    std::regex callRegex(R"(\.registerHttpHandler\s*\()");
    
    while (std::getline(stream, line)) {
        if (std::regex_search(line, callRegex)) {
            lines.push_back(lineNumber);
        }
        lineNumber++;
    }
    
    return lines;
}

std::vector<int> findDeprecatedRegisterHttpHandlerLines(const std::string& content, const std::string& fileName = "source.ts") {
    return collectCallExpressionLines(content);
}

void printUsage() {
    std::cout << "Found deprecated plugin API call registerHttpHandler(...):" << std::endl;
    std::cout << "Use registerHttpRoute({ path, auth, match, handler }) and registerPluginHttpRoute for dynamic webhook paths." << std::endl;
}

bool checkFileForDeprecatedCalls(const fs::path& filePath) {
    std::ifstream file(filePath);
    if (!file.is_open()) {
        return false;
    }
    
    std::stringstream buffer;
    buffer << file.rdbuf();
    std::string content = buffer.str();
    
    auto lines = findDeprecatedRegisterHttpHandlerLines(content, filePath.string());
    
    if (!lines.empty()) {
        std::cout << "File: " << filePath << std::endl;
        printUsage();
        for (int line : lines) {
            std::cout << "  Line " << line << std::endl;
        }
        std::cout << std::endl;
        return true;
    }
    
    return false;
}

bool traverseDirectory(const fs::path& dirPath) {
    bool foundIssues = false;
    
    if (!fs::exists(dirPath) || !fs::is_directory(dirPath)) {
        return false;
    }
    
    for (const auto& entry : fs::recursive_directory_iterator(dirPath)) {
        if (entry.is_regular_file() && entry.path().extension() == ".ts") {
            if (checkFileForDeprecatedCalls(entry.path())) {
                foundIssues = true;
            }
        }
    }
    
    return foundIssues;
}

int main(int argc, char* argv[]) {
    bool foundIssues = false;
    
    for (const auto& root : sourceRoots) {
        fs::path rootPath(root);
        if (fs::exists(rootPath)) {
            if (traverseDirectory(rootPath)) {
                foundIssues = true;
            }
        }
    }
    
    if (foundIssues) {
        return 1; // Exit with error code if issues found
    }
    
    return 0;
}
