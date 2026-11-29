// abstraction-provenance: {"artifact_sha256": "c67a14e74ee87c06ea53c445c1e088c69113f3b329291e82ffa3324659a5bbdf", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "cpp"}
// check-plugin-extension-import-boundary.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <string>
#include <vector>
#include <set>
#include <map>
#include <filesystem>
#include <regex>
#include <algorithm>
#include <nlohmann/json.hpp>

using json = nlohmann::json;
using namespace std;
namespace fs = std::filesystem;

const string BUNDLED_PLUGIN_PATH_PREFIX = "src/plugins/";
const string repoRoot = fs::current_path().string();
const vector<string> scanRoots = {repoRoot + "/src/plugins"};
const string baselinePath = repoRoot + "/test/fixtures/plugin-extension-import-boundary-inventory.json";

shared_ptr<json> cachedInventory = nullptr;
shared_ptr<json> cachedExpectedInventory = nullptr;

const set<string> bundledWebSearchProviders = {"brave", "firecrawl", "gemini", "grok", "kimi", "perplexity"};
const set<string> bundledWebSearchPluginIds = {"brave", "firecrawl", "google", "moonshot", "perplexity", "xai"};

int compareEntries(const json& left, const json& right) {
    int fileComp = left["file"].get<string>().compare(right["file"].get<string>());
    if (fileComp != 0) return fileComp;
    
    int lineComp = left["line"].get<int>() - right["line"].get<int>();
    if (lineComp != 0) return lineComp;
    
    int kindComp = left["kind"].get<string>().compare(right["kind"].get<string>());
    if (kindComp != 0) return kindComp;
    
    int specComp = left["specifier"].get<string>().compare(right["specifier"].get<string>());
    if (specComp != 0) return specComp;
    
    return left["reason"].get<string>().compare(right["reason"].get<string>());
}

string classifyResolvedExtensionReason(const string& kind, const string& resolvedPath) {
    string verb;
    if (kind == "export") {
        verb = "re-exports";
    } else if (kind == "dynamic-import") {
        verb = "dynamically imports";
    } else {
        verb = "imports";
    }
    
    if (regex_search(resolvedPath, regex("^extensions/[^/]+/src/"))) {
        return verb + " extension implementation from src/plugins";
    }
    if (regex_search(resolvedPath, regex("^extensions/[^/]+/index\\.[^/]+$"))) {
        return verb + " extension entrypoint from src/plugins";
    }
    return verb + " extension-owned file from src/plugins";
}

void pushEntry(vector<json>& entries, const json& entry) {
    entries.push_back(entry);
}

vector<json> scanImportBoundaryViolations(const string& sourceFileContent, const string& filePath) {
    vector<json> entries;
    // In a real implementation, this would parse TypeScript and visit module specifiers
    // This is a simplified placeholder
    return entries;
}

vector<json> scanWebSearchRegistrySmells(const string& sourceFileContent, const string& filePath) {
    vector<json> entries;
    string relativeFile = filePath; // Simplified normalization
    
    if (relativeFile != "src/plugins/web-search-providers.ts") {
        return entries;
    }
    
    vector<string> lines;
    stringstream ss(sourceFileContent);
    string line;
    while (getline(ss, line, '\n')) {
        lines.push_back(line);
    }
    
    for (size_t i = 0; i < lines.size(); ++i) {
        int lineNumber = i + 1;
        const string& currentLine = lines[i];
        
        if (currentLine.find("web-search-plugin-factory.js") != string::npos) {
            json entry = {
                {"file", relativeFile},
                {"line", lineNumber},
                {"kind", "registry-smell"},
                {"specifier", "../agents/tools/web-search-plugin-factory.js"},
                {"resolvedPath", "src/agents/tools/web-search-plugin-factory.js"},
                {"reason", "imports core-owned web search provider factory into plugin registry"}
            };
            pushEntry(entries, entry);
        }
        
        regex pluginRegex("pluginId:\\s*\"([^\"]+)\"");
        smatch pluginMatch;
        if (regex_search(currentLine, pluginMatch, pluginRegex)) {
            string pluginId = pluginMatch[1];
            if (bundledWebSearchPluginIds.find(pluginId) != bundledWebSearchPluginIds.end()) {
                json entry = {
                    {"file", relativeFile},
                    {"line", lineNumber},
                    {"kind", "registry-smell"},
                    {"specifier", pluginId},
                    {"resolvedPath", relativeFile},
                    {"reason", "hardcodes bundled web search plugin ownership in core registry"}
                };
                pushEntry(entries, entry);
            }
        }
        
        regex providerRegex("id:\\s*\"(brave|firecrawl|gemini|grok|kimi|perplexity)\"");
        smatch providerMatch;
        if (regex_search(currentLine, providerMatch, providerRegex)) {
            string providerId = providerMatch[1];
            if (bundledWebSearchProviders.find(providerId) != bundledWebSearchProviders.end()) {
                json entry = {
                    {"file", relativeFile},
                    {"line", lineNumber},
                    {"kind", "registry-smell"},
                    {"specifier", providerId},
                    {"resolvedPath", relativeFile},
                    {"reason", "hardcodes bundled web search provider metadata in core registry"}
                };
                pushEntry(entries, entry);
            }
        }
    }
    
    return entries;
}

bool shouldSkipFile(const string& filePath) {
    string relativeFile = filePath; // Simplified normalization
    return (
        relativeFile == "src/plugins/bundled-web-search-registry.ts" ||
        relativeFile.rfind("src/plugins/contracts/", 0) == 0 ||
        regex_match(relativeFile, regex("^src/plugins/runtime/runtime-[^/]+-contract\\.[cm]?[jt]s$"))
    );
}

