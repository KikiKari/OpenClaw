// abstraction-provenance: {"artifact_sha256": "d5f5e4dcc2fe7bfc50cc912d6175ca9e04b931c8da4d35a74afb12bae73f45ba", "source_sha256": "dc65d4759ce1efe8d0c6f037b64d65c1aa1f73b83a3cd928ceebdaf24ed53da6", "target_language": "cpp"}
// stage-bundled-plugin-runtime.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/stage-bundled-plugin-runtime.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

#include <filesystem>
#include <fstream>
#include <iostream>
#include <optional>
#include <string>
#include <system_error>
#include <vector>

namespace fs = std::filesystem;

struct StageBundledPluginRuntimeParams {
    std::optional<fs::path> cwd;
    std::optional<fs::path> repoRoot;
};

static void removePathIfExists(const fs::path& path) {
    std::error_code ec;
    fs::remove_all(path, ec);
    if (ec) {
        throw fs::filesystem_error("Failed to remove path", path, ec);
    }
}

static std::string toForwardSlashes(std::string value) {
    for (char& ch : value) {
        if (ch == '\\') {
            ch = '/';
        }
    }
    return value;
}

static fs::path absoluteNormalized(const fs::path& path) {
    return fs::absolute(path).lexically_normal();
}

static fs::path relativeSymlinkTarget(const fs::path& sourcePath, const fs::path& targetPath) {
    const fs::path source = absoluteNormalized(sourcePath);
    const fs::path targetParent = absoluteNormalized(targetPath.parent_path());
    const fs::path relative = source.lexically_relative(targetParent);
    return relative.empty() ? fs::path(".") : relative;
}

static bool shouldFallbackToCopy(const std::error_code& error) {
#ifdef _WIN32
    return error == std::errc::permission_denied ||
           error == std::errc::invalid_argument ||
           error == std::errc::io_error;
#else
    (void)error;
    return false;
#endif
}

static void copyPathFallback(const fs::path& sourcePath, const fs::path& targetPath) {
    removePathIfExists(targetPath);

    const fs::file_status status = fs::status(sourcePath);
    fs::create_directories(targetPath.parent_path());

    if (fs::is_directory(status)) {
        fs::copy(sourcePath, targetPath, fs::copy_options::recursive);
        return;
    }

    fs::copy_file(sourcePath, targetPath);
}

static bool isAlreadyExistsError(const std::error_code& error) {
    return error == std::errc::file_exists ||
           error == std::errc::directory_not_empty;
}

static bool isSymbolicLinkWithTarget(const fs::path& targetPath,
                                     const fs::path& targetValue) {
    std::error_code ec;
    const fs::file_status status = fs::symlink_status(targetPath, ec);
    if (ec || !fs::is_symlink(status)) {
        return false;
    }

    const fs::path currentTarget = fs::read_symlink(targetPath, ec);
    return !ec && currentTarget == targetValue;
}

static void createSymlink(const fs::path& targetValue,
                          const fs::path& targetPath,
                          bool directorySymlink) {
    if (directorySymlink) {
        fs::create_directory_symlink(targetValue, targetPath);
    } else {
        fs::create_symlink(targetValue, targetPath);
    }
}

static void ensureSymlink(const fs::path& targetValue,
                          const fs::path& targetPath,
                          bool directorySymlink,
                          const std::optional<fs::path>& fallbackSourcePath) {
    std::error_code ec;
    if (directorySymlink) {
        fs::create_directory_symlink(targetValue, targetPath, ec);
    } else {
        fs::create_symlink(targetValue, targetPath, ec);
    }

    if (!ec) {
        return;
    }

    if (fallbackSourcePath && shouldFallbackToCopy(ec)) {
        copyPathFallback(*fallbackSourcePath, targetPath);
        return;
    }

    if (!isAlreadyExistsError(ec)) {
        throw fs::filesystem_error("Failed to create symbolic link",
                                   targetPath, ec);
    }

    if (isSymbolicLinkWithTarget(targetPath, targetValue)) {
        return;
    }

    removePathIfExists(targetPath);

    try {
        createSymlink(targetValue, targetPath, directorySymlink);
    } catch (const fs::filesystem_error& error) {
        if (fallbackSourcePath && shouldFallbackToCopy(error.code())) {
            copyPathFallback(*fallbackSourcePath, targetPath);
            return;
        }
        throw;
    }
}

static void symlinkPath(const fs::path& sourcePath,
                        const fs::path& targetPath,
                        bool directorySymlink) {
    ensureSymlink(relativeSymlinkTarget(sourcePath, targetPath),
                  targetPath,
                  directorySymlink,
                  sourcePath);
}

static bool shouldWrapRuntimeJsFile(const fs::path& sourcePath) {
    return sourcePath.extension() == ".js";
}

static bool endsWith(const std::string& value, const std::string& suffix) {
    return value.size() >= suffix.size() &&
           value.compare(value.size() - suffix.size(), suffix.size(), suffix) == 0;
}

static bool shouldCopyRuntimeFile(const fs::path& sourcePath) {
    const std::string relativePath = toForwardSlashes(sourcePath.string());
    return endsWith(relativePath, "/package.json") ||
           endsWith(relativePath, "/openclaw.plugin.json") ||
           endsWith(relativePath, "/.codex-plugin/plugin.json") ||
           endsWith(relativePath, "/.claude-plugin/plugin.json") ||
           endsWith(relativePath, "/.cursor-plugin/plugin.json") ||
           endsWith(relativePath, "/SKILL.md");
}

