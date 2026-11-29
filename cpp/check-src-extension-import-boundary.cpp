// abstraction-provenance: {"artifact_sha256": "3d99fd218b1f1c2301925d572e9f142cc94a687ac3e68001f792b2ac356fcc89", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "cpp"}
// check-src-extension-import-boundary.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <vector>
#include <filesystem>
#include <algorithm>
#include <fstream>
#include <sstream>
#include <map>
#include <set>
#include <nlohmann/json.hpp>

using json = nlohmann::json;
namespace fs = std::filesystem;

const std::string BUNDLED_PLUGIN_PATH_PREFIX = "@bundled-plugins/";

struct Entry {
    std::string file;
    int line;
    std::string kind;
    std::string specifier;
    std::string resolvedPath;
    std::string reason;
};

struct SourceFile {
    std::string filePath;
    std::string content;
};

bool compareEntries(const Entry& left, const Entry& right) {
    if (left.file != right.file) return left.file < right.file;
    if (left.line != right.line) return left.line < right.line;
    if (left.kind != right.kind) return left.kind < right.kind;
    return left.reason < right.reason;
}

std::string classifyResolvedExtensionReason(const std::string& kind) {
    std::string verb;
    if (kind == "export") {
        verb = "re-exports";
    } else if (kind == "dynamic-import") {
        verb = "dynamically imports";
    } else {
        verb = "imports";
    }
    return verb + " bundled plugin file from src boundary";
}

bool shouldSkipFile(const std::string& filePath, const std::string& repoRoot) {
    std::string relativeFile = fs::relative(filePath, repoRoot).string();
    std::replace(relativeFile.begin(), relativeFile.end(), '\\', '/');
    
    return (relativeFile.ends_with(".test.ts") ||
            relativeFile.ends_with(".test.tsx") ||
            relativeFile.ends_with(".e2e.test.ts") ||
            relativeFile.ends_with(".e2e.test.tsx"));
}

bool shouldParseSource(const std::string& source) {
    return source.find(BUNDLED_PLUGIN_PATH_PREFIX) != std::string::npos;
}

std::vector<std::string> resolveSourceRoots(const std::string& repoRoot, const std::vector<std::string>& roots) {
    std::vector<std::string> result;
    for (const auto& root : roots) {
        result.push_back(fs::path(repoRoot) / root);
    }
    return result;
}

std::string normalizeRepoPath(const std::string& repoRoot, const std::string& filePath) {
    std::string relative = fs::relative(filePath, repoRoot).string();
    std::replace(relative.begin(), relative.end(), '\\', '/');
    return relative;
}

std::string resolveRepoSpecifier(const std::string& repoRoot, const std::string& specifier, const std::string& filePath) {
    if (specifier.starts_with(BUNDLED_PLUGIN_PATH_PREFIX)) {
        return specifier;
    }
    return "";
}

int toLine(const std::string& content, size_t pos) {
    int line = 1;
    for (size_t i = 0; i < pos && i < content.length(); ++i) {
        if (content[i] == '\n') line++;
    }
    return line;
}

std::vector<SourceFile> collectTypeScriptFilesFromRoots(const std::vector<std::string>& scanRoots) {
    std::vector<SourceFile> files;
    
    for (const auto& root : scanRoots) {
        if (!fs::exists(root)) continue;
        
        for (const auto& entry : fs::recursive_directory_iterator(root)) {
            if (entry.is_regular_file()) {
                std::string ext = entry.path().extension().string();
                if (ext == ".ts" || ext == ".tsx") {
                    std::ifstream file(entry.path());
                    std::stringstream buffer;
                    buffer << file.rdbuf();
                    
                    SourceFile sourceFile;
                    sourceFile.filePath = entry.path().string();
                    sourceFile.content = buffer.str();
                    files.push_back(sourceFile);
                }
            }
        }
    }
    
    return files;
}

