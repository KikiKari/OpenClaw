// abstraction-provenance: {"artifact_sha256": "75424fa478305e299e6bd08de36856489993606e3bf42571e344da51c5c3c153", "source_sha256": "f6c7bd2581ab63fdb19f7caaff8e9c362e279303a47e4efe1873b2e652a7fbc8", "target_language": "cpp"}
// generate-host-env-security-policy-swift.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/generate-host-env-security-policy-swift.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <iostream>
#include <fstream>
#include <sstream>
#include <vector>
#include <set>
#include <string>
#include <filesystem>
#include <nlohmann/json.hpp>

// Forward declarations for helper functions
std::string escapeSwiftString(const std::string& s);
std::string renderSwiftStringArray(const std::vector<std::string>& items);

// Minimal implementation of loadHostEnvSecurityPolicy
// This assumes the structure matches what the original JS function expects.
// Adjust as needed based on actual implementation details.
struct HostEnvSecurityPolicy {
    std::vector<std::string> blockedInheritedKeys;
    std::vector<std::string> blockedInheritedPrefixes;
    std::vector<std::string> blockedKeys;
    std::vector<std::string> blockedOverrideKeys;
    std::vector<std::string> blockedOverridePrefixes;
    std::vector<std::string> blockedPrefixes;
};

HostEnvSecurityPolicy loadHostEnvSecurityPolicy(const nlohmann::json& rawPolicy) {
    HostEnvSecurityPolicy policy;

    // Extract arrays from JSON; use empty vector if missing
    if (rawPolicy.contains("blockedInheritedKeys") && rawPolicy["blockedInheritedKeys"].is_array()) {
        for (const auto& item : rawPolicy["blockedInheritedKeys"]) {
            if (item.is_string()) {
                policy.blockedInheritedKeys.push_back(item.get<std::string>());
            }
        }
    }

    if (rawPolicy.contains("blockedInheritedPrefixes") && rawPolicy["blockedInheritedPrefixes"].is_array()) {
        for (const auto& item : rawPolicy["blockedInheritedPrefixes"]) {
            if (item.is_string()) {
                policy.blockedInheritedPrefixes.push_back(item.get<std::string>());
            }
        }
    }

    if (rawPolicy.contains("blockedKeys") && rawPolicy["blockedKeys"].is_array()) {
        for (const auto& item : rawPolicy["blockedKeys"]) {
            if (item.is_string()) {
                policy.blockedKeys.push_back(item.get<std::string>());
            }
        }
    }

    if (rawPolicy.contains("blockedOverrideKeys") && rawPolicy["blockedOverrideKeys"].is_array()) {
        for (const auto& item : rawPolicy["blockedOverrideKeys"]) {
            if (item.is_string()) {
                policy.blockedOverrideKeys.push_back(item.get<std::string>());
            }
        }
    }

    if (rawPolicy.contains("blockedOverridePrefixes") && rawPolicy["blockedOverridePrefixes"].is_array()) {
        for (const auto& item : rawPolicy["blockedOverridePrefixes"]) {
            if (item.is_string()) {
                policy.blockedOverridePrefixes.push_back(item.get<std::string>());
            }
        }
    }

    if (rawPolicy.contains("blockedPrefixes") && rawPolicy["blockedPrefixes"].is_array()) {
        for (const auto& item : rawPolicy["blockedPrefixes"]) {
            if (item.is_string()) {
                policy.blockedPrefixes.push_back(item.get<std::string>());
            }
        }
    }

    return policy;
}

std::string escapeSwiftString(const std::string& s) {
    std::string result;
    for (char c : s) {
        switch (c) {
            case '"': result += "\\\""; break;
            case '\\': result += "\\\\"; break;
            case '\n': result += "\\n"; break;
            case '\r': result += "\\r"; break;
            case '\t': result += "\\t"; break;
            default:
                if (c >= 0 && c < 32) {
                    // Escape control characters as \u00XX
                    char buf[8];
                    snprintf(buf, sizeof(buf), "\\u%04x", static_cast<unsigned char>(c));
                    result += buf;
                } else {
                    result += c;
                }
        }
    }
    return result;
}

std::string renderSwiftStringArray(const std::vector<std::string>& items) {
    std::ostringstream oss;
    for (size_t i = 0; i < items.size(); ++i) {
        oss << "        \"" << escapeSwiftString(items[i]) << "\"";
        if (i + 1 < items.size()) {
            oss << ",";
        }
        oss << "\n";
    }
    return oss.str();
}

