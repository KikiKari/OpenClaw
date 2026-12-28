<?php
// abstraction-provenance: {"artifact_sha256": "0dd45f713a2bcdd14efe437bd922b32e149fddfd8d4c9cd0ec64a22f656e07c2", "source_sha256": "bf11781342e249f3bb5e5746f94668968b3fed5b83b099b77d5a9bb8ec38b713", "target_language": "php"}
// filter-staged-files.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/pre-commit/filter-staged-files.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
/**
 * Prints selected files as NUL-delimited tokens to stdout.
 *
 * Usage:
 *   php scripts/pre-commit/filter-staged-files.php lint -- <files...>
 *   php scripts/pre-commit/filter-staged-files.php format -- <files...>
 *
 * Keep this dependency-free: the pre-commit hook runs in many environments.
 */

$mode = $argv[1] ?? null;
$rawArgs = array_slice($argv, 2);
$files = ($rawArgs[0] === '--') ? array_slice($rawArgs, 1) : $rawArgs;

if ($mode !== 'lint' && $mode !== 'format') {
    fwrite(STDERR, "usage: filter-staged-files.php <lint|format> -- <files...>\n");
    exit(2);
}

$lintExts = ['.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs'];
$formatExts = ['.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs', '.json', '.md', '.mdx'];
$formatIgnoredPaths = ['src/canvas-host/a2ui/a2ui.bundle.js'];

$shouldSelect = function ($filePath) use ($mode, $lintExts, $formatExts, $formatIgnoredPaths) {
    $ext = strtolower(pathinfo($filePath, PATHINFO_EXTENSION));
    if ($mode === 'lint') {
        return in_array($ext, $lintExts, true);
    }
    if (in_array($filePath, $formatIgnoredPaths, true)) {
        return false;
    }
    return in_array($ext, $formatExts, true);
};

foreach ($files as $file) {
    if ($shouldSelect($file)) {
        fwrite(STDOUT, $file);
        fwrite(STDOUT, "\0");
    }
}
?>
