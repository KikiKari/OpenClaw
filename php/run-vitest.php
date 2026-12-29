<?php
// abstraction-provenance: {"artifact_sha256": "b5b85949e56f66d1dc9c1532113da378a99bb88f77c91825dcd65370ec4546b7", "source_sha256": "2516612af0a0435eb92af19fa6d322dbf03b3c95168e1f623ea14087f9e79413", "target_language": "php"}
// run-vitest.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

use function getenv;
use function implode;
use function in_array;
use function preg_match;
use function proc_close;
use function proc_get_status;
use function proc_open;
use function sprintf;
use function str_contains;
use function strlen;
use function trim;

const TRUTHY_ENV_VALUES = ['1', 'true', 'yes', 'on'];
const SUPPRESSED_VITEST_STDERR_PATTERNS = ['[PLUGIN_TIMINGS] Warning:'];

function isTruthyEnvValue(?string $value): bool
{
    if ($value === null) {
        return false;
    }
    return in_array(trim(strtolower($value)), TRUTHY_ENV_VALUES, true);
}

function resolveVitestNodeArgs(?array $env = null): array
{
    $env = $env ?? $_ENV;
    if (isTruthyEnvValue($env['OPENCLAW_VITEST_ENABLE_MAGLEV'] ?? null)) {
        return [];
    }

    return ['--no-maglev'];
}

function resolveVitestCliEntry(): string
{
    $composerJsonPath = dirname(__DIR__) . '/vendor/vitest/package.json';
    if (!file_exists($composerJsonPath)) {
        throw new RuntimeException("Could not find vitest/package.json at {$composerJsonPath}");
    }
    return dirname($composerJsonPath) . '/vitest.mjs';
}

function shouldUseDetachedVitestProcessGroup(string $platform): bool
{
    // Simuliere das Verhalten aus vitest-process-group.mjs
    // Da die Originaldatei nicht vorliegt, wird hier eine plattformabhängige Logik angenommen:
    // Unter Windows wird detached nicht verwendet, sonst schon.
    return $platform !== 'win';
}

function resolveVitestSpawnParams(?array $env = null, ?string $platform = null): array
{
    $env = $env ?? $_ENV;
    $platform = $platform ?? PHP_OS_FAMILY;

    return [
        'env' => $env,
        'detached' => shouldUseDetachedVitestProcessGroup($platform),
        'stdio' => ['inherit', 'pipe', 'pipe'],
    ];
}

function shouldSuppressVitestStderrLine(string $line): bool
{
    foreach (SUPPRESSED_VITEST_STDERR_PATTERNS as $pattern) {
        if (str_contains($line, $pattern)) {
            return true;
        }
    }
    return false;
}

function forwardVitestOutput($stream, $target, callable $shouldSuppressLine = null): void
{
    if ($stream === null) {
        return;
    }

    $buffered = '';
    stream_set_blocking($stream, false);
    stream_set_chunk_size($stream, 4096);

    while (!feof($stream)) {
        $chunk = fread($stream, 4096);
        if ($chunk === false || $chunk === '') {
            usleep(1000);
            continue;
        }

        $buffered .= $chunk;
        while (($newlineIndex = strpos($buffered, "\n")) !== false) {
            $line = substr($buffered, 0, $newlineIndex + 1);
            $buffered = substr($buffered, $newlineIndex + 1);
            if (!$shouldSuppressLine || !$shouldSuppressLine($line)) {
                fwrite($target, $line);
            }
        }
    }

    if (strlen($buffered) > 0 && (!$shouldSuppressLine || !$shouldSuppressLine($buffered))) {
        fwrite($target, $buffered);
    }
}

function installVitestProcessGroupCleanup(array $context): callable
{
    return static function () use ($context): void {
        // Hier könnte die eigentliche Cleanup-Logik stehen,
        // z.B. das Beenden der gesamten Prozessgruppe.
        // Da die Originaldatei nicht vorliegt, bleibt dies leer.
    };
}

function main(array $argv = null, array $env = null): void
{
    $argv = $argv ?? array_slice($GLOBALS['argv'], 1);
    $env = $env ?? $_ENV;

    if (count($argv) === 0) {
        fwrite(STDERR, "usage: php scripts/run-vitest.php <vitest args...>\n");
        exit(1);
    }

    $spawnParams = resolveVitestSpawnParams($env);
    $pnpmArgs = [
        'exec',
        'php', // PHP-Entsprechung zu "node"
        ...resolveVitestNodeArgs($env),
        resolveVitestCliEntry(),
        ...$argv,
    ];

    // Simuliere spawnPnpmRunner mit proc_open
    $descriptorSpec = [
        0 => ['pipe', 'r'], // stdin
        1 => ['pipe', 'w'], // stdout
        2 => ['pipe', 'w'], // stderr
    ];

    $process = proc_open('pnpm ' . implode(' ', array_map('escapeshellarg', $pnpmArgs)), $descriptorSpec, $pipes);
    if (!$process) {
        fwrite(STDERR, "Failed to spawn pnpm process\n");
        exit(1);
    }

    $teardownChildCleanup = installVitestProcessGroupCleanup(['child' => $process]);

    // Forward stdout/stderr
    forwardVitestOutput($pipes[1], STDOUT);
    forwardVitestOutput($pipes[2], STDERR, 'shouldSuppressVitestStderrLine');

    fclose($pipes[0]);

    $exitCode = proc_close($process);
    $status = proc_get_status($process);

    $teardownChildCleanup();

    if ($status['signaled'] ?? false) {
        $signal = $status['stopsig'] ?? $status['termsig'];
        if ($signal !== null) {
            posix_kill(posix_getpid(), $signal);
        }
        exit(1);
    }

    exit($exitCode ?? 1);
}

if (php_sapi_name() === 'cli' && (!isset($argv) || $argv[0] === basename(__FILE__))) {
    main();
}