int main(int argc, char* argv[]) {
    std::set<std::string> args;
    for (int i = 1; i < argc; ++i) {
        args.insert(argv[i]);
    }

    bool checkOnly = args.count("--check") > 0;
    bool writeMode = args.count("--write") > 0 || !checkOnly;

    if (checkOnly && args.count("--write") > 0) {
        std::cerr << "Use either --check or --write, not both." << std::endl;
        return 1;
    }

    namespace fs = std::filesystem;

    // Determine script directory
    fs::path scriptPath = fs::canonical(argv[0]);
    fs::path here = scriptPath.parent_path();
    fs::path repoRoot = fs::canonical(here / "..");

    fs::path policyPath = repoRoot / "src" / "infra" / "host-env-security-policy.json";
    fs::path outputPath = repoRoot / "apps" / "macos" / "Sources" / "OpenClaw" / "HostEnvSecurityPolicy.generated.swift";

    // Read and parse JSON policy
    std::ifstream policyFile(policyPath);
    if (!policyFile.is_open()) {
        std::cerr << "Failed to open policy file: " << policyPath << std::endl;
        return 1;
    }

    nlohmann::json rawPolicy;
    try {
        policyFile >> rawPolicy;
    } catch (const nlohmann::json::parse_error& e) {
        std::cerr << "Failed to parse JSON policy: " << e.what() << std::endl;
        return 1;
    }

    HostEnvSecurityPolicy policy = loadHostEnvSecurityPolicy(rawPolicy);

    // Generate Swift code
    std::ostringstream generated;
    generated << "// Generated file. Do not edit directly.\n"
              << "// Source: src/infra/host-env-security-policy.json\n"
              << "// Regenerate: node scripts/generate-host-env-security-policy-swift.mjs --write\n\n"
              << "import Foundation\n\n"
              << "enum HostEnvSecurityPolicy {\n"
              << "    static let blockedInheritedKeys: Set<String> = [\n"
              << renderSwiftStringArray(policy.blockedInheritedKeys)
              << "    ]\n\n"
              << "    static let blockedInheritedPrefixes: [String] = [\n"
              << renderSwiftStringArray(policy.blockedInheritedPrefixes)
              << "    ]\n\n"
              << "    static let blockedKeys: Set<String> = [\n"
              << renderSwiftStringArray(policy.blockedKeys)
              << "    ]\n\n"
              << "    static let blockedOverrideKeys: Set<String> = [\n"
              << renderSwiftStringArray(policy.blockedOverrideKeys)
              << "    ]\n\n"
              << "    static let blockedOverridePrefixes: [String] = [\n"
              << renderSwiftStringArray(policy.blockedOverridePrefixes)
              << "    ]\n\n"
              << "    static let blockedPrefixes: [String] = [\n"
              << renderSwiftStringArray(policy.blockedPrefixes)
              << "    ]\n"
              << "}\n";

    std::string generatedStr = generated.str();

    // Read existing file if it exists
    std::string currentStr;
    bool fileExists = fs::exists(outputPath);
    if (fileExists) {
        std::ifstream existingFile(outputPath);
        if (!existingFile.is_open()) {
            std::cerr << "Failed to open existing output file: " << outputPath << std::endl;
            return 1;
        }
        std::stringstream buffer;
        buffer << existingFile.rdbuf();
        currentStr = buffer.str();
    }

    if (checkOnly) {
        if (currentStr == generatedStr) {
            std::cout << "OK " << fs::relative(outputPath, repoRoot).string() << std::endl;
            return 0;
        }
        std::cerr << "Out of date " << fs::relative(outputPath, repoRoot).string() << ".\n"
                  << "Run: node scripts/generate-host-env-security-policy-swift.mjs --write\n";
        return 1;
    }

    if (writeMode) {
        if (currentStr != generatedStr) {
            std::ofstream outputFile(outputPath);
            if (!outputFile.is_open()) {
                std::cerr << "Failed to write output file: " << outputPath << std::endl;
                return 1;
            }
            outputFile << generatedStr;
        }
        std::cout << "Wrote " << fs::relative(outputPath, repoRoot).string() << std::endl;
    }

    return 0;
}
