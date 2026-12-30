// abstraction-provenance: {"artifact_sha256": "e7e840af708fa4417fecf6221d8ed9acb1343e93cf04a7620449b82d034b3e5c", "source_sha256": "44c9196ec2dbaf8ef45323397e44f66d128313ddae44f9dfc8bba7439fe6e844", "target_language": "cpp"}
// sync-plugin-sdk-exports.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sync-plugin-sdk-exports.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
#include <utility>
#include <vector>

#include <nlohmann/json.hpp>

using Json = nlohmann::ordered_json;

// Implemented by the C++ port of lib/plugin-sdk-entries.mjs.
Json buildPluginSdkPackageExports();

static std::vector<std::pair<std::string, Json>> objectEntries(const Json& value) {
    std::vector<std::pair<std::string, Json>> entries;

    if (value.is_object()) {
        for (auto it = value.begin(); it != value.end(); ++it) {
            entries.emplace_back(it.key(), it.value());
        }
    } else if (value.is_array()) {
        for (std::size_t i = 0; i < value.size(); ++i) {
            entries.emplace_back(std::to_string(i), value[i]);
        }
    } else if (value.is_string()) {
        const std::string text = value.get<std::string>();
        for (std::size_t i = 0; i < text.size(); ++i) {
            entries.emplace_back(std::to_string(i), std::string(1, text[i]));
        }
    }

    return entries;
}

static void assignEntries(Json& target, const Json& source) {
    for (const auto& [key, value] : objectEntries(source)) {
        target[key] = value;
    }
}

int main(int argc, char* argv[]) {
    bool checkOnly = false;
    for (int i = 1; i < argc; ++i) {
        if (std::string(argv[i]) == "--check") {
            checkOnly = true;
        }
    }

    const std::filesystem::path packageJsonPath =
        std::filesystem::current_path() / "package.json";

    std::ifstream input(packageJsonPath, std::ios::binary);
    if (!input) {
        std::cerr << "Unable to read package.json\n";
        return 1;
    }

    Json packageJson;
    try {
        input >> packageJson;
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }

    Json currentExports = Json::object();
    if (packageJson.is_object()) {
        auto exportsIt = packageJson.find("exports");
        if (exportsIt != packageJson.end() && !exportsIt->is_null()) {
            currentExports = *exportsIt;
        }
    }

    const Json syncedPluginSdkExports = buildPluginSdkPackageExports();

    Json nextExports = Json::object();
    bool insertedPluginSdkExports = false;

    for (const auto& [key, value] : objectEntries(currentExports)) {
        if (key.rfind("./plugin-sdk", 0) == 0) {
            if (!insertedPluginSdkExports) {
                assignEntries(nextExports, syncedPluginSdkExports);
                insertedPluginSdkExports = true;
            }
            continue;
        }

        nextExports[key] = value;
        if (key == "." && !insertedPluginSdkExports) {
            assignEntries(nextExports, syncedPluginSdkExports);
            insertedPluginSdkExports = true;
        }
    }

    if (!insertedPluginSdkExports) {
        assignEntries(nextExports, syncedPluginSdkExports);
    }

    const std::string nextExportsJson = nextExports.dump();
    const std::string currentExportsJson = currentExports.dump();

    if (checkOnly) {
        if (currentExportsJson != nextExportsJson) {
            std::cerr << "plugin-sdk exports out of sync. Run `pnpm plugin-sdk:sync-exports`.\n";
            return 1;
        }

        std::cout << "plugin-sdk exports synced.\n";
        return 0;
    }

    if (!packageJson.is_object()) {
        std::cerr << "package.json must contain a JSON object\n";
        return 1;
    }

    packageJson["exports"] = std::move(nextExports);

    std::ofstream output(packageJsonPath, std::ios::binary | std::ios::trunc);
    if (!output) {
        std::cerr << "Unable to write package.json\n";
        return 1;
    }

    output << packageJson.dump(2) << '\n';
    return output ? 0 : 1;
}
