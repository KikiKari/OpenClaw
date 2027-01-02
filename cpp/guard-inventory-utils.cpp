// abstraction-provenance: {"artifact_sha256": "d01ea195f36f8cf0bf29d105ef05cd5eae9ecd7f1abac87a6ce495ae1d309b23", "source_sha256": "f01a1a7ac46054c631b27d8f3e127238ed7417a0fe38ecb59857573bd355603f", "target_language": "cpp"}
// guard-inventory-utils.mjs — portiert nach cpp
// Quelle: javascript, Manager: guard-inventory-utils.mjs
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <memory>
#include <set>
#include <sstream>
#include <string>
#include <vector>
#include <algorithm>
#include <variant>

namespace fs = std::filesystem;

// Simplified TypeScript AST node representation (only what's needed)
struct TsNode;
using TsNodePtr = std::shared_ptr<TsNode>;

struct TsNode {
    enum class Kind {
        ImportDeclaration,
        ExportDeclaration,
        CallExpression,
        StringLiteral,
        ImportKeyword
    } kind;

    std::string text; // for StringLiteral
    std::vector<TsNodePtr> children;
    TsNodePtr moduleSpecifier; // for ImportDeclaration/ExportDeclaration
    std::vector<TsNodePtr> arguments; // for CallExpression
    TsNodePtr expression; // for CallExpression

    TsNode(Kind k) : kind(k) {}
};

// TypeScript-like interface stubs (minimal for our use case)
struct TsScriptKind {
    static const int TS = 1;
};

struct TsScriptTarget {
    static const int Latest = 0;
};

struct TsCreateSourceFileResult {
    TsNodePtr root;
};

// Cache for parsed TypeScript sources
std::map<std::string, TsNodePtr> parsedTypeScriptSourceCache;

// Utility: normalize path separator to '/'
std::string normalizeRepoPath(const fs::path& repoRoot, const fs::path& filePath) {
    fs::path rel = fs::relative(filePath, repoRoot);
    std::string result = rel.generic_string(); // uses '/' as separator
    return result;
}

// Utility: resolve specifier relative to importer
std::optional<std::string> resolveRepoSpecifier(const fs::path& repoRoot,
                                                const std::string& specifier,
                                                const fs::path& importerFile) {
    if (specifier.starts_with(".")) {
        fs::path resolved = fs::canonical(fs::path(importerFile).parent_path() / specifier);
        return normalizeRepoPath(repoRoot, resolved);
    } else if (specifier.starts_with("/")) {
        return normalizeRepoPath(repoRoot, fs::path("/").append(specifier.substr(1)));
    }
    return std::nullopt;
}

// Visitor for module specifiers
void visitModuleSpecifiers(const TsNodePtr& sourceFile,
                           const std::function<void(const std::string& kind,
                                                    const TsNodePtr& node,
                                                    const std::string& specifier,
                                                    const TsNodePtr& specifierNode)>& visit) {
    std::function<void(const TsNodePtr&)> walk = [&](const TsNodePtr& node) {
        if (!node) return;

        if (node->kind == TsNode::Kind::ImportDeclaration && node->moduleSpecifier &&
            node->moduleSpecifier->kind == TsNode::Kind::StringLiteral) {
            visit("import", node, node->moduleSpecifier->text, node->moduleSpecifier);
        } else if (node->kind == TsNode::Kind::ExportDeclaration && node->moduleSpecifier &&
                   node->moduleSpecifier->kind == TsNode::Kind::StringLiteral) {
            visit("export", node, node->moduleSpecifier->text, node->moduleSpecifier);
        } else if (node->kind == TsNode::Kind::CallExpression &&
                   node->expression && node->expression->kind == TsNode::Kind::ImportKeyword &&
                   node->arguments.size() == 1 &&
                   node->arguments[0]->kind == TsNode::Kind::StringLiteral) {
            visit("dynamic-import", node, node->arguments[0]->text, node->arguments[0]);
        }

        for (const auto& child : node->children) {
            walk(child);
        }
    };

    walk(sourceFile);
}

// Diff inventory entries
struct DiffResult {
    std::vector<std::string> missing;
    std::vector<std::string> unexpected;
};

