<?php
// abstraction-provenance: {"artifact_sha256": "bf9ee3b96c9cab7dbee1a4f82d1407d636f0a6b890d1703d68e2c88f5f5858df", "source_sha256": "36769f4d9068a7dcc3e9eadc13797e636b9ff8e95177f59ed474f4c15952f4db", "target_language": "php"}
// check-sdk-package-extension-import-boundary.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-sdk-package-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . "/lib/bundled-plugin-paths.php";
require_once __DIR__ . "/lib/guard-inventory-utils.php";
require_once __DIR__ . "/lib/ts-guard-utils.php";

const REPO_ROOT = __DIR__ . "/..";
const SCAN_ROOTS = ["src/plugin-sdk", "packages"];
$scanRootPaths = array_map(fn($root) => REPO_ROOT . "/" . $root, SCAN_ROOTS);
$cachedInventoryPromise = null;

function compareEntries($left, $right) {
    $fileComparison = strcmp($left["file"], $right["file"]);
    if ($fileComparison !== 0) return $fileComparison;
    
    $lineComparison = $left["line"] - $right["line"];
    if ($lineComparison !== 0) return $lineComparison;
    
    $kindComparison = strcmp($left["kind"], $right["kind"]);
    if ($kindComparison !== 0) return $kindComparison;
    
    $specifierComparison = strcmp($left["specifier"], $right["specifier"]);
    if ($specifierComparison !== 0) return $specifierComparison;
    
    return strcmp($left["reason"], $right["reason"]);
}

function classifyResolvedExtensionReason($kind) {
    $verb = match($kind) {
        "export" => "re-exports",
        "dynamic-import" => "dynamically imports",
        default => "imports"
    };
    return "$verb bundled plugin file from sdk/package boundary";
}

function shouldSkipFile($filePath) {
    $relativeFile = normalizeRepoPath(REPO_ROOT, $filePath);
    return str_starts_with($relativeFile, "packages/plugin-sdk/dist/");
}

function shouldParseSource($source) {
    return str_contains($source, BUNDLED_PLUGIN_PATH_PREFIX);
}

function scanImportBoundaryViolations($sourceFile, $filePath) {
    $entries = [];
    $relativeFile = normalizeRepoPath(REPO_ROOT, $filePath);

    visitModuleSpecifiers($sourceFile, function($data) use (&$entries, $relativeFile, $filePath) {
        $kind = $data["kind"];
        $specifier = $data["specifier"];
        $specifierNode = $data["specifierNode"];
        
        $resolvedPath = resolveRepoSpecifier(REPO_ROOT, $specifier, $filePath);
        if (!$resolvedPath || !str_starts_with($resolvedPath, BUNDLED_PLUGIN_PATH_PREFIX)) {
            return;
        }
        
        $entries[] = [
            "file" => $relativeFile,
            "line" => toLine($sourceFile, $specifierNode),
            "kind" => $kind,
            "specifier" => $specifier,
            "resolvedPath" => $resolvedPath,
            "reason" => classifyResolvedExtensionReason($kind)
        ];
    });

    return $entries;
}

function collectSdkPackageExtensionImportBoundaryInventory() {
    global $cachedInventoryPromise, $scanRootPaths;
    
    if ($cachedInventoryPromise) {
        return $cachedInventoryPromise;
    }

    $files = collectTypeScriptFilesFromRoots($scanRootPaths);
    $files = array_filter($files, fn($filePath) => !shouldSkipFile($filePath));
    
    usort($files, function($left, $right) {
        return strcmp(normalizeRepoPath(REPO_ROOT, $left), normalizeRepoPath(REPO_ROOT, $right));
    });
    
    $inventory = collectTypeScriptInventory([
        "files" => $files,
        "compareEntries" => "compareEntries",
        "collectEntries" => function($sourceFile, $filePath) {
            return scanImportBoundaryViolations($sourceFile, $filePath);
        },
        "shouldParseSource" => "shouldParseSource"
    ]);
    
    $cachedInventoryPromise = $inventory;
    return $inventory;
}

function formatInventoryHuman($inventory) {
    if (count($inventory) === 0) {
        return "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files\nNo sdk/package import boundary violations found.";
    }

    $lines = [
        "Rule: src/plugin-sdk/** and packages/** must not import bundled plugin files",
        "SDK/package extension import boundary inventory:"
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

function main($argv = null, $io = null) {
    if ($argv === null) {
        $argv = array_slice($GLOBALS['argv'], 1);
    }
    
    if ($io === null) {
        $io = ["stdout" => STDOUT, "stderr" => STDERR];
    }
    
    $json = in_array("--json", $argv);
    $inventory = collectSdkPackageExtensionImportBoundaryInventory();

    if ($json) {
        fwrite($io["stdout"], json_encode($inventory, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n");
    } else {
        fwrite($io["stdout"], formatInventoryHuman($inventory) . "\n");
        $message = count($inventory) === 0 ? "Boundary is clean." : "Boundary has violations.";
        fwrite($io["stdout"], $message . "\n");
    }

    return count($inventory) === 0 ? 0 : 1;
}

if (basename(__FILE__) === basename($_SERVER['SCRIPT_NAME'])) {
    exit(main());
}
?>