static std::string jsonQuote(const std::string& value) {
    std::string result = "\"";
    for (unsigned char ch : value) {
        switch (ch) {
            case '"': result += "\\\""; break;
            case '\\': result += "\\\\"; break;
            case '\b': result += "\\b"; break;
            case '\f': result += "\\f"; break;
            case '\n': result += "\\n"; break;
            case '\r': result += "\\r"; break;
            case '\t': result += "\\t"; break;
            default:
                if (ch < 0x20) {
                    static const char hex[] = "0123456789abcdef";
                    result += "\\u00";
                    result += hex[(ch >> 4) & 0x0f];
                    result += hex[ch & 0x0f];
                } else {
                    result += static_cast<char>(ch);
                }
        }
    }
    result += '"';
    return result;
}

static void writeRuntimeModuleWrapper(const fs::path& sourcePath,
                                      const fs::path& targetPath) {
    std::string specifier =
        toForwardSlashes(relativeSymlinkTarget(sourcePath, targetPath).string());
    if (specifier.empty() || specifier.front() != '.') {
        specifier = "./" + specifier;
    }

    const std::string quotedSpecifier = jsonQuote(specifier);
    std::ofstream output(targetPath, std::ios::binary);
    if (!output) {
        throw fs::filesystem_error("Failed to write runtime module wrapper",
                                   targetPath,
                                   std::make_error_code(std::errc::io_error));
    }

    output << "export * from " << quotedSpecifier << ";\n"
           << "import * as module from " << quotedSpecifier << ";\n"
           << "export default module.default;\n\n";

    if (!output) {
        throw fs::filesystem_error("Failed to write runtime module wrapper",
                                   targetPath,
                                   std::make_error_code(std::errc::io_error));
    }
}

static void stagePluginRuntimeOverlay(const fs::path& sourceDir,
                                      const fs::path& targetDir) {
    fs::create_directories(targetDir);

    for (const fs::directory_entry& entry : fs::directory_iterator(sourceDir)) {
        const std::string name = entry.path().filename().string();
        if (name == "node_modules") {
            continue;
        }

        const fs::path sourcePath = entry.path();
        const fs::path targetPath = targetDir / entry.path().filename();
        const fs::file_status status = entry.symlink_status();

        if (fs::is_directory(status)) {
            stagePluginRuntimeOverlay(sourcePath, targetPath);
            continue;
        }

        if (fs::is_symlink(status)) {
            const fs::path linkTarget = fs::read_symlink(sourcePath);
            ensureSymlink(linkTarget, targetPath, false, sourcePath);
            continue;
        }

        if (!fs::is_regular_file(status)) {
            continue;
        }

        if (shouldWrapRuntimeJsFile(sourcePath)) {
            writeRuntimeModuleWrapper(sourcePath, targetPath);
            continue;
        }

        if (shouldCopyRuntimeFile(sourcePath)) {
            fs::copy_file(sourcePath, targetPath);
            continue;
        }

        symlinkPath(sourcePath, targetPath, false);
    }
}

static void linkPluginNodeModules(const fs::path& runtimePluginDir,
                                  const fs::path& sourcePluginNodeModulesDir) {
    const fs::path runtimeNodeModulesDir = runtimePluginDir / "node_modules";
    removePathIfExists(runtimeNodeModulesDir);

    if (!fs::exists(sourcePluginNodeModulesDir)) {
        return;
    }

#ifdef _WIN32
    constexpr bool directorySymlink = true;
#else
    constexpr bool directorySymlink = true;
#endif

    ensureSymlink(sourcePluginNodeModulesDir,
                  runtimeNodeModulesDir,
                  directorySymlink,
                  sourcePluginNodeModulesDir);
}

void stageBundledPluginRuntime(
    const StageBundledPluginRuntimeParams& params = StageBundledPluginRuntimeParams{}) {
    fs::path repoRoot;
    if (params.cwd) {
        repoRoot = *params.cwd;
    } else if (params.repoRoot) {
        repoRoot = *params.repoRoot;
    } else {
        repoRoot = fs::current_path();
    }

    const fs::path distRoot = repoRoot / "dist";
    const fs::path runtimeRoot = repoRoot / "dist-runtime";
    const fs::path distExtensionsRoot = distRoot / "extensions";
    const fs::path runtimeExtensionsRoot = runtimeRoot / "extensions";

    if (!fs::exists(distExtensionsRoot)) {
        removePathIfExists(runtimeRoot);
        return;
    }

    removePathIfExists(runtimeRoot);
    fs::create_directories(runtimeExtensionsRoot);

    for (const fs::directory_entry& entry : fs::directory_iterator(distExtensionsRoot)) {
        if (!entry.is_directory()) {
            continue;
        }

        const fs::path distPluginDir = entry.path();
        const fs::path runtimePluginDir =
            runtimeExtensionsRoot / entry.path().filename();
        const fs::path distPluginNodeModulesDir =
            distPluginDir / "node_modules";

        stagePluginRuntimeOverlay(distPluginDir, runtimePluginDir);
        linkPluginNodeModules(runtimePluginDir, distPluginNodeModulesDir);
    }
}

int main() {
    stageBundledPluginRuntime();
    return 0;
}