future<json> collectPluginExtensionImportBoundaryInventory() {
    if (cachedInventory) {
        promise<json> p;
        p.set_value(*cachedInventory);
        return p.get_future();
    }
    
    auto promise = make_shared<promise<json>>();
    thread([promise]() {
        try {
            vector<string> files;
            for (const auto& root : scanRoots) {
                for (const auto& entry : fs::recursive_directory_iterator(root)) {
                    if (entry.is_regular_file() && entry.path().extension() == ".ts") {
                        string filePath = entry.path().string();
                        if (!shouldSkipFile(filePath)) {
                            files.push_back(filePath);
                        }
                    }
                }
            }
            
            sort(files.begin(), files.end());
            
            vector<json> allEntries;
            for (const auto& filePath : files) {
                ifstream file(filePath);
                string content((istreambuf_iterator<char>(file)), istreambuf_iterator<char>());
                
                auto importEntries = scanImportBoundaryViolations(content, filePath);
                auto smellEntries = scanWebSearchRegistrySmells(content, filePath);
                
                allEntries.insert(allEntries.end(), importEntries.begin(), importEntries.end());
                allEntries.insert(allEntries.end(), smellEntries.begin(), smellEntries.end());
            }
            
            sort(allEntries.begin(), allEntries.end(), [](const json& a, const json& b) {
                return compareEntries(a, b) < 0;
            });
            
            json result = allEntries;
            promise->set_value(result);
        } catch (...) {
            promise->set_exception(current_exception());
        }
    }).detach();
    
    return promise->get_future();
}

future<json> readExpectedInventory() {
    if (cachedExpectedInventory) {
        promise<json> p;
        p.set_value(*cachedExpectedInventory);
        return p.get_future();
    }
    
    auto promise = make_shared<promise<json>>();
    thread([promise]() {
        try {
            ifstream file(baselinePath);
            json contents;
            file >> contents;
            promise->set_value(contents);
        } catch (...) {
            promise->set_exception(current_exception());
        }
    }).detach();
    
    return promise->get_future();
}

pair<vector<json>, vector<json>> diffInventory(const json& expected, const json& actual) {
    // Simplified diff implementation
    vector<json> missing;
    vector<json> extra;
    
    set<json> expectedSet(expected.begin(), expected.end());
    set<json> actualSet(actual.begin(), actual.end());
    
    for (const auto& item : expectedSet) {
        if (actualSet.find(item) == actualSet.end()) {
            missing.push_back(item);
        }
    }
    
    for (const auto& item : actualSet) {
        if (expectedSet.find(item) == expectedSet.end()) {
            extra.push_back(item);
        }
    }
    
    return make_pair(missing, extra);
}

string formatInventoryHuman(const json& inventory) {
    if (inventory.empty()) {
        return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found.";
    }
    
    vector<string> lines = {
        "Rule: src/plugins/** must not import bundled plugin files",
        "Plugin extension import boundary inventory:"
    };
    
    string activeFile = "";
    for (const auto& entry : inventory) {
        if (entry["file"] != activeFile) {
            activeFile = entry["file"];
            lines.push_back(activeFile);
        }
        lines.push_back("  - line " + to_string(entry["line"].get<int>()) + " [" + entry["kind"].get<string>() + "] " + entry["reason"].get<string>());
        lines.push_back("    specifier: " + entry["specifier"].get<string>());
        lines.push_back("    resolved: " + entry["resolvedPath"].get<string>());
    }
    
    string result;
    for (const auto& line : lines) {
        result += line + "\n";
    }
    return result;
}

string formatEntry(const json& entry) {
    return entry["file"].get<string>() + ":" + to_string(entry["line"].get<int>()) + 
           " [" + entry["kind"].get<string>() + "] " + entry["reason"].get<string>() + 
           " (" + entry["specifier"].get<string>() + " -> " + entry["resolvedPath"].get<string>() + ")";
}

int runPluginExtensionImportBoundaryCheck(const vector<string>& argv, void* io = nullptr) {
    try {
        auto actualFuture = collectPluginExtensionImportBoundaryInventory();
        auto expectedFuture = readExpectedInventory();
        
        json actual = actualFuture.get();
        json expected = expectedFuture.get();
        
        auto diffResult = diffInventory(expected, actual);
        vector<json> missing = diffResult.first;
        vector<json> extra = diffResult.second;
        
        if (!missing.empty() || !extra.empty()) {
            cout << "Plugin extension import boundary violations detected:" << endl;
            if (!missing.empty()) {
                cout << "Missing entries:" << endl;
                for (const auto& entry : missing) {
                    cout << "  " << formatEntry(entry) << endl;
                }
            }
            if (!extra.empty()) {
                cout << "Extra entries:" << endl;
                for (const auto& entry : extra) {
                    cout << "  " << formatEntry(entry) << endl;
                }
            }
            return 1;
        } else {
            cout << formatInventoryHuman(actual) << endl;
            return 0;
        }
    } catch (const exception& e) {
        cerr << "Error: " << e.what() << endl;
        return 1;
    }
}

int main(int argc, char* argv[]) {
    vector<string> args(argv + 1, argv + argc);
    int exitCode = runPluginExtensionImportBoundaryCheck(args);
    if (exitCode != 0) {
        return exitCode;
    }
    return 0;
}
