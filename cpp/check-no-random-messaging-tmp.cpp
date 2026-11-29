// abstraction-provenance: {"artifact_sha256": "1b0fb7568dfd4c372e9c6f772d93cbec48a7567ad8fffbd47f19058825164386", "source_sha256": "290dec5062f0c8675bc7304f9c93475a3e9667ed53e93894c5bc66f40e5ae5df", "target_language": "cpp"}
// check-no-random-messaging-tmp.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-no-random-messaging-tmp.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <string>
#include <set>
#include <vector>
#include <filesystem>
#include <fstream>
#include <sstream>

// Placeholder for TypeScript AST-like functionality
// In a real implementation, you would use a C++ TypeScript parser library
// For now, we'll simulate the required behavior with string parsing

const std::vector<std::string> messagingTmpdirGuardSourceRoots = {
    "src/channels",
    "src/infra/outbound",
    "src/line",
    "src/media",
    "src/media-understanding",
    "extensions"
};

const std::set<std::string> allowedRelativePaths = {
    // This should be replaced with actual bundled plugin file path
    "extensions/feishu/src/dedup.ts"
};

struct OsTmpdirImports {
    std::set<std::string> osNamespaceOrDefault;
    std::set<std::string> namedTmpdir;
};

OsTmpdirImports collectOsTmpdirImports(const std::string& content) {
    OsTmpdirImports result;
    std::set<std::string> osModuleSpecifiers = {"node:os", "os"};
    
    // Simple regex-like parsing - in reality, you'd use a proper parser
    size_t pos = 0;
    while ((pos = content.find("import", pos)) != std::string::npos) {
        size_t start = content.find('{', pos);
        size_t end = content.find('}', pos);
        size_t fromPos = content.find("from", pos);
        
        if (start != std::string::npos && end != std::string::npos && fromPos != std::string::npos && fromPos < end) {
            std::string modulePart = content.substr(fromPos + 5, end - fromPos - 5);
            modulePart.erase(0, modulePart.find_first_not_of(" '"));
            modulePart.erase(modulePart.find_last_not_of(" '") + 1);
            
            if (osModuleSpecifiers.find(modulePart) != osModuleSpecifiers.end()) {
                std::string importSection = content.substr(start+1, end-start-1);
                
                // Check for namespace/default import
                size_t asPos = content.rfind(" as ", start);
                if (asPos != std::string::npos && asPos > content.rfind(";", start)) {
                    std::string nsName = content.substr(asPos + 4, start - asPos - 4);
                    nsName.erase(0, nsName.find_first_not_of(" "));
                    nsName.erase(nsName.find_last_not_of(" ") + 1);
                    result.osNamespaceOrDefault.insert(nsName);
                }
                
                // Check for named imports
                if (importSection.find("tmpdir") != std::string::npos) {
                    size_t tmpdirPos = 0;
                    while ((tmpdirPos = importSection.find("tmpdir", tmpdirPos)) != std::string::npos) {
                        // Extract the identifier name (could be aliased)
                        size_t aliasPos = importSection.rfind(" as ", tmpdirPos);
                        if (aliasPos != std::string::npos && aliasPos < tmpdirPos) {
                            size_t aliasStart = aliasPos + 4;
                            std::string alias = importSection.substr(aliasStart, importSection.find_first_of(",}", aliasStart) - aliasStart);
                            alias.erase(0, alias.find_first_not_of(" "));
                            alias.erase(alias.find_last_not_of(" ") + 1);
                            result.namedTmpdir.insert(alias);
                        } else {
                            result.namedTmpdir.insert("tmpdir");
                        }
                        tmpdirPos++;
                    }
                }
            }
        }
        pos++;
    }
    
    return result;
}

std::vector<int> findMessagingTmpdirCallLines(const std::string& content, const std::string& fileName = "source.ts") {
    std::vector<int> lines;
    OsTmpdirImports imports = collectOsTmpdirImports(content);
    
    // Search for tmpdir calls
    size_t lineNum = 1;
    size_t pos = 0;
    size_t lineStart = 0;
    
    while (pos < content.length()) {
        if (content[pos] == '\n') {
            lineNum++;
            lineStart = pos + 1;
        }
        
        // Look for pattern: os.tmpdir() or tmpdir()
        if (content[pos] == 't' || content[pos] == 'o') {
            // Check for direct tmpdir call
            if (content.substr(pos, 6) == "tmpdir" && 
                (imports.namedTmpdir.find("tmpdir") != imports.namedTmpdir.end())) {
                bool isCall = (pos + 6 < content.length() && content[pos + 6] == '(');
                if (isCall) {
                    lines.push_back(lineNum);
                }
            }
            
            // Check for os.tmpdir call
            if (pos + 2 < content.length() && content.substr(pos, 3) == "os." && 
                content.substr(pos + 3, 6) == "tmpdir" &&
                (imports.osNamespaceOrDefault.find("os") != imports.osNamespaceOrDefault.end())) {
                bool isCall = (pos + 9 < content.length() && content[pos + 9] == '(');
                if (isCall) {
                    lines.push_back(lineNum);
                }
            }
        }
        pos++;
    }
    
    return lines;
}

bool skipRelativePath(const std::string& relativePath) {
    return allowedRelativePaths.find(relativePath) != allowedRelativePaths.end();
}

void runCallsiteGuard() {
    std::cout << "Found os.tmpdir()/tmpdir() usage in messaging/channel runtime sources:" << std::endl;
    std::cout << "Use resolvePreferredOpenClawTmpDir() or plugin-sdk temp helpers instead of host tmp defaults." << std::endl;
    
    // In a real implementation, you would walk through files in source roots
    // and check each one using findMessagingTmpdirCallLines
    
    // This is a placeholder that just demonstrates the concept
    for (const auto& root : messagingTmpdirGuardSourceRoots) {
        try {
            for (const auto& entry : std::filesystem::recursive_directory_iterator(root)) {
                if (entry.path().extension() == ".ts") {
                    std::ifstream file(entry.path());
                    std::stringstream buffer;
                    buffer << file.rdbuf();
                    
                    std::string relativePath = entry.path().string();
                    if (!skipRelativePath(relativePath)) {
                        auto lines = findMessagingTmpdirCallLines(buffer.str(), entry.path().filename().string());
                        if (!lines.empty()) {
                            std::cout << entry.path() << ":" << std::endl;
                            for (int line : lines) {
                                std::cout << "  Line " << line << std::endl;
                            }
                        }
                    }
                }
            }
        } catch (...) {
            // Handle directory access errors
        }
    }
}

int main(int argc, char* argv[]) {
    runCallsiteGuard();
    return 0;
}
