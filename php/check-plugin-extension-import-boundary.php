<?php
// abstraction-provenance: {"artifact_sha256": "88036de53a9c36b50a62a7dcecd9085a87b5c3a5bf79237026de287508d62364", "source_sha256": "d9b4e806d025bc9d96c1d35eaaa712797b2788ab6927208d35b4aae6eb4ee453", "target_language": "php"}
// check-plugin-extension-import-boundary.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . "/lib/bundled-plugin-paths.php";
require_once __DIR__ . "/lib/guard-inventory-utils.php";
require_once __DIR__ . "/lib/ts-guard-utils.php";

const BUNDLED_PLUGIN_PATH_PREFIX = \BUNDLED_PLUGIN_PATH_PREFIX;

$repoRoot = realpath(__DIR__ . "/..");
$scanRoots = resolveSourceRoots($repoRoot, ["src/plugins"]);
$baselinePath = $repoRoot . "/test/fixtures/plugin-extension-import-boundary-inventory.json";
$cachedInventoryPromise = null;
$cachedExpectedInventoryPromise = null;

$bundledWebSearchProviders = [
    "brave",
    "firecrawl",
    "gemini",
    "grok",
    "kimi",
    "perplexity",
];
$bundledWebSearchPluginIds = [
    "brave",
    "firecrawl",
    "google",
    "moonshot",
    "perplexity",
    "xai",
];

function compareEntries($left, $right) {
    $fileComparison = strcmp($left["file"], $right["file"]);
    if ($fileComparison !== 0) {
        return $fileComparison;
    }
    $lineComparison = $left["line"] - $right["line"];
    if ($lineComparison !== 0) {
        return $lineComparison;
    }
    $kindComparison = strcmp($left["kind"], $right["kind"]);
    if ($kindComparison !== 0) {
        return $kindComparison;
    }
    $specifierComparison = strcmp($left["specifier"], $right["specifier"]);
    if ($specifierComparison !== 0) {
        return $specifierComparison;
    }
    return strcmp($left["reason"], $right["reason"]);
}

function classifyResolvedExtensionReason($kind, $resolvedPath) {
    $verb = match ($kind) {
        "export" => "re-exports",
        "dynamic-import" => "dynamically imports",
        default => "imports",
    };
    if (preg_match('/^extensions\/[^\/]+\/src\//', $resolvedPath)) {
        return "$verb extension implementation from src/plugins";
    }
    if (preg_match('/^extensions\/[^\/]+\/index\.[^\/]+$/', $resolvedPath)) {
        return "$verb extension entrypoint from src/plugins";
    }
    return "$verb extension-owned file from src/plugins";
}

function pushEntry(&$entries, $entry) {
    $entries[] = $entry;
}

function scanImportBoundaryViolations($sourceFile, $filePath, $repoRoot) {
    $entries = [];
    $relativeFile = normalizeRepoPath($repoRoot, $filePath);

    visitModuleSpecifiers($sourceFile, function($specifierData) use (&$entries, $relativeFile, $filePath, $repoRoot) {
        $kind = $specifierData["kind"];
        $specifier = $specifierData["specifier"];
        $specifierNode = $specifierData["specifierNode"];
        
        $resolvedPath = resolveRepoSpecifier($repoRoot, $specifier, $filePath);
        if (!$resolvedPath || strpos($resolvedPath, BUNDLED_PLUGIN_PATH_PREFIX) !== 0) {
            return;
        }
        pushEntry($entries, [
            "file" => $relativeFile,
            "line" => toLine($specifierNode),
            "kind" => $kind,
            "specifier" => $specifier,
            "resolvedPath" => $resolvedPath,
            "reason" => classifyResolvedExtensionReason($kind, $resolvedPath),
        ]);
    });
    return $entries;
}

function scanWebSearchRegistrySmells($sourceFile, $filePath, $repoRoot) {
    $relativeFile = normalizeRepoPath($repoRoot, $filePath);
    if ($relativeFile !== "src/plugins/web-search-providers.ts") {
        return [];
    }

    $entries = [];
    $lines = explode("\n", $sourceFile->getFullText());
    foreach ($lines as $index => $line) {
        $lineNumber = $index + 1;

        if (strpos($line, "web-search-plugin-factory.js") !== false) {
            pushEntry($entries, [
                "file" => $relativeFile,
                "line" => $lineNumber,
                "kind" => "registry-smell",
                "specifier" => "../agents/tools/web-search-plugin-factory.js",
                "resolvedPath" => "src/agents/tools/web-search-plugin-factory.js",
                "reason" => "imports core-owned web search provider factory into plugin registry",
            ]);
        }

        if (preg_match('/pluginId:\s*"([^"]+)"/', $line, $pluginMatch) && in_array($pluginMatch[1], $GLOBALS["bundledWebSearchPluginIds"])) {
            pushEntry($entries, [
                "file" => $relativeFile,
                "line" => $lineNumber,
                "kind" => "registry-smell",
                "specifier" => $pluginMatch[1],
                "resolvedPath" => $relativeFile,
                "reason" => "hardcodes bundled web search plugin ownership in core registry",
            ]);
        }

        if (preg_match('/id:\s*"(brave|firecrawl|gemini|grok|kimi|perplexity)"/', $line, $providerMatch) && in_array($providerMatch[1], $GLOBALS["bundledWebSearchProviders"])) {
            pushEntry($entries, [
                "file" => $relativeFile,
                "line" => $lineNumber,
                "kind" => "registry-smell",
                "specifier" => $providerMatch[1],
                "resolvedPath" => $relativeFile,
                "reason" => "hardcodes bundled web search provider metadata in core registry",
            ]);
        }
    }

    return $entries;
}

