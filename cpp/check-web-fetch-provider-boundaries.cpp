// abstraction-provenance: {"artifact_sha256": "8769f560dbecede7c2071e37aa2b3752e61bc394ef482ddd9ba51e18a5e203f9", "source_sha256": "985a6e74b1c93d7da6785e84948f538b4b674666c43573cc204c1a016a1871ba", "target_language": "cpp"}
// check-web-fetch-provider-boundaries.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-web-fetch-provider-boundaries.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <set>
#include <regex>
#include <filesystem>
#include <algorithm>
#include <nlohmann/json.hpp>

using json = nlohmann::json;
namespace fs = std::filesystem;

const std::string repoRoot = fs::current_path().string();
const std::set<std::string> scanExtensions = {".ts", ".js", ".mjs", ".cjs"};
const std::set<std::string> ignoredDirNames = {
    ".artifacts", ".git", ".turbo", "build", "coverage", "dist", "extensions", "node_modules"
};
const std::set<std::string> allowedFiles = {
    "src/agents/tools/web-fetch.test-harness.ts",
    "src/config/legacy-web-fetch.ts",
    "src/config/zod-schema.agent-runtime.ts",
    "src/secrets/target-registry-data.ts"
};
const std::vector<std::regex> suspiciousPatterns = {
    std::regex("fetchFirecrawlContent"),
    std::regex("firecrawl-fetch-provider\\.js"),
    std::regex("createFirecrawlWebFetchProvider"),
    std::regex(R"(providerId:\s*"firecrawl")"),
    std::regex(R"(provider:\s*"firecrawl")"),
    std::regex(R"(id:\s*"firecrawl")")
};

struct Violation {
    std::string file;
    int line;
    std::string reason;
};

void collectSourceFiles(const std::string& root, const std::string& scanRoot, std::vector<std::string>& files) {
    for (const auto& entry : fs::recursive_directory_iterator(root + "/" + scanRoot)) {
        if (entry.is_regular_file()) {
            std::string ext = entry.path().extension().string();
            std::string dirName = entry.path().parent_path().filename().string();
            if (scanExtensions.find(ext) != scanExtensions.end() &&
                ignoredDirNames.find(dirName) == ignoredDirNames.end()) {
                files.push_back(entry.path().string());
            }
        }
    }
}

std::string readFile(const std::string& filePath) {
    std::ifstream file(filePath);
    std::stringstream buffer;
    buffer << file.rdbuf();
    return buffer.str();
}

bool isAllowedFile(const std::string& relativeFile) {
    return allowedFiles.find(relativeFile) != allowedFiles.end() || relativeFile.find(".test.") != std::string::npos;
}

bool containsPattern(const std::string& line) {
    for (const auto& pattern : suspiciousPatterns) {
        if (std::regex_search(line, pattern)) {
            return true;
        }
    }
    return false;
}

std::vector<Violation> collectWebFetchProviderBoundaryViolations() {
    std::vector<Violation> violations;
    std::vector<std::string> files;
    
    collectSourceFiles(repoRoot, "src", files);

    for (const auto& file : files) {
        std::string relativeFile = fs::relative(file, repoRoot).string();
        if (isAllowedFile(relativeFile)) {
            continue;
        }

        std::string content = readFile(file);
        std::istringstream iss(content);
        std::string line;
        int lineNumber = 0;

        while (std::getline(iss, line)) {
            lineNumber++;
            if ((line.find("firecrawl") == std::string::npos) && (line.find("Firecrawl") == std::string::npos)) {
                continue;
            }
            if (!containsPattern(line)) {
                continue;
            }
            violations.push_back({relativeFile, lineNumber, 
                "core web-fetch runtime/tooling contains Firecrawl-specific fetch logic"});
        }
    }

    std::sort(violations.begin(), violations.end(), [](const Violation& a, const Violation& b) {
        if (a.file == b.file) {
            return a.line < b.line;
        }
        return a.file < b.file;
    });

    return violations;
}

int main(int argc, char* argv[]) {
    bool jsonOutput = false;
    for (int i = 1; i < argc; ++i) {
        if (std::string(argv[i]) == "--json") {
            jsonOutput = true;
            break;
        }
    }

    auto violations = collectWebFetchProviderBoundaryViolations();

    if (jsonOutput) {
        json j = json::array();
        for (const auto& v : violations) {
            json obj;
            obj["file"] = v.file;
            obj["line"] = v.line;
            obj["reason"] = v.reason;
            j.push_back(obj);
        }
        std::cout << j.dump(2) << std::endl;
    } else if (!violations.empty()) {
        for (const auto& violation : violations) {
            std::cerr << violation.file << ":" << violation.line << " " << violation.reason << std::endl;
        }
    }

    return violations.empty() ? 0 : 1;
}
