<?php
// abstraction-provenance: {"artifact_sha256": "b641b14860041978c1c91ba3fe0758692e52a40725282a154327b65c52a8d584", "source_sha256": "44f04cb59342c4d1b0965cd87195e903f79fc80231b0f537dba10313bc29aa00", "target_language": "php"}
// source-file-scan-cache.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/source-file-scan-cache.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function sourceFileScanParam($params, string $name)
{
    if (is_array($params)) {
        return $params[$name] ?? null;
    }

    return is_object($params) && isset($params->$name) ? $params->$name : null;
}

function sourceFileScanValues($value): array
{
    if ($value instanceof Traversable) {
        return iterator_to_array($value, false);
    }

    if (!is_array($value)) {
        return [];
    }

    if (array_is_list($value)) {
        return $value;
    }

    $values = [];
    foreach ($value as $key => $item) {
        if ($item) {
            $values[] = $key;
        }
    }

    return $values;
}

function sourceFileScanCompare(string $left, string $right): int
{
    $comparison = strcoll($left, $right);
    return $comparison !== 0 ? $comparison : strcmp($left, $right);
}

function sourceFileScanNormalizePath(string $path): string
{
    $isAbsolute = str_starts_with($path, DIRECTORY_SEPARATOR);
    $parts = explode(DIRECTORY_SEPARATOR, $path);
    $normalized = [];

    foreach ($parts as $part) {
        if ($part === '' || $part === '.') {
            continue;
        }

        if ($part === '..') {
            if ($normalized !== [] && end($normalized) !== '..') {
                array_pop($normalized);
            } elseif (!$isAbsolute) {
                $normalized[] = '..';
            }
            continue;
        }

        $normalized[] = $part;
    }

    $result = implode(DIRECTORY_SEPARATOR, $normalized);

    if ($isAbsolute) {
        return DIRECTORY_SEPARATOR . $result;
    }

    return $result === '' ? '.' : $result;
}

function sourceFileScanJoinPath(string $left, string $right): string
{
    return sourceFileScanNormalizePath(
        $left === '' ? $right : ($right === '' ? $left : $left . DIRECTORY_SEPARATOR . $right)
    );
}

function sourceFileScanAbsolutePath(string $path): string
{
    if (!str_starts_with($path, DIRECTORY_SEPARATOR)) {
        $path = getcwd() . DIRECTORY_SEPARATOR . $path;
    }

    return sourceFileScanNormalizePath($path);
}

function sourceFileScanRelativePath(string $from, string $to): string
{
    $fromParts = explode(DIRECTORY_SEPARATOR, trim(sourceFileScanAbsolutePath($from), DIRECTORY_SEPARATOR));
    $toParts = explode(DIRECTORY_SEPARATOR, trim(sourceFileScanAbsolutePath($to), DIRECTORY_SEPARATOR));

    if ($fromParts === ['']) {
        $fromParts = [];
    }
    if ($toParts === ['']) {
        $toParts = [];
    }

    while ($fromParts !== [] && $toParts !== [] && $fromParts[0] === $toParts[0]) {
        array_shift($fromParts);
        array_shift($toParts);
    }

    $parts = array_merge(array_fill(0, count($fromParts), '..'), $toParts);
    return implode(DIRECTORY_SEPARATOR, $parts);
}

function sourceFileScanNormalizeRepoPath(string $repoRoot, string $filePath): string
{
    return str_replace(DIRECTORY_SEPARATOR, '/', sourceFileScanRelativePath($repoRoot, $filePath));
}

function sourceFileScanExtension(string $fileName): string
{
    if ($fileName === '.' || $fileName === '..') {
        return '';
    }

    $dot = strrpos($fileName, '.');
    if ($dot === false || $dot === 0) {
        return '';
    }

    return substr($fileName, $dot);
}

function sourceFileScanWalkFiles(array $ignoredDirNames, array $scanExtensions, string $rootDir): array
{
    $entries = @scandir($rootDir);
    if ($entries === false) {
        if (!file_exists($rootDir) && !is_link($rootDir)) {
            return [];
        }

        throw new RuntimeException("Unable to read directory: " . $rootDir);
    }

    $entries = array_values(array_filter($entries, static fn($name) => $name !== '.' && $name !== '..'));
    usort($entries, 'sourceFileScanCompare');

    $files = [];
    foreach ($entries as $entryName) {
        $entryPath = sourceFileScanJoinPath($rootDir, $entryName);
        $stat = @lstat($entryPath);
        if ($stat === false) {
            continue;
        }

        $type = $stat['mode'] & 0170000;

        if ($type === 0040000) {
            if (!in_array($entryName, $ignoredDirNames, true)) {
                $files = array_merge(
                    $files,
                    sourceFileScanWalkFiles($ignoredDirNames, $scanExtensions, $entryPath)
                );
            }
            continue;
        }

        if ($type === 0100000 && in_array(sourceFileScanExtension($entryName), $scanExtensions, true)) {
            $files[] = $entryPath;
        }
    }

    return $files;
}

function collectSourceFileContents($params): array
{
    static $scanCache = [];

    $repoRoot = (string) sourceFileScanParam($params, 'repoRoot');
    $scanRoots = sourceFileScanValues(sourceFileScanParam($params, 'scanRoots'));
    $scanExtensions = array_values(array_unique(array_map(
        'strval',
        sourceFileScanValues(sourceFileScanParam($params, 'scanExtensions'))
    )));
    $ignoredDirNames = array_values(array_unique(array_map(
        'strval',
        sourceFileScanValues(sourceFileScanParam($params, 'ignoredDirNames'))
    )));

    $sortedExtensions = $scanExtensions;
    $sortedIgnoredDirNames = $ignoredDirNames;
    usort($sortedExtensions, 'sourceFileScanCompare');
    usort($sortedIgnoredDirNames, 'sourceFileScanCompare');

    $cacheKey = json_encode([
        'repoRoot' => $repoRoot,
        'scanRoots' => $scanRoots,
        'scanExtensions' => $sortedExtensions,
        'ignoredDirNames' => $sortedIgnoredDirNames,
    ], JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);

    if (array_key_exists($cacheKey, $scanCache)) {
        return $scanCache[$cacheKey];
    }

    try {
        $files = [];
        foreach ($scanRoots as $root) {
            $files = array_merge(
                $files,
                sourceFileScanWalkFiles(
                    $ignoredDirNames,
                    $scanExtensions,
                    sourceFileScanJoinPath($repoRoot, (string) $root)
                )
            );
        }

        usort($files, static function (string $left, string $right) use ($repoRoot): int {
            return sourceFileScanCompare(
                sourceFileScanNormalizeRepoPath($repoRoot, $left),
                sourceFileScanNormalizeRepoPath($repoRoot, $right)
            );
        });

        $results = [];
        foreach ($files as $filePath) {
            $content = @file_get_contents($filePath);
            if ($content === false) {
                throw new RuntimeException("Unable to read file: " . $filePath);
            }

            $results[] = [
                'filePath' => $filePath,
                'relativeFile' => sourceFileScanNormalizeRepoPath($repoRoot, $filePath),
                'content' => $content,
            ];
        }

        $scanCache[$cacheKey] = $results;
        return $results;
    } catch (Throwable $error) {
        unset($scanCache[$cacheKey]);
        throw $error;
    }
}
