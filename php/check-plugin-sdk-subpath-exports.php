<?php
// abstraction-provenance: {"artifact_sha256": "d21332536348a905afe17a646affa24c5212089afcb93f1e44f1df54f36a597f", "source_sha256": "85597ef1ef098f52d77d29971a1d5a46413acf4626a4082cb0d9737d56a44733", "target_language": "php"}
// check-plugin-sdk-subpath-exports.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/check-plugin-sdk-subpath-exports.mjs
// Erzeugt: 2026-11-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/lib/guard-inventory-utils.php';
require_once __DIR__ . '/lib/ts-guard-utils.php';

$repoRoot = dirname(__DIR__);
$scanRoots = resolveSourceRoots($repoRoot, ['src', 'extensions', 'scripts', 'test']);

function readPackageExports($repoRoot) {
    $packageJsonPath = $repoRoot . '/package.json';
    $packageJson = json_decode(file_get_contents($packageJsonPath), true);
    $exports = $packageJson['exports'] ?? [];
    
    $result = [];
    foreach (array_keys($exports) as $key) {
        if (strpos($key, './plugin-sdk/') === 0) {
            $subpath = substr($key, strlen('./plugin-sdk/'));
            $result[] = $subpath;
        }
    }
    
    return array_unique($result);
}

function readEntrypoints($repoRoot) {
    $entrypointsPath = $repoRoot . '/scripts/lib/plugin-sdk-entrypoints.json';
    $entrypoints = json_decode(file_get_contents($entrypointsPath), true);
    return array_filter($entrypoints, function($entry) {
        return $entry !== 'index';
    });
}

function parsePluginSdkSubpath($specifier) {
    if (strpos($specifier, 'openclaw/plugin-sdk/') !== 0) {
        return null;
    }
    $subpath = substr($specifier, strlen('openclaw/plugin-sdk/'));
    return $subpath ?: null;
}

function compareEntries($left, $right) {
    $fileComparison = strcmp($left['file'], $right['file']);
    if ($fileComparison !== 0) {
        return $fileComparison;
    }
    
    $lineComparison = $left['line'] - $right['line'];
    if ($lineComparison !== 0) {
        return $lineComparison;
    }
    
    $kindComparison = strcmp($left['kind'], $right['kind']);
    if ($kindComparison !== 0) {
        return $kindComparison;
    }
    
    $specifierComparison = strcmp($left['specifier'], $right['specifier']);
    if ($specifierComparison !== 0) {
        return $specifierComparison;
    }
    
    return strcmp($left['subpath'], $right['subpath']);
}

function collectViolations($repoRoot, $scanRoots) {
    $entrypoints = readEntrypoints($repoRoot);
    $exports = readPackageExports($repoRoot);
    $files = collectTypeScriptFilesFromRoots($scanRoots, ['includeTests' => true]);
    usort($files, function($left, $right) use ($repoRoot) {
        return strcmp(normalizeRepoPath($repoRoot, $left), normalizeRepoPath($repoRoot, $right));
    });
    
    $violations = [];
    
    foreach ($files as $filePath) {
        $sourceText = file_get_contents($filePath);
        $sourceFile = createSourceFile($filePath, $sourceText);
        
        $push = function($kind, $specifierNode, $specifier) use (&$violations, $repoRoot, $filePath, $sourceFile, $entrypoints, $exports) {
            $subpath = parsePluginSdkSubpath($specifier);
            if (!$subpath) {
                return;
            }
            
            $missingFrom = [];
            if (!in_array($subpath, $entrypoints)) {
                $missingFrom[] = 'scripts/lib/plugin-sdk-entrypoints.json';
            }
            if (!in_array($subpath, $exports)) {
                $missingFrom[] = 'package.json exports';
            }
            if (count($missingFrom) === 0) {
                return;
            }
            
            $violations[] = [
                'file' => normalizeRepoPath($repoRoot, $filePath),
                'line' => toLine($sourceFile, $specifierNode),
                'kind' => $kind,
                'specifier' => $specifier,
                'subpath' => $subpath,
                'missingFrom' => $missingFrom
            ];
        };
        
        visitModuleSpecifiers($sourceFile, function($data) use ($push) {
            $push($data['kind'], $data['specifierNode'], $data['specifier']);
        });
    }
    
    usort($violations, 'compareEntries');
    return $violations;
}

function main($repoRoot, $scanRoots) {
    $violations = collectViolations($repoRoot, $scanRoots);
    if (count($violations) === 0) {
        echo "OK: all referenced openclaw/plugin-sdk/<subpath> imports are exported.\n";
        return;
    }
    
    fwrite(STDERR, "Rule: every referenced openclaw/plugin-sdk/<subpath> must exist in the public package exports.\n");
    foreach ($violations as $violation) {
        fwrite(STDERR, "- {$violation['file']}:{$violation['line']} [{$violation['kind']}] {$violation['specifier']} missing from " . implode(' and ', $violation['missingFrom']) . "\n");
    }
    exit(1);
}

try {
    main($repoRoot, $scanRoots);
} catch (Exception $error) {
    fwrite(STDERR, $error->getMessage() . "\n");
    exit(1);
}
