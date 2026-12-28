// abstraction-provenance: {"artifact_sha256": "473ae002a0270151aaed1eec2cd043dd7bacf46bb3e935fb87914bca3f0984fc", "source_sha256": "13d5446c5e30146c4173cad6e5ecff0482c7febec4cd8586ae04dff1eaf2417b", "target_language": "cpp"}
// extension-source-classifier.mjs — portiert nach cpp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/extension-source-classifier.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

#include <regex>
#include <string>

struct ExtensionSourceClassification {
    std::string normalizedPath;
    bool isCodeFile;
    bool isRuntimeApiBarrel;
    bool isPublicApiBarrel;
    bool isTestLike;
    bool isInfraArtifact;
    bool isProductionSource;
};

std::string normalizeExtensionSourcePath(const std::string& filePath) {
    std::string normalizedPath = filePath;
    for (char& character : normalizedPath) {
        if (character == '\\') {
            character = '/';
        }
    }
    return normalizedPath;
}

ExtensionSourceClassification classifyBundledExtensionSourcePath(
    const std::string& filePath
) {
    static const std::regex codeFileRe(R"(\.(?:[cm]?ts|[cm]?js|tsx|jsx)$)");
    static const std::regex declarationFileRe(R"(\.d\.ts$)");
    static const std::regex runtimeApiBarrelRe(
        R"((^|/)runtime-api\.(?:[cm]?ts|[cm]?js|tsx|jsx)$)"
    );
    static const std::regex publicApiBarrelRe(
        R"((^|/)api\.(?:[cm]?ts|[cm]?js|tsx|jsx)$)"
    );
    static const std::regex testLikeSegmentRe(
        R"((^|/)(?:__tests__|fixtures|test|tests|test-fixtures|test-support|test-utils)(?:/|$))"
    );
    static const std::regex testLikeFilenameRe(
        R"((^|/)[^/]*test-(?:support|helpers|fixtures|harness)\.(?:[cm]?ts|[cm]?js|tsx|jsx)$)"
    );
    static const std::regex testSharedFilenameRe(
        R"((^|/)[^/]*\.test-[^/]*\.(?:[cm]?ts|[cm]?js|tsx|jsx)$)"
    );
    static const std::regex testCanaryFilenameRe(
        R"((^|/)__rootdir_boundary_canary__\.(?:[cm]?ts|[cm]?js|tsx|jsx)$)"
    );
    static const std::regex snapshotFileRe(R"(\.snap$)");
    static const std::regex suffixSkipRe(R"(\.(?:test|spec|fixture)\.)");
    static const std::regex infraDirRe(
        R"((^|/)(?:coverage|dist|node_modules)(?:/|$))"
    );
    static const std::regex infraNameRe(
        R"((test-harness|test-support|test-helpers|test-fixtures))"
    );

    const std::string normalizedPath = normalizeExtensionSourcePath(filePath);
    const bool isCodeFile =
        std::regex_search(normalizedPath, codeFileRe) &&
        !std::regex_search(normalizedPath, declarationFileRe);
    const bool isRuntimeApiBarrel =
        std::regex_search(normalizedPath, runtimeApiBarrelRe);
    const bool isPublicApiBarrel =
        std::regex_search(normalizedPath, publicApiBarrelRe);
    const bool isTestLike =
        std::regex_search(normalizedPath, testLikeSegmentRe) ||
        std::regex_search(normalizedPath, testLikeFilenameRe) ||
        std::regex_search(normalizedPath, testSharedFilenameRe) ||
        std::regex_search(normalizedPath, testCanaryFilenameRe) ||
        std::regex_search(normalizedPath, suffixSkipRe) ||
        std::regex_search(normalizedPath, snapshotFileRe) ||
        std::regex_search(normalizedPath, infraNameRe);
    const bool isInfraArtifact =
        std::regex_search(normalizedPath, infraDirRe);

    return {
        normalizedPath,
        isCodeFile,
        isRuntimeApiBarrel,
        isPublicApiBarrel,
        isTestLike,
        isInfraArtifact,
        isCodeFile && !isRuntimeApiBarrel && !isTestLike && !isInfraArtifact
    };
}