DiffResult diffInventoryEntries(const std::vector<std::string>& expected,
                                const std::vector<std::string>& actual,
                                const std::function<int(const std::string&, const std::string&)>& compareEntries) {
    std::set<std::string> expectedKeys, actualKeys;
    for (const auto& e : expected) expectedKeys.insert(e);
    for (const auto& a : actual) actualKeys.insert(a);

    std::vector<std::string> missing, unexpected;
    for (const auto& e : expected) {
        if (actualKeys.find(e) == actualKeys.end()) {
            missing.push_back(e);
        }
    }
    for (const auto& a : actual) {
        if (expectedKeys.find(a) == expectedKeys.end()) {
            unexpected.push_back(a);
        }
    }

    std::sort(missing.begin(), missing.end(), compareEntries);
    std::sort(unexpected.begin(), unexpected.end(), compareEntries);

    return {missing, unexpected};
}

// Write line to stream
void writeLine(std::ostream& stream, const std::string& text) {
    stream << text << '\n';
}

// Collect TypeScript inventory (simplified: no real TS parsing, just stub)
std::vector<std::string> collectTypeScriptInventory(
    const std::vector<std::string>& files,
    int scriptKind,
    const std::function<bool(const std::string&, const fs::path&)>& shouldParseSource,
    const std::function<std::vector<std::string>(const TsNodePtr&, const fs::path&)>& collectEntries,
    const std::function<int(const std::string&, const std::string&)>& compareEntries) {

    std::vector<std::string> inventory;

    for (const auto& filePathStr : files) {
        fs::path filePath(filePathStr);
        std::string cacheKey = std::to_string(scriptKind) + ":" + filePath.string();
        TsNodePtr sourceFile;

        auto it = parsedTypeScriptSourceCache.find(cacheKey);
        if (it == parsedTypeScriptSourceCache.end()) {
            std::ifstream ifs(filePath);
            if (!ifs) continue;
            std::stringstream buffer;
            buffer << ifs.rdbuf();
            std::string source = buffer.str();

            if (shouldParseSource && !shouldParseSource(source, filePath)) {
                continue;
            }

            // Simulate parsing: create a dummy root node
            sourceFile = std::make_shared<TsNode>(TsNode::Kind::CallExpression);
            parsedTypeScriptSourceCache[cacheKey] = sourceFile;
        } else {
            sourceFile = it->second;
        }

        auto entries = collectEntries(sourceFile, filePath);
        inventory.insert(inventory.end(), entries.begin(), entries.end());
    }

    std::sort(inventory.begin(), inventory.end(), compareEntries);
    return inventory;
}

// Run baseline inventory check (simplified: no real IO, just stub)
int runBaselineInventoryCheck(
    const std::function<std::vector<std::string>()>& collectActual,
    const std::function<std::vector<std::string>()>& readExpected,
    const std::function<DiffResult(const std::vector<std::string>&, const std::vector<std::string>&)>& diffInventory,
    const std::function<std::string(const std::string&)>& formatEntry,
    const std::function<std::string(const std::vector<std::string>&)>& formatInventoryHuman,
    bool json) {

    std::vector<std::string> actual = collectActual();
    std::vector<std::string> expected = readExpected();
    DiffResult diff = diffInventory(expected, actual);
    bool matchesBaseline = diff.missing.empty() && diff.unexpected.empty();

    if (json) {
        std::cout << "[\n";
        for (size_t i = 0; i < actual.size(); ++i) {
            std::cout << "  \"" << actual[i] << "\"";
            if (i + 1 < actual.size()) std::cout << ",";
            std::cout << "\n";
        }
        std::cout << "]\n";
    } else {
        std::cout << formatInventoryHuman(actual) << "\n";
        if (matchesBaseline) {
            std::cout << "Baseline matches (" << actual.size() << " entries).\n";
        } else {
            std::cout << "Baseline mismatch (" << diff.unexpected.size() << " unexpected, "
                      << diff.missing.size() << " missing).\n";
            if (!diff.unexpected.empty()) {
                std::cerr << "Unexpected entries:\n";
                for (const auto& entry : diff.unexpected) {
                    std::cerr << "- " << formatEntry(entry) << "\n";
                }
            }
            if (!diff.missing.empty()) {
                std::cerr << "Missing baseline entries:\n";
                for (const auto& entry : diff.missing) {
                    std::cerr << "- " << formatEntry(entry) << "\n";
                }
            }
        }
    }

    return matchesBaseline ? 0 : 1;
}
