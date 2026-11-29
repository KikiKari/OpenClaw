<?php
// abstraction-provenance: {"artifact_sha256": "b5d7cdebd0de490ea327ff216f33c5a78757ef495f791142a2879c511174737e", "source_sha256": "a2bb6cadad0221dc458ec39d8757c24436eae2b030a5fe4dab46372ffa53b9fb", "target_language": "php"}
// check-test-helper-extension-import-boundary.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-test-helper-extension-import-boundary.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . "/lib/bundled-plugin-paths.php";
require_once __DIR__ . "/lib/guard-inventory-utils.php";
require_once __DIR__ . "/lib/ts-guard-utils.php";

const REPO_ROOT = __DIR__;
const SCAN_ROOTS = [REPO_ROOT . "/test/helpers"];
$cache_inventory_promise = null;

function compare_entries($left, $right) {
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

function classify_resolved_extension_reason($kind) {
    switch ($kind) {
        case "export":
            $verb = "re-exports";
            break;
        case "dynamic-import":
            $verb = "dynamically imports";
            break;
        default:
            $verb = "imports";
    }
    return "$verb bundled plugin file from test helper boundary";
}

function scan_import_boundary_violations($source_file, $file_path, $repo_root) {
    $entries = [];
    $relative_file = normalize_repo_path($repo_root, $file_path);
    
    $visitors = [
        "module_specifier" => function($data) use (&$entries, $relative_file, $file_path, $repo_root) {
            $kind = $data["kind"];
            $specifier = $data["specifier"];
            $specifier_node = $data["specifier_node"];
            
            $resolved_path = resolve_repo_specifier($repo_root, $specifier, $file_path);
            if (!$resolved_path || strpos($resolved_path, BUNDLED_PLUGIN_PATH_PREFIX) !== 0) {
                return;
            }
            
            $entries[] = [
                "file" => $relative_file,
                "line" => to_line($source_file, $specifier_node),
                "kind" => $kind,
                "specifier" => $specifier,
                "resolvedPath" => $resolved_path,
                "reason" => classify_resolved_extension_reason($kind)
            ];
        }
    ];
    
    visit_module_specifiers($source_file, $visitors);
    return $entries;
}

function collect_test_helper_extension_import_boundary_inventory() {
    global $cache_inventory_promise, $repo_root, $scan_roots;
    
    if ($cache_inventory_promise !== null) {
        return $cache_inventory_promise;
    }
    
    try {
        $files = collect_typescript_files_from_roots($scan_roots);
        usort($files, function($left, $right) use ($repo_root) {
            return strcmp(normalize_repo_path($repo_root, $left), normalize_repo_path($repo_root, $right));
        });
        
        $inventory = collect_typescript_inventory([
            "files" => $files,
            "compare_entries" => "compare_entries",
            "collect_entries" => function($source_file, $file_path) use ($repo_root) {
                return scan_import_boundary_violations($source_file, $file_path, $repo_root);
            }
        ]);
        
        $cache_inventory_promise = $inventory;
        return $inventory;
    } catch (Exception $error) {
        $cache_inventory_promise = null;
        throw $error;
    }
}

function format_inventory_human($inventory) {
    if (count($inventory) === 0) {
        return "Rule: test/helpers/** must not import bundled plugin files directly\nNo test-helper import boundary violations found.";
    }
    
    $lines = [
        "Rule: test/helpers/** must not import bundled plugin files directly",
        "Test-helper extension import boundary inventory:"
    ];
    $active_file = "";
    
    foreach ($inventory as $entry) {
        if ($entry["file"] !== $active_file) {
            $active_file = $entry["file"];
            $lines[] = $active_file;
        }
        $lines[] = "  - line " . $entry["line"] . " [" . $entry["kind"] . "] " . $entry["reason"];
        $lines[] = "    specifier: " . $entry["specifier"];
        $lines[] = "    resolved: " . $entry["resolvedPath"];
    }
    
    return implode("\n", $lines);
}

function main($argv = null, $io = null) {
    if ($argv === null) {
        $argv = array_slice($GLOBALS['argv'], 1);
    }
    
    if ($io === null) {
        $io = [
            "stdout" => fopen("php://stdout", "w"),
            "stderr" => fopen("php://stderr", "w")
        ];
    }
    
    $json = in_array("--json", $argv);
    $inventory = collect_test_helper_extension_import_boundary_inventory();
    
    if ($json) {
        fwrite($io["stdout"], json_encode($inventory, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n");
    } else {
        fwrite($io["stdout"], format_inventory_human($inventory) . "\n");
        fwrite($io["stdout"], count($inventory) === 0 ? "Boundary is clean.\n" : "Boundary has violations.\n");
    }
    
    return count($inventory) === 0 ? 0 : 1;
}

if (basename(__FILE__) === basename($_SERVER['SCRIPT_NAME'])) {
    exit(main());
}
