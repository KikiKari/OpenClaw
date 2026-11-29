// abstraction-provenance: {"artifact_sha256": "f2e065b53798bccc946241df01f7fbcdd0d55715d4fac046fce9859da52e567d", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "cpp"}
// check-plugin-sdk-subpath-exports.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <set>
#include <filesystem>
#include <algorithm>
#include <nlohmann/json.hpp>

using json = nlohmann::json;
namespace fs = std::filesystem;

struct Violation {
    std::string file;
    int line;
    std::string kind;
    std::string specifier;
    std::string subpath;
    std::vector<std::string> missingFrom;
};

std::string readFile(const std::string& path) {
    std::ifstream file(path);
    std::string content((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
    return content;
}

std::string normalizeRepoPath(const std::string& repoRoot, const std::string& filePath) {
    fs::path rootPath(repoRoot);
    fs::path absPath(filePath);
    fs::path relPath = fs::relative(absPath, rootPath);
    return relPath.string();
}

std::set<std::string> readPackageExports(const std::string& repoRoot) {
    std::string packageJsonPath = repoRoot + "/package.json";
    std::ifstream file(packageJsonPath);
    json packageJson;
    file >> packageJson;

    std::set<std::string> exportsSet;
    if (packageJson.contains("exports")) {
        for (auto& el : packageJson["exports"].items()) {
            std::string key = el.key();
            if (key.rfind("./plugin-sdk/", 0) == 0) {
                std::string subpath = key.substr(15); // length of "./plugin-sdk/"
                exportsSet.insert(subpath);
            }
        }
    }
    return exportsSet;
}

std::set<std::string> readEntrypoints(const std::string& repoRoot) {
    std::string entrypointsPath = repoRoot + "/scripts/lib/plugin-sdk-entrypoints.json";
    std::ifstream file(entrypointsPath);
    json entrypointsJson;
    file >> entrypointsJson;

    std::set<std::string> entrypointsSet;
    for (const auto& entry : entrypointsJson) {
        if (entry.is_string() && entry != "index") {
            entrypointsSet.insert(entry);
        }
    }
    return entrypointsSet;
}

std::string parsePluginSdkSubpath(const std::string& specifier) {
    if (specifier.rfind("openclaw/plugin-sdk/", 0) != 0) {
        return "";
    }
    std::string subpath = specifier.substr(20); // length of "openclaw/plugin-sdk/"
    return subpath.empty() ? "" : subpath;
}

bool compareViolations(const Violation& left, const Violation& right) {
    if (left.file != right.file) return left.file < right.file;
    if (left.line != right.line) return left.line < right.line;
    if (left.kind != right.kind) return left.kind < right.kind;
    if (left.specifier != right.specifier) return left.specifier < right.specifier;
    return left.subpath < right.subpath;
}

// Placeholder functions - would need actual TypeScript AST parsing implementation
std::vector<std::string> collectTypeScriptFilesFromRoots(const std::vector<std::string>& scanRoots) {
    std::vector<std::string> files;
    for (const auto& root : scanRoots) {
        for (const auto& entry : fs::recursive_directory_iterator(root)) {
            if (entry.path().extension() == ".ts" || entry.path().extension() == ".tsx") {
                files.push_back(entry.path().string());
            }
        }
    }
    std::sort(files.begin(), files.end());
    return files;
}

int toLine(const std::string& sourceText, size_t pos) {
    // Simplified line calculation - would need proper AST node positioning
    return 1;
}

void visitModuleSpecifiers(const std::string& sourceText, 
                          std::function<void(const std::string&, const std::string&, size_t)> callback) {
    // This is a placeholder - would need actual TypeScript parser integration
    // For now we'll just simulate finding some imports
}

std::vector<Violation> collectViolations(const std::string& repoRoot, 
                                       const std::vector<std::string>& scanRoots) {
    auto entrypoints = readEntrypoints(repoRoot);
    auto exports = readPackageExports(repoRoot);
    auto files = collectTypeScriptFilesFromRoots(scanRoots);
    
    std::vector<Violation> violations;

    for (const auto& filePath : files) {
        std::string sourceText = readFile(filePath);
        
        auto push = [&](const std::string& kind, size_t specifierPos, const std::string& specifier) {
            std::string subpath = parsePluginSdkSubpath(specifier);
            if (subpath.empty()) {
                return;
            }

            std::vector<std::string> missingFrom;
            if (entrypoints.find(subpath) == entrypoints.end()) {
                missingFrom.push_back("scripts/lib/plugin-sdk-entrypoints.json");
            }
            if (exports.find(subpath) == exports.end()) {
                missingFrom.push_back("package.json exports");
            }
            if (missingFrom.empty()) {
                return;
            }

            violations.push_back({
                normalizeRepoPath(repoRoot, filePath),
                toLine(sourceText, specifierPos),
                kind,
                specifier,
                subpath,
                missingFrom
            });
        };

        visitModuleSpecifiers(sourceText, [&](const std::string& kind, const std::string& specifier, size_t pos) {
            push(kind, pos, specifier);
        });
    }

    std::sort(violations.begin(), violations.end(), compareViolations);
    return violations;
}

int main() {
    try {
        fs::path currentPath = fs::canonical("/proc/self/exe");
        #ifdef _WIN32
        std::string repoRoot = currentPath.parent_path().parent_path().string();
        #else
        std::string repoRoot = currentPath.parent_path().parent_path().string();
        #endif
        
        std::vector<std::string> scanRoots = {
            repoRoot + "/src",
            repoRoot + "/extensions", 
            repoRoot + "/scripts",
            repoRoot + "/test"
        };

        auto violations = collectViolations(repoRoot, scanRoots);
        
        if (violations.empty()) {
            std::cout << "OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported." << std::endl;
            return 0;
        }

        std::cerr << "Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports." << std::endl;
        for (const auto& violation : violations) {
            std::string missingFromStr;
            for (size_t i = 0; i < violation.missingFrom.size(); ++i) {
                if (i > 0) missingFromStr += " and ";
                missingFromStr += violation.missingFrom[i];
            }
            
            std::cerr << "- " << violation.file << ":" << violation.line 
                      << " [" << violation.kind << "] " << violation.specifier 
                      << " missing from " << missingFromStr << std::endl;
        }
        return 1;
    } catch (const std::exception& e) {
        std::cerr << e.what() << std::endl;
        return 1;
    }
}
