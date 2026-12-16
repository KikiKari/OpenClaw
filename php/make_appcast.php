<?php
// abstraction-provenance: {"artifact_sha256": "90fe12d66760b1cf2390292276e5759dca443d657ef3683c6fecf383ed047efd", "source_sha256": "748a5241eb80a4805329fba6ffd7f7d6b31eb142688357215b2d51114eb2c4eb", "target_language": "php"}
// make_appcast.sh — portiert nach php
// Quelle: shell, recovered@original-attempt:050d697b
// Erzeugt: 2026-12-16 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// Set strict error handling
error_reporting(E_ALL);
ini_set('display_errors', '1');

// Parse command line arguments
$scriptName = basename($argv[0]);
$zipPath = $argv[1] ?? null;
$feedUrl = $argv[2] ?? 'https://raw.githubusercontent.com/openclaw/openclaw/main/appcast.xml';

if ($zipPath === null) {
    fwrite(STDERR, "Usage: {$scriptName} OpenClaw-<ver>.zip [feed_url]\n");
    exit(1);
}

// Resolve root directory (parent of script directory)
$scriptDir = dirname(__FILE__);
$root = realpath($scriptDir . '/..');

// Resolve ZIP path
if (!is_file($zipPath)) {
    $zipPath = $root . '/' . $zipPath;
}
if (!is_file($zipPath)) {
    fwrite(STDERR, "Zip not found: {$zipPath}\n");
    exit(1);
}

$zipDir = dirname($zipPath);
$zipName = basename($zipPath);
$zipBase = preg_replace('/\.zip$/i', '', $zipName);

// Get private key file
$privateKeyFile = getenv('SPARKLE_PRIVATE_KEY_FILE');
if ($privateKeyFile === false || $privateKeyFile === '') {
    fwrite(STDERR, "Set SPARKLE_PRIVATE_KEY_FILE to your ed25519 private key (Sparkle).\n");
    exit(1);
}

// Determine version
$version = getenv('SPARKLE_RELEASE_VERSION');
if ($version === false || $version === '') {
    $pattern = '/^OpenClaw-([0-9]+(\.[0-9]+){1,2}([-.][0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?)\.zip$/i';
    if (preg_match($pattern, $zipName, $matches)) {
        $version = $matches[1];
    } else {
        fwrite(STDERR, "Could not infer version from {$zipName}; set SPARKLE_RELEASE_VERSION.\n");
        exit(1);
    }
}

// Create temporary directory
$tmpDir = sys_get_temp_dir() . '/make_appcast_' . uniqid('tmp_', true);
if (!mkdir($tmpDir, 0755, true)) {
    fwrite(STDERR, "Failed to create temporary directory: {$tmpDir}\n");
    exit(1);
}

// Cleanup function
$cleanup = function () use ($tmpDir, $zipBase, $zipDir, $root) {
    $keepNotes = getenv('KEEP_SPARKLE_NOTES');
    $notesHtml = $zipDir . '/' . $zipBase . '.html';
    
    // Remove temporary directory
    $it = new RecursiveDirectoryIterator($tmpDir, RecursiveDirectoryIterator::SKIP_DOTS);
    $files = new RecursiveIteratorIterator($it, RecursiveIteratorIterator::CHILD_FIRST);
    foreach ($files as $file) {
        if ($file->isFile()) {
            unlink($file->getPathname());
        } elseif ($file->isDir()) {
            rmdir($file->getPathname());
        }
    }
    rmdir($tmpDir);
    
    // Remove notes HTML if not requested to keep
    if ($keepNotes !== '1' && file_exists($notesHtml)) {
        unlink($notesHtml);
    }
};

register_shutdown_function($cleanup);

// Copy ZIP to temp directory
if (!copy($zipPath, $tmpDir . '/' . $zipName)) {
    fwrite(STDERR, "Failed to copy ZIP file to temporary directory.\n");
    exit(1);
}

// Copy existing appcast.xml if present
$rootAppcast = $root . '/appcast.xml';
if (file_exists($rootAppcast)) {
    if (!copy($rootAppcast, $tmpDir . '/appcast.xml')) {
        fwrite(STDERR, "Failed to copy existing appcast.xml to temporary directory.\n");
        exit(1);
    }
}

// Generate HTML release notes
$notesHtml = $zipDir . '/' . $zipBase . '.html';
$changelogScript = $root . '/scripts/changelog-to-html.sh';
if (!is_file($changelogScript)) {
    fwrite(STDERR, "Missing scripts/changelog-to-html.sh; cannot generate HTML release notes.\n");
    exit(1);
}

// Execute changelog-to-html.sh
$cmd = escapeshellcmd($changelogScript) . ' ' . escapeshellarg($version);
exec($cmd . ' > ' . escapeshellarg($notesHtml), $output, $returnVar);
if ($returnVar !== 0) {
    fwrite(STDERR, "Failed to generate HTML release notes.\n");
    exit(1);
}

// Copy notes to temp directory
if (!copy($notesHtml, $tmpDir . '/' . $zipBase . '.html')) {
    fwrite(STDERR, "Failed to copy release notes to temporary directory.\n");
    exit(1);
}

// Determine download URL prefix
$downloadUrlPrefix = getenv('SPARKLE_DOWNLOAD_URL_PREFIX');
if ($downloadUrlPrefix === false || $downloadUrlPrefix === '') {
    $downloadUrlPrefix = "https://github.com/openclaw/openclaw/releases/download/v{$version}/";
}

// Find generate_appcast binary
function findGenerateAppcast(string $root): ?string
{
    // Check if generate_appcast is in PATH
    $path = exec('which generate_appcast 2>/dev/null', $output, $returnVar);
    if ($returnVar === 0 && $path !== '') {
        return $path;
    }

    // Search in Sparkle build artifacts
    $searchPath = $root . '/apps/macos/.build/artifacts/sparkle/Sparkle/bin/generate_appcast';
    if (is_file($searchPath)) {
        return $searchPath;
    }

    return null;
}

$generateAppcast = findGenerateAppcast($root);
if ($generateAppcast === null) {
    fwrite(STDERR, "generate_appcast not found. Install Sparkle tooling or build the mac app first so SwiftPM emits the Sparkle binaries.\n");
    exit(1);
}

// Run generate_appcast
$cmd = escapeshellcmd($generateAppcast) .
    ' --ed-key-file ' . escapeshellarg($privateKeyFile) .
    ' --download-url-prefix ' . escapeshellarg($downloadUrlPrefix) .
    ' --embed-release-notes' .
    ' --link ' . escapeshellarg($feedUrl) .
    ' ' . escapeshellarg($tmpDir);

exec($cmd, $output, $returnVar);
if ($returnVar !== 0) {
    fwrite(STDERR, "generate_appcast failed with exit code {$returnVar}.\n");
    exit(1);
}

// Copy generated appcast.xml back to root
if (!copy($tmpDir . '/appcast.xml', $rootAppcast)) {
    fwrite(STDERR, "Failed to copy generated appcast.xml to root directory.\n");
    exit(1);
}

echo "Appcast generated (appcast.xml). Upload alongside {$zipName} at {$feedUrl}\n";
