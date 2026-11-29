// abstraction-provenance: {"artifact_sha256": "9bb0aec2c5336d60a2bd9ba0ba55b7030cf0fb14958d8bd4ed6616ea49882942", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "cpp"}
// check-sdk-package-extension-import-boundary.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <memory>
#include <optional>
#include <set>
#include <sstream>
#include <string>
#include <vector>
#include <nlohmann/json.hpp>

using json = nlohmann::json;
namespace fs = std::filesystem;

// Mocking the constants and utility functions that would be imported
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
    std::string fileName;
    std::string text;
};

// Utility functions
std::string normalizeRepoPath(const std::string& repoRoot, const std::string& filePath) {
    fs::path rootPath(repoRoot);
    fs::path absPath(filePath);
    fs::path relPath = fs::relative(absPath, rootPath);
    return relPath.string();
}

std::string resolveRepoSpecifier(const std::string& repoRoot, const std::string& specifier, const std::string& filePath) {
    if (specifier.rfind(BUNDLED_PLUGIN_PATH_PREFIX, 0) == 0) {
        return specifier;
    }
    return "";
}

int toLine(const SourceFile& sourceFile, const std::string& specifierNode) {
    // Simplified implementation
    return 1;
}

void writeLine(std::ostream& stream, const std::string& line) {
    stream << line << "\n";
}

std::vector<std::string> collectTypeScriptFilesFromRoots(const std::vector<std::string>& roots) {
    std::vector<std::string> files;
    for (const auto& root : roots) {
        if (fs::exists(root)) {
            for (const auto& entry : fs::recursive_directory_iterator(root)) {
                if (entry.path().extension() == ".ts" || entry.path().extension() == ".tsx") {
                    files.push_back(entry.path().string());
                }
            }
        }
    }
    return files;
}

std::vector<std::string> resolveSourceRoots(const std::string& repoRoot, const std::vector<std::string>& paths) {
    std::vector<std::string> roots;
    for (const auto& path : paths) {
        roots.push_back(fs::path(repoRoot) / path);
    }
    return roots;
}

std::shared_ptr<SourceFile> parseSourceFile(const std::string& filePath) {
    std::ifstream file(filePath);
    std::stringstream buffer;
    buffer << file.rdbuf();
    auto sourceFile = std::make_shared<SourceFile>();
    sourceFile->fileName = filePath;
    sourceFile->text = buffer.str();
    return sourceFile;
}

void visitModuleSpecifiers(const std::shared_ptr<SourceFile>& sourceFile,
                           std::function<void(const std::map<std::string, std::string>&)> callback) {
    // Simplified visitor logic
    std::map<std::string, std::string> info;
    info["kind"] = "import";
    info["specifier"] = "@bundled-plugins/some-plugin";
    info["specifierNode"] = "@bundled-plugins/some-plugin";
    callback(info);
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
    return verb + " bundled plugin file from sdk/package boundary";
}

bool shouldSkipFile(const std::string& repoRoot, const std::string& filePath) {
    std::string relativeFile = normalizeRepoPath(repoRoot, filePath);
    return relativeFile.find("packages/plugin-sdk/dist/") == 0;
}

bool shouldParseSource(const std::string& source) {
    return source.find(BUNDLED_PLUGIN_PATH_PREFIX) != std::string::npos;
}

std::vector<Entry> scanImportBoundaryViolations(const std::string& repoRoot,
                                                const std::shared_ptr<SourceFile>& sourceFile,
                                                const std::string& filePath) {
    std::vector<Entry> entries;
    std::string relativeFile = normalizeRepoPath(repoRoot, filePath);

    visitModuleSpecifiers(sourceFile, [&](const std::map<std::string, std::string>& info) {
        std::string kind = info.at("kind");
        std::string specifier = info.at("specifier");
        std::string specifierNode = info.at("specifierNode");
        std::string resolvedPath = resolveRepoSpecifier(repoRoot, specifier, filePath);
        if (resolvedPath.empty() || resolvedPath.find(BUNDLED_PLUGIN_PATH_PREFIX) != 0) {
            return;
        }
        Entry entry;
        entry.file = relativeFile;
        entry.line = toLine(*sourceFile, specifierNode);
        entry.kind = kind;
        entry.specifier = specifier;
        entry.resolvedPath = resolvedPath;
        entry.reason = classifyResolvedExtensionReason(kind);
        entries.push_back(entry);
    });

    return entries;
}