function shouldSkipFile($filePath, $repoRoot) {
    $relativeFile = normalizeRepoPath($repoRoot, $filePath);
    return (
        $relativeFile === "src/plugins/bundled-web-search-registry.ts" ||
        strpos($relativeFile, "src/plugins/contracts/") === 0 ||
        preg_match('/^src\/plugins\/runtime\/runtime-[^\/]+-contract\.[cm]?[jt]s$/u', $relativeFile)
    );
}

function collectPluginExtensionImportBoundaryInventory($repoRoot, $scanRoots) {
    global $cachedInventoryPromise;
    if ($cachedInventoryPromise !== null) {
        return $cachedInventoryPromise;
    }

    try {
        $files = collectTypeScriptFilesFromRoots($scanRoots);
        $filteredFiles = array_filter($files, function($filePath) use ($repoRoot) {
            return !shouldSkipFile($filePath, $repoRoot);
        });
        usort($filteredFiles, function($left, $right) use ($repoRoot) {
            return strcmp(normalizeRepoPath($repoRoot, $left), normalizeRepoPath($repoRoot, $right));
        });

        $inventory = collectTypeScriptInventory([
            "files" => $filteredFiles,
            "compareEntries" => "compareEntries",
            "collectEntries" => function($sourceFile, $filePath) use ($repoRoot) {
                return array_merge(
                    scanImportBoundaryViolations($sourceFile, $filePath, $repoRoot),
                    scanWebSearchRegistrySmells($sourceFile, $filePath, $repoRoot)
                );
            },
        ]);
        $cachedInventoryPromise = $inventory;
        return $inventory;
    } catch (Exception $error) {
        $cachedInventoryPromise = null;
        throw $error;
    }
}

function readExpectedInventory($baselinePath) {
    global $cachedExpectedInventoryPromise;
    if ($cachedExpectedInventoryPromise !== null) {
        return $cachedExpectedInventoryPromise;
    }

    try {
        $contents = file_get_contents($baselinePath);
        $parsed = json_decode($contents, true);
        $cachedExpectedInventoryPromise = $parsed;
        return $parsed;
    } catch (Exception $error) {
        $cachedExpectedInventoryPromise = null;
        throw $error;
    }
}

function diffInventory($expected, $actual) {
    return diffInventoryEntries($expected, $actual, "compareEntries");
}

function formatInventoryHuman($inventory) {
    if (count($inventory) === 0) {
        return "Rule: src/plugins/** must not import bundled plugin files\nNo plugin import boundary violations found.";
    }

    $lines = [
        "Rule: src/plugins/** must not import bundled plugin files",
        "Plugin extension import boundary inventory:",
    ];
    $activeFile = "";
    foreach ($inventory as $entry) {
        if ($entry["file"] !== $activeFile) {
            $activeFile = $entry["file"];
            $lines[] = $activeFile;
        }
        $lines[] = "  - line {$entry["line"]} [{$entry["kind"]}] {$entry["reason"]}";
        $lines[] = "    specifier: {$entry["specifier"]}";
        $lines[] = "    resolved: {$entry["resolvedPath"]}";
    }
    return implode("\n", $lines);
}

function formatEntry($entry) {
    return "{$entry["file"]}:{$entry["line"]} [{$entry["kind"]}] {$entry["reason"]} ({$entry["specifier"]} -> {$entry["resolvedPath"]})";
}

function runPluginExtensionImportBoundaryCheck($argv, $io, $repoRoot, $scanRoots, $baselinePath) {
    return runBaselineInventoryCheck([
        "argv" => $argv ?? array_slice($GLOBALS["argv"], 2),
        "io" => $io,
        "collectActual" => function() use ($repoRoot, $scanRoots) {
            return collectPluginExtensionImportBoundaryInventory($repoRoot, $scanRoots);
        },
        "readExpected" => function() use ($baselinePath) {
            return readExpectedInventory($baselinePath);
        },
        "diffInventory" => "diffInventory",
        "formatInventoryHuman" => "formatInventoryHuman",
        "formatEntry" => "formatEntry",
    ]);
}

function main($argv, $io, $repoRoot, $scanRoots, $baselinePath) {
    $exitCode = runPluginExtensionImportBoundaryCheck($argv, $io, $repoRoot, $scanRoots, $baselinePath);
    if (!$io && $exitCode !== 0) {
        exit($exitCode);
    }
    return $exitCode;
}

if (basename(__FILE__) === basename($_SERVER["SCRIPT_NAME"])) {
    main(null, null, $repoRoot, $scanRoots, $baselinePath);
}
?>