std::vector<Entry> scanImportBoundaryViolations(const SourceFile& sourceFile, const std::string& filePath, 
                                               const std::string& repoRoot) {
    std::vector<Entry> entries;
    std::string relativeFile = normalizeRepoPath(repoRoot, filePath);
    
    // Simple regex-like search for import statements containing bundled plugin paths
    size_t pos = 0;
    while ((pos = sourceFile.content.find(BUNDLED_PLUGIN_PATH_PREFIX, pos)) != std::string::npos) {
        // Find the start of the line containing this position
        size_t lineStart = sourceFile.content.rfind('\n', pos);
        if (lineStart == std::string::npos) lineStart = 0;
        else lineStart++;
        
        size_t lineEnd = sourceFile.content.find('\n', pos);
        if (lineEnd == std::string::npos) lineEnd = sourceFile.content.length();
        
        std::string lineContent = sourceFile.content.substr(lineStart, lineEnd - lineStart);
        
        // Determine the type of import
        std::string kind = "import";
        if (lineContent.find("export") != std::string::npos) {
            kind = "export";
        } else if (lineContent.find("import(") != std::string::npos) {
            kind = "dynamic-import";
        }
        
        // Extract the specifier (simplified)
        size_t quoteStart = sourceFile.content.find('"', pos);
        size_t quoteEnd = sourceFile.content.find('"', quoteStart + 1);
        if (quoteStart != std::string::npos && quoteEnd != std::string::npos) {
            std::string specifier = sourceFile.content.substr(quoteStart + 1, quoteEnd - quoteStart - 1);
            
            std::string resolvedPath = resolveRepoSpecifier(repoRoot, specifier, filePath);
            if (!resolvedPath.empty() && resolvedPath.starts_with(BUNDLED_PLUGIN_PATH_PREFIX)) {
                Entry entry;
                entry.file = relativeFile;
                entry.line = toLine(sourceFile.content, pos);
                entry.kind = kind;
                entry.specifier = specifier;
                entry.resolvedPath = resolvedPath;
                entry.reason = classifyResolvedExtensionReason(kind);
                entries.push_back(entry);
            }
        }
        
        pos += BUNDLED_PLUGIN_PATH_PREFIX.length();
    }
    
    return entries;
}

std::vector<Entry> collectSrcExtensionImportBoundaryInventory(const std::string& repoRoot) {
    static std::vector<Entry> cachedInventory;
    static bool initialized = false;
    
    if (initialized) {
        return cachedInventory;
    }
    
    std::vector<std::string> scanRoots = resolveSourceRoots(repoRoot, {"src"});
    auto sourceFiles = collectTypeScriptFilesFromRoots(scanRoots);
    
    std::vector<std::string> filteredFiles;
    for (const auto& file : sourceFiles) {
        if (!shouldSkipFile(file.filePath, repoRoot)) {
            filteredFiles.push_back(file.filePath);
        }
    }
    
    std::sort(filteredFiles.begin(), filteredFiles.end(), [&](const std::string& a, const std::string& b) {
        return normalizeRepoPath(repoRoot, a) < normalizeRepoPath(repoRoot, b);
    });
    
    std::vector<Entry> allEntries;
    for (const auto& filePath : filteredFiles) {
        auto it = std::find_if(sourceFiles.begin(), sourceFiles.end(), 
                              [&filePath](const SourceFile& f) { return f.filePath == filePath; });
        if (it != sourceFiles.end() && shouldParseSource(it->content)) {
            auto fileEntries = scanImportBoundaryViolations(*it, filePath, repoRoot);
            allEntries.insert(allEntries.end(), fileEntries.begin(), fileEntries.end());
        }
    }
    
    std::sort(allEntries.begin(), allEntries.end(), compareEntries);
    cachedInventory = allEntries;
    initialized = true;
    
    return cachedInventory;
}

std::string formatInventoryHuman(const std::vector<Entry>& inventory) {
    if (inventory.empty()) {
        return "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found.";
    }
    
    std::vector<std::string> lines = {
        "Rule: production src/** must not import bundled plugin files",
        "Src extension import boundary inventory:"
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

int mainFunction(const std::vector<std::string>& argv, std::ostream& outStream, std::ostream& errStream) {
    std::string currentPath = fs::current_path().string();
    bool json = std::find(argv.begin(), argv.end(), "--json") != argv.end();
    
    try {
        auto inventory = collectSrcExtensionImportBoundaryInventory(currentPath);
        
        if (json) {
            json j = inventory;
            outStream << j.dump(2) << std::endl;
        } else {
            outStream << formatInventoryHuman(inventory) << std::endl;
            outStream << (inventory.empty() ? "Boundary is clean." : "Boundary has violations.") << std::endl;
        }
        
        return inventory.empty() ? 0 : 1;
    } catch (const std::exception& e) {
        errStream << "Error: " << e.what() << std::endl;
        return 1;
    }
}

int main(int argc, char* argv[]) {
    std::vector<std::string> args(argv + 1, argv + argc);
    return mainFunction(args, std::cout, std::cerr);
}
