<?php
// abstraction-provenance: {"artifact_sha256": "06931f346f88b0a6eecdff027e9786ca79d622252df06ab01b7533603e68c930", "source_sha256": "43893da7a369d263cc790a04340e3ed1d70cb88ee6d81cdd172ddcdedb8ac1d2", "target_language": "php"}
// check-src-extension-import-boundary.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-src-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . "/lib/bundled-plugin-paths.php";
require_once __DIR__ . "/lib/guard-inventory-utils.php";
require_once __DIR__ . "/lib/ts-guard-utils.php";

const REPO_ROOT = __DIR__ . "/..";
const SCAN_ROOTS = resolveSourceRoots(REPO_ROOT, ["src"]);
$cachedInventoryPromise = null;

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
    
    return strcmp($left["specifier"], $right["specifier"]);
}

function classifyResolvedExtensionReason($kind) {
    $verb = "";
    switch ($kind) {
        case "export":
            $verb = "re-exports";
            break;
        case "dynamic-import":
            $verb = "dynamically imports";
            break;
        default:
            $verb = "imports";
            break;
    }
    return "$verb bundled plugin file from src boundary";
}

function shouldSkipFile($filePath) {
    $relativeFile = normalizeRepoPath(REPO_ROOT, $filePath);
    return str_ends_with($relativeFile, ".test.ts") ||
           str_ends_with($relativeFile, ".test.tsx") ||
           str_ends_with($relativeFile, ".e2e.test.ts") ||
           str_ends_with($relativeFile, ".e2e.test.tsx");
}

function shouldParseSource($source) {
    return strpos($source, BUNDLED_PLUGIN_PATH_PREFIX) !== false;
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

function collectSrcExtensionImportBoundaryInventory() {
    global $cachedInventoryPromise;
    
    if ($cachedInventoryPromise !== null) {
        return $cachedInventoryPromise;
    }
    
    $files = collectTypeScriptFilesFromRoots(SCAN_ROOTS);
    $files = array_filter($files, function($filePath) {
        return !shouldSkipFile($filePath);
    });
    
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
        return "Rule: production src/** must not import bundled plugin files\nNo src import boundary violations found.";
    }
    
    $lines = [
        "Rule: production src/** must not import bundled plugin files",
        "Src extension import boundary inventory:"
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

function main($argv = [], $io = null) {
    if ($io === null) {
        $io = ["stdout" => STDOUT, "stderr" => STDERR];
    }
    
    $json = in_array("--json", $argv);
    $inventory = collectSrcExtensionImportBoundaryInventory();
    
    if ($json) {
        fwrite($io["stdout"], json_encode($inventory, JSON_PRETTY_PRINT) . "\n");
    } else {
        fwrite($io["stdout"], formatInventoryHuman($inventory) . "\n");
        $message = count($inventory) === 0 ? "Boundary is clean." : "Boundary has violations.";
        fwrite($io["stdout"], $message . "\n");
    }
    
    return count($inventory) === 0 ? 0 : 1;
}

if (basename(__FILE__) === basename($_SERVER["SCRIPT_NAME"])) {
    exit(main(array_slice($argv, 1)));
}
?>
