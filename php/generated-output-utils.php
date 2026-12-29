<?php
// abstraction-provenance: {"artifact_sha256": "4c8452c0a65812fb762a4950f483d28e5d37a85cadd7e45ca531f4de3596098f", "source_sha256": "3c225928c07272d97d9f90c9c2134a117467308ab5be4a60ac9e89701f38b3e9", "target_language": "php"}
// generated-output-utils.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/generated-output-utils.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

use RuntimeException;

/**
 * Writes the generated output to the given path, unless it is unchanged.
 *
 * @param array{
 *   repoRoot: string,
 *   outputPath: string,
 *   next: string,
 *   check: bool,
 * } $params
 * @return array{
 *   changed: bool,
 *   wrote: bool,
 *   outputPath: string,
 * }
 */
function writeGeneratedOutput(array $params): array
{
    $outputPath = \sprintf('%s%s', $params['repoRoot'], $params['outputPath']);
    $current = readIfExists($outputPath);
    $changed = $current !== $params['next'];

    if ($params['check']) {
        return [
            'changed' => $changed,
            'wrote' => false,
            'outputPath' => $outputPath,
        ];
    }

    return [
        'changed' => $changed,
        'wrote' => writeTextFileIfChanged($outputPath, $params['next']),
        'outputPath' => $outputPath,
    ];
}

/**
 * Reports the generated output to the console, unless it is unchanged.
 *
 * @param array{
 *   importMetaUrl: string,
 *   label: string,
 *   run: callable(array{check: bool}): array{changed: bool, outputPath: string},
 * } $params
 */
function reportGeneratedOutputCli(array $params): void
{
    $argv = $_SERVER['argv'] ?? $_GET;
    $importMetaUrl = $params['importMetaUrl'];

    if ($importMetaUrl !== \sprintf('file://%s', $argv[1] ?? '')) {
        return;
    }

    $check = \in_array('--check', $argv, true);
    $result = $params['run'](['check' => $check]);
    if (!$result['changed']) {
        return;
    }

    $relativeOutputPath = \sprintf('%s%s', $argv[0], \DIRECTORY_SEPARATOR, $result['outputPath']);
    if ($check) {
        \fwrite(STDERR, \sprintf("[%s] stale generated output at %s\n", $params['label'], $relativeOutputPath));
        $exitCode = 1;
        return;
    }

    \fwrite(STDOUT, \sprintf("[%s] wrote %s\n", $params['label'], $relativeOutputPath));
}

/**
 * Reads the file at the given path, or null if it does not exist.
 *
 * @param string $path
 * @return string|null
 */
function readIfExists(string $path): ?string
{
    if (!file_exists($path)) {
        return null;
    }

    return file_get_contents($path);
}

/**
 * Writes the given text to the file at the given path, unless it is unchanged.
 *
 * @param string $path
 * @param string $text
 * @return bool
 */
function writeTextFileIfChanged(string $path, string $text): bool
{
    $current = readIfExists($path);
    if ($current === $text) {
        return false;
    }

    if (!is_dir(dirname($path))) {
        mkdir(dirname($path), 0777, true);
    }

    if (!is_writable($path)) {
        throw new RuntimeException(\sprintf('Cannot write to %s', $path));
    }

    $written = file_put_contents($path, $text, FILE_APPEND | LOCK_EX);
    if (!$written) {
        throw new RuntimeException(\sprintf('Failed to write to %s', $path));
    }

    return true;
}