std::vector<Entry> collectTypeScriptInventory(const std::string& repoRoot,
                                              const std::vector<std::string>& files,
                                              std::function<bool(const Entry&, const Entry&)> compareEntries,
                                              std::function<std::vector<Entry>(const std::shared_ptr<SourceFile>&, const std::string&)> collectEntries,
                                              std::function<bool(const std::string&)> shouldParseSourceFunc) {
    std::vector<Entry> allEntries;
    for (const auto& filePath : files) {
        if (shouldSkipFile(repoRoot, filePath)) {
            continue;
        }
        auto sourceFile = parseSourceFile(filePath);
        if (!shouldParseSourceFunc(sourceFile->text)) {
            continue;
        }
        auto entries = collectEntries(sourceFile, filePath);
        allEntries.insert(allEntries.end(), entries.begin(), entries.end());
    }
    std::sort(allEntries.begin(), allEntries.end(), compareEntries);
    return allEntries;
}

std::vector<Entry> collectSdkPackageExtensionImportBoundaryInventory(const std::string& repoRoot) {
    static std::optional<std::vector<Entry>> cachedInventory;
    if (cachedInventory.has_value()) {
        return cachedInventory.value();
    }

    std::vector<std::string> scanRoots = resolveSourceRoots(repoRoot, {"src/plugin-sdk", "packages"});
    std::vector<std::string> files = collectTypeScriptFilesFromRoots(scanRoots);
    
    // Sort files by normalized repo path
    std::sort(files.begin(), files.end(), [&](const std::string& left, const std::string& right) {
        return normalizeRepoPath(repoRoot, left) < normalizeRepoPath(repoRoot, right);
    });

    auto compareEntries = [](const Entry& left, const Entry& right) {
        if (left.file != right.file) return left.file < right.file;
        if (left.line != right.line) return left.line < right.line;
        if (left.kind != right.kind) return left.kind < right.kind;
        if (left.specifier != right.specifier) return left.specifier < right.specifier;
        return left.reason < right.reason;
    };

    auto collectEntries = [&](const std::shared_ptr<SourceFile>& sourceFile, const std::string& filePath) {
        return scanImportBoundaryViolations(repoRoot, sourceFile, filePath);
    };

    cachedInventory = collectTypeScriptInventory(repoRoot, files, compareEntries, collectEntries, shouldParseSource);
    return cachedInventory.value();
}

std::string formatInventoryHuman(const std::vector<Entry>& inventory) {
    if (inventory.empty()) {
        return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found.";
    }

    std::vector<std::string> lines = {
        "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files",
        "SDK/package extension import boundary inventory:"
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
    std::ostringstream oss;
    for (const auto& line : lines) {
        oss << line << "\n";
    }
    return oss.str();
}

int main(int argc, char* argv[]) {
    std::vector<std::string> args(argv + 1, argv + argc);
    bool jsonOutput = false;
    for (const auto& arg : args) {
        if (arg == "--json") {
            jsonOutput = true;
            break;
        }
    }

    std::string repoRoot = fs::current_path().parent_path().string();
    std::vector<Entry> inventory = collectSdkPackageExtensionImportBoundaryInventory(repoRoot);

    if (jsonOutput) {
        json j;
        for (const auto& entry : inventory) {
            json e;
            e["file"] = entry.file;
            e["line"] = entry.line;
            e["kind"] = entry.kind;
            e["specifier"] = entry.specifier;
            e["resolvedPath"] = entry.resolvedPath;
            e["reason"] = entry.reason;
            j.push_back(e);
        }
        std::cout << j.dump(2) << std::endl;
    } else {
        std::cout << formatInventoryHuman(inventory);
        std::cout << (inventory.empty() ? "Boundary is clean." : "Boundary has violations.") << std::endl;
    }

    return inventory.empty() ? 0 : 1;
}
