// abstraction-provenance: {"artifact_sha256": "74d0989af395a6bd97538a8319806318e0f3a018c916eb71401ebfd5231de785", "source_sha256": "03602fb41765aad7878e52af85d1c4c5a8d1d8a752b53a46602deb38e8783f73", "target_language": "cpp"}
// check-pairing-account-scope.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-pairing-account-scope.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <vector>
#include <string>
#include <filesystem>
#include <algorithm>
#include <cstdlib>

namespace fs = std::filesystem;

struct Violation {
    std::string path;
    int line;
    std::string reason;
};

// Placeholder functions since we don't have TypeScript AST in C++
// These would need to be implemented with a proper C++ parser or regex-based analysis

bool isUndefinedLikeExpression(const std::string& expression) {
    return expression == "undefined" || expression == "null";
}

bool hasRequiredAccountIdProperty(const std::string& objectLiteral) {
    // This is a simplified check - in reality you'd need to parse the object properly
    return objectLiteral.find("\"accountId\"") != std::string::npos && 
           objectLiteral.find("accountId:") != std::string::npos &&
           !isUndefinedLikeExpression(objectLiteral);
}

std::vector<std::string> splitString(const std::string& str, const std::string& delimiter) {
    std::vector<std::string> result;
    size_t start = 0;
    size_t pos = 0;
    while ((pos = str.find(delimiter, start)) != std::string::npos) {
        result.push_back(str.substr(start, pos - start));
        start = pos + delimiter.length();
    }
    result.push_back(str.substr(start));
    return result;
}

int getLineNumber(const std::string& content, size_t pos) {
    int line = 1;
    for (size_t i = 0; i < pos && i < content.length(); ++i) {
        if (content[i] == '\n') {
            line++;
        }
    }
    return line;
}

std::vector<Violation> findViolations(const std::string& content, const std::string& filePath) {
    std::vector<Violation> violations;
    
    // Simple string-based search - this is a basic approximation
    // A real implementation would require proper parsing
    
    size_t pos = 0;
    while ((pos = content.find("readChannelAllowFromStore", pos)) != std::string::npos) {
        size_t callStart = content.rfind('\n', pos) + 1;
        size_t callEnd = content.find(';', pos);
        if (callEnd == std::string::npos) callEnd = content.length();
        
        std::string callLine = content.substr(callStart, callEnd - callStart);
        int lineNum = getLineNumber(content, pos);
        
        // Check if it has proper arguments
        if (callLine.find(",") == std::string::npos || 
            content.substr(pos, callEnd - pos).find("undefined") != std::string::npos ||
            content.substr(pos, callEnd - pos).find("null") != std::string::npos) {
            
            violations.push_back({
                filePath,
                lineNum,
                "readChannelAllowFromStore call must pass explicit accountId as 3rd arg"
            });
        }
        pos = callEnd;
    }
    
    // Check for legacy calls
    std::vector<std::string> legacyCalls = {
        "readLegacyChannelAllowFromStore",
        "readLegacyChannelAllowFromStoreSync"
    };
    
    for (const auto& call : legacyCalls) {
        pos = 0;
        while ((pos = content.find(call, pos)) != std::string::npos) {
            int lineNum = getLineNumber(content, pos);
            violations.push_back({
                filePath,
                lineNum,
                call + " is legacy-only; use account-scoped readChannelAllowFromStore* APIs"
            });
            pos += call.length();
        }
    }
    
    // Check upsertChannelPairingRequest calls
    pos = 0;
    while ((pos = content.find("upsertChannelPairingRequest", pos)) != std::string::npos) {
        size_t callStart = content.rfind('\n', pos) + 1;
        size_t callEnd = content.find(';', pos);
        if (callEnd == std::string::npos) callEnd = content.length();
        
        std::string callArgs = content.substr(pos, callEnd - pos);
        int lineNum = getLineNumber(content, pos);
        
        if (callArgs.find("accountId") == std::string::npos) {
            violations.push_back({
                filePath,
                lineNum,
                "upsertChannelPairingRequest call must include accountId in params"
            });
        }
        pos = callEnd;
    }
    
    return violations;
}

std::string readFile(const std::string& path) {
    std::ifstream file(path);
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

std::vector<fs::path> getSourceFiles(const std::vector<std::string>& sourceRoots) {
    std::vector<fs::path> files;
    for (const auto& root : sourceRoots) {
        if (fs::exists(root)) {
            for (const auto& entry : fs::recursive_directory_iterator(root)) {
                if (entry.is_regular_file() && entry.path().extension() == ".js") {
                    files.push_back(entry.path());
                }
            }
        }
    }
    return files;
}

int main() {
    // Define source roots - adjust these paths as needed
    std::vector<std::string> sourceRoots = {
        "./src"
    };
    
    std::vector<Violation> allViolations;
    
    auto files = getSourceFiles(sourceRoots);
    for (const auto& file : files) {
        try {
            std::string content = readFile(file.string());
            auto violations = findViolations(content, file.string());
            allViolations.insert(allViolations.end(), violations.begin(), violations.end());
        } catch (const std::exception& e) {
            std::cerr << "Error reading file " << file << ": " << e.what() << std::endl;
        }
    }
    
    if (allViolations.empty()) {
        return 0;
    }
    
    std::cerr << "Found unscoped pairing-store calls:" << std::endl;
    for (const auto& violation : allViolations) {
        std::cerr << "- " << violation.path << ":" << violation.line 
                  << " (" << violation.reason << ")" << std::endl;
    }
    
    return 1;
}
