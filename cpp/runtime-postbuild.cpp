// abstraction-provenance: {"artifact_sha256": "b3f5ab112509b214416b4277de2abd9740b005ceceab2075c59f76d363960607", "source_sha256": "fd0e09df4d2dcc4aafd9784f264f0b9e5a046c02335886978c614026a9f3648c", "target_language": "cpp"}
// runtime-postbuild.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/runtime-postbuild.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <algorithm>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <locale>
#include <optional>
#include <regex>
#include <string>
#include <vector>

namespace runtime_postbuild {

namespace fs = std::filesystem;

struct StaticExtensionAsset {
    std::string src;
    std::string dest;
};

struct RuntimePostBuildParams {
    std::optional<fs::path> rootDir;
    std::optional<std::vector<StaticExtensionAsset>> assets;
    std::function<void(const std::string&)> warn;
};

const std::vector<StaticExtensionAsset> STATIC_EXTENSION_ASSETS = {
    {
        "extensions/acpx/src/runtime-internals/mcp-proxy.mjs",
        "dist/extensions/acpx/mcp-proxy.mjs",
    },
    {
        "extensions/diffs/assets/viewer-runtime.js",
        "dist/extensions/diffs/assets/viewer-runtime.js",
    },
};

const fs::path ROOT =
    fs::absolute(fs::path(__FILE__).parent_path().parent_path()).lexically_normal();

void copyPluginSdkRootAlias(const RuntimePostBuildParams& params);
void copyBundledPluginMetadata(const RuntimePostBuildParams& params);
void writeOfficialChannelCatalog(const RuntimePostBuildParams& params);
void stageBundledPluginRuntimeDeps(const RuntimePostBuildParams& params);
void stageBundledPluginRuntime(const RuntimePostBuildParams& params);

static void writeTextFileIfChanged(const fs::path& filePath, const std::string& text) {
    {
        std::ifstream input(filePath, std::ios::binary);
        if (input) {
            const std::string existing(
                (std::istreambuf_iterator<char>(input)),
                std::istreambuf_iterator<char>());
            if (existing == text) {
                return;
            }
        }
    }

    if (!filePath.parent_path().empty()) {
        fs::create_directories(filePath.parent_path());
    }

    std::ofstream output(filePath, std::ios::binary | std::ios::trunc);
    output.write(text.data(), static_cast<std::streamsize>(text.size()));
}

std::vector<std::string> listStaticExtensionAssetOutputs(
    const RuntimePostBuildParams& params = RuntimePostBuildParams{}) {
    const auto& assets = params.assets.value_or(STATIC_EXTENSION_ASSETS);
    std::vector<std::string> outputs;
    outputs.reserve(assets.size());

    for (const auto& asset : assets) {
        std::string dest = asset.dest;
        std::replace(dest.begin(), dest.end(), '\\', '/');
        outputs.push_back(std::move(dest));
    }

    const std::locale locale;
    const auto& collate = std::use_facet<std::collate<char>>(locale);
    std::sort(outputs.begin(), outputs.end(), [&collate](const std::string& left,
                                                         const std::string& right) {
        return collate.compare(
                   left.data(), left.data() + left.size(),
                   right.data(), right.data() + right.size()) < 0;
    });

    return outputs;
}

void copyStaticExtensionAssets(const RuntimePostBuildParams& params = RuntimePostBuildParams{}) {
    const fs::path rootDir = params.rootDir.value_or(ROOT);
    const auto& assets = params.assets.value_or(STATIC_EXTENSION_ASSETS);
    const auto warn = params.warn ? params.warn : [](const std::string& message) {
        std::cerr << message << '\n';
    };

    for (const auto& asset : assets) {
        const fs::path srcPath = rootDir / fs::path(asset.src);
        const fs::path destPath = rootDir / fs::path(asset.dest);

        if (fs::exists(srcPath)) {
            if (!destPath.parent_path().empty()) {
                fs::create_directories(destPath.parent_path());
            }
            fs::copy_file(srcPath, destPath, fs::copy_options::overwrite_existing);
        } else {
            warn("[runtime-postbuild] static asset not found, skipping: " + asset.src);
        }
    }
}

void writeStableRootRuntimeAliases(const RuntimePostBuildParams& params = RuntimePostBuildParams{}) {
    const fs::path rootDir = params.rootDir.value_or(ROOT);
    const fs::path distDir = rootDir / "dist";
    const std::regex aliasPattern(
        R"(^(.+\.(?:runtime|contract))-[A-Za-z0-9_-]+\.js$)");

    std::vector<fs::directory_entry> entries;
    try {
        for (const auto& entry : fs::directory_iterator(distDir)) {
            entries.push_back(entry);
        }
    } catch (...) {
        return;
    }

    for (const auto& entry : entries) {
        std::error_code error;
        if (!entry.is_regular_file(error) || error) {
            continue;
        }

        const std::string name = entry.path().filename().string();
        std::smatch match;
        if (!std::regex_match(name, match, aliasPattern) || match.size() < 2) {
            continue;
        }

        const fs::path aliasPath = distDir / (match[1].str() + ".js");
        writeTextFileIfChanged(aliasPath, "export * from \"./" + name + "\";\n");
    }
}

void runRuntimePostBuild(const RuntimePostBuildParams& params = RuntimePostBuildParams{}) {
    copyPluginSdkRootAlias(params);
    copyBundledPluginMetadata(params);
    writeOfficialChannelCatalog(params);
    stageBundledPluginRuntimeDeps(params);
    stageBundledPluginRuntime(params);
    writeStableRootRuntimeAliases(params);
    copyStaticExtensionAssets(params);
}

}  // namespace runtime_postbuild

int main() {
    runtime_postbuild::runRuntimePostBuild();
    return 0;
}
