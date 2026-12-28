// abstraction-provenance: {"artifact_sha256": "19f9b5c8315d97ac5603214119d8273ab7db632b5ac345c5ec59fa849854e30e", "source_sha256": "13d5446c5e30146c4173cad6e5ecff0482c7febec4cd8586ae04dff1eaf2417b", "target_language": "fsharp"}
// extension-source-classifier.mjs — portiert nach fsharp
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/extension-source-classifier.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

module ExtensionSourceClassifier

open System.Text.RegularExpressions

type Classification =
    {
        normalizedPath: string
        isCodeFile: bool
        isRuntimeApiBarrel: bool
        isPublicApiBarrel: bool
        isTestLike: bool
        isInfraArtifact: bool
        isProductionSource: bool
    }

let private codeFileRegex = Regex(@"\.(?:[cm]?ts|[cm]?js|tsx|jsx)$")
let private declarationFileRegex = Regex(@"\.d\.ts$")
let private runtimeApiBarrelRegex = Regex(@"(^|/)runtime-api\.(?:[cm]?ts|[cm]?js|tsx|jsx)$")
let private publicApiBarrelRegex = Regex(@"(^|/)api\.(?:[cm]?ts|[cm]?js|tsx|jsx)$")
let private testLikeSegmentRegex =
    Regex(@"(^|/)(?:__tests__|fixtures|test|tests|test-fixtures|test-support|test-utils)(?:/|$)")
let private testLikeFilenameRegex =
    Regex(@"(^|/)[^/]*test-(?:support|helpers|fixtures|harness)\.(?:[cm]?ts|[cm]?js|tsx|jsx)$")
let private testSharedFilenameRegex =
    Regex(@"(^|/)[^/]*\.test-[^/]*\.(?:[cm]?ts|[cm]?js|tsx|jsx)$")
let private testCanaryFilenameRegex =
    Regex(@"(^|/)__rootdir_boundary_canary__\.(?:[cm]?ts|[cm]?js|tsx|jsx)$")
let private snapshotFileRegex = Regex(@"\.snap$")
let private suffixSkipRegex = Regex(@"\.(?:test|spec|fixture)\.")
let private infraDirRegex = Regex(@"(^|/)(?:coverage|dist|node_modules)(?:/|$)")
let private infraNameRegex = Regex(@"(test-harness|test-support|test-helpers|test-fixtures)")

let normalizeExtensionSourcePath (filePath: string) =
    filePath.Replace("\\", "/")

let classifyBundledExtensionSourcePath (filePath: string) =
    let normalizedPath = normalizeExtensionSourcePath filePath
    let isCodeFile =
        codeFileRegex.IsMatch(normalizedPath)
        && not (declarationFileRegex.IsMatch(normalizedPath))
    let isRuntimeApiBarrel = runtimeApiBarrelRegex.IsMatch(normalizedPath)
    let isPublicApiBarrel = publicApiBarrelRegex.IsMatch(normalizedPath)
    let isTestLike =
        testLikeSegmentRegex.IsMatch(normalizedPath)
        || testLikeFilenameRegex.IsMatch(normalizedPath)
        || testSharedFilenameRegex.IsMatch(normalizedPath)
        || testCanaryFilenameRegex.IsMatch(normalizedPath)
        || suffixSkipRegex.IsMatch(normalizedPath)
        || snapshotFileRegex.IsMatch(normalizedPath)
        || infraNameRegex.IsMatch(normalizedPath)
    let isInfraArtifact = infraDirRegex.IsMatch(normalizedPath)

    {
        normalizedPath = normalizedPath
        isCodeFile = isCodeFile
        isRuntimeApiBarrel = isRuntimeApiBarrel
        isPublicApiBarrel = isPublicApiBarrel
        isTestLike = isTestLike
        isInfraArtifact = isInfraArtifact
        isProductionSource =
            isCodeFile && not isRuntimeApiBarrel && not isTestLike && not isInfraArtifact
    }
