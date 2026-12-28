<?php
// abstraction-provenance: {"artifact_sha256": "ce61fdb048cea91f9e99f6a7a0277cb600865e5a44fae8655146c43b8b8ddb8e", "source_sha256": "13d5446c5e30146c4173cad6e5ecff0482c7febec4cd8586ae04dff1eaf2417b", "target_language": "php"}
// extension-source-classifier.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/extension-source-classifier.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
const CODE_FILE_RE = '~\.(?:[cm]?ts|[cm]?js|tsx|jsx)$~u';
const DECLARATION_FILE_RE = '~\.d\.ts$~u';
const RUNTIME_API_BARREL_RE = '~(^|/)runtime-api\.(?:[cm]?ts|[cm]?js|tsx|jsx)$~u';
const PUBLIC_API_BARREL_RE = '~(^|/)api\.(?:[cm]?ts|[cm]?js|tsx|jsx)$~u';
const TEST_LIKE_SEGMENT_RE = '~(^|/)(?:__tests__|fixtures|test|tests|test-fixtures|test-support|test-utils)(?:/|$)~u';
const TEST_LIKE_FILENAME_RE = '~(^|/)[^/]*test-(?:support|helpers|fixtures|harness)\.(?:[cm]?ts|[cm]?js|tsx|jsx)$~u';
const TEST_SHARED_FILENAME_RE = '~(^|/)[^/]*\.test-[^/]*\.(?:[cm]?ts|[cm]?js|tsx|jsx)$~u';
const TEST_CANARY_FILENAME_RE = '~(^|/)__rootdir_boundary_canary__\.(?:[cm]?ts|[cm]?js|tsx|jsx)$~u';
const SNAPSHOT_FILE_RE = '~\.snap$~u';
const SUFFIX_SKIP_RE = '~\.(?:test|spec|fixture)\.~u';
const INFRA_DIR_RE = '~(^|/)(?:coverage|dist|node_modules)(?:/|$)~u';
const INFRA_NAME_RE = '~(test-harness|test-support|test-helpers|test-fixtures)~u';

function normalizeExtensionSourcePath(string $filePath): string
{
    return str_replace('\\', '/', $filePath);
}

function classifyBundledExtensionSourcePath(string $filePath): array
{
    $normalizedPath = normalizeExtensionSourcePath($filePath);
    $isCodeFile = preg_match(CODE_FILE_RE, $normalizedPath) === 1
        && preg_match(DECLARATION_FILE_RE, $normalizedPath) !== 1;
    $isRuntimeApiBarrel = preg_match(RUNTIME_API_BARREL_RE, $normalizedPath) === 1;
    $isPublicApiBarrel = preg_match(PUBLIC_API_BARREL_RE, $normalizedPath) === 1;
    $isTestLike = preg_match(TEST_LIKE_SEGMENT_RE, $normalizedPath) === 1
        || preg_match(TEST_LIKE_FILENAME_RE, $normalizedPath) === 1
        || preg_match(TEST_SHARED_FILENAME_RE, $normalizedPath) === 1
        || preg_match(TEST_CANARY_FILENAME_RE, $normalizedPath) === 1
        || preg_match(SUFFIX_SKIP_RE, $normalizedPath) === 1
        || preg_match(SNAPSHOT_FILE_RE, $normalizedPath) === 1
        || preg_match(INFRA_NAME_RE, $normalizedPath) === 1;
    $isInfraArtifact = preg_match(INFRA_DIR_RE, $normalizedPath) === 1;

    return [
        'normalizedPath' => $normalizedPath,
        'isCodeFile' => $isCodeFile,
        'isRuntimeApiBarrel' => $isRuntimeApiBarrel,
        'isPublicApiBarrel' => $isPublicApiBarrel,
        'isTestLike' => $isTestLike,
        'isInfraArtifact' => $isInfraArtifact,
        'isProductionSource' => $isCodeFile && !$isRuntimeApiBarrel && !$isTestLike && !$isInfraArtifact,
    ];
}
