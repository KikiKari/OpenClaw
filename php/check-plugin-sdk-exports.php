<?php
// abstraction-provenance: {"artifact_sha256": "77056c9014fc6364f118380edbd8a205bf1835c14eb1599f3f44a1fece605617", "source_sha256": "0c549653d85cf2b19a726227a8686244710c20aeda9967f5647915667bbe0712", "target_language": "php"}
// check-plugin-sdk-exports.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
/**
 * Verifies that the root plugin-sdk runtime surface is present in the compiled
 * dist output.
 *
 * Run after `pnpm build` to catch missing root exports or leaked repo-only type
 * aliases before release.
 */

// Import pluginSdkSubpaths from lib/plugin-sdk-entries.php
require_once __DIR__ . "/lib/plugin-sdk-entries.php";

$distFile = __DIR__ . "/../dist/plugin-sdk/index.js";
if (!file_exists($distFile)) {
    fwrite(STDERR, "ERROR: dist/plugin-sdk/index.js not found. Run `pnpm build` first.\n");
    exit(1);
}

$content = file_get_contents($distFile);

// Extract the final export statement from the compiled output.
// tsdown/rolldown emits a single `export { ... }` at the end of the file.
if (!preg_match('/export\s*\{([^}]+)\}\s*;?\s*$/', $content, $exportMatch)) {
    fwrite(STDERR, "ERROR: Could not find export statement in dist/plugin-sdk/index.js\n");
    exit(1);
}

$exportedNames = array_filter(array_map(function ($s) {
    // Handle `foo as bar` aliases — the exported name is the `bar` part
    $parts = preg_split('/\s+as\s+/', trim($s));
    return trim(end($parts));
}, explode(",", $exportMatch[1])));

$exportSet = array_flip($exportedNames);

$requiredRuntimeShimEntries = ["compat.js", "root-alias.cjs"];

// The root plugin-sdk entry intentionally stays tiny. Keep this list aligned
// with src/plugin-sdk/index.ts runtime exports.
$requiredExports = [
    "emptyPluginConfigSchema",
    "onDiagnosticEvent",
    "registerContextEngine",
    "delegateCompactionToRuntime",
];

$missing = 0;
foreach ($requiredExports as $name) {
    if (!isset($exportSet[$name])) {
        fwrite(STDERR, "MISSING EXPORT: $name\n");
        $missing += 1;
    }
}

foreach ($pluginSdkSubpaths as $entry) {
    $jsPath = __DIR__ . "/../dist/plugin-sdk/" . $entry . ".js";
    $dtsPath = __DIR__ . "/../dist/plugin-sdk/" . $entry . ".d.ts";
    if (!file_exists($jsPath)) {
        fwrite(STDERR, "MISSING SUBPATH JS: dist/plugin-sdk/" . $entry . ".js\n");
        $missing += 1;
    }
    if (!file_exists($dtsPath)) {
        fwrite(STDERR, "MISSING SUBPATH DTS: dist/plugin-sdk/" . $entry . ".d.ts\n");
        $missing += 1;
    }
}

foreach ($requiredRuntimeShimEntries as $entry) {
    $shimPath = __DIR__ . "/../dist/plugin-sdk/" . $entry;
    if (!file_exists($shimPath)) {
        fwrite(STDERR, "MISSING RUNTIME SHIM: dist/plugin-sdk/" . $entry . "\n");
        $missing += 1;
    }
}

if ($missing > 0) {
    fwrite(STDERR, "\nERROR: $missing required plugin-sdk artifact(s) missing (named exports or subpath files).\n");
    fwrite(STDERR, "This will break published plugin-sdk artifacts.\n");
    fwrite(STDERR, "Check src/plugin-sdk/index.ts, generated d.ts rewrites, subpath entries, and rebuild.\n");
    exit(1);
}

echo "OK: All " . count($requiredExports) . " required plugin-sdk exports verified.\n";
