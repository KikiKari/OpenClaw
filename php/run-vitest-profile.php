<?php
// abstraction-provenance: {"artifact_sha256": "386af55bc6eab9224ce1a80f064cd7976100e0936908d01cce34cc4af7e51ac8", "source_sha256": "047c165dbfdfa71d13cb6cf0b23d2b60439a2e0ec23e6951411b25fd91c6dcab", "target_language": "php"}
// run-vitest-profile.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-vitest-profile.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function parseArgs(array $argv): array
{
    $environmentOutputDir = getenv('OPENCLAW_VITEST_PROFILE_DIR');
    $args = [
        'mode' => '',
        'outputDir' => $environmentOutputDir !== false ? trim($environmentOutputDir) : '',
    ];

    for ($i = 0, $count = count($argv); $i < $count; $i++) {
        $arg = $argv[$i];

        if ($arg === '--output-dir') {
            $args['outputDir'] = $argv[$i + 1] ?? '';
            $i++;
            continue;
        }

        if ($args['mode'] === '') {
            $args['mode'] = $arg;
            continue;
        }

        throw new RuntimeException("Unknown argument: {$arg}");
    }

    if ($args['mode'] !== 'main' && $args['mode'] !== 'runner') {
        throw new RuntimeException(
            'Usage: node scripts/run-vitest-profile.mjs <main|runner> [--output-dir <dir>]'
        );
    }

    return $args;
}

function resolvePath(string $path): string
{
    if ($path === '') {
        $path = getcwd();
    } elseif ($path[0] !== DIRECTORY_SEPARATOR && !(DIRECTORY_SEPARATOR === '\\' && preg_match('/^[A-Za-z]:[\\\\\/]/', $path))) {
        $path = getcwd() . DIRECTORY_SEPARATOR . $path;
    }

    $prefix = '';
    if (DIRECTORY_SEPARATOR === '\\' && preg_match('/^[A-Za-z]:/', $path, $matches)) {
        $prefix = $matches[0];
        $path = substr($path, strlen($prefix));
    } elseif (str_starts_with($path, DIRECTORY_SEPARATOR)) {
        $prefix = DIRECTORY_SEPARATOR;
        $path = ltrim($path, DIRECTORY_SEPARATOR);
    }

    $parts = [];
    foreach (preg_split('/[\\\\\/]+/', $path) as $part) {
        if ($part === '' || $part === '.') {
            continue;
        }
        if ($part === '..') {
            if ($parts !== []) {
                array_pop($parts);
            }
            continue;
        }
        $parts[] = $part;
    }

    $separator = DIRECTORY_SEPARATOR;
    return $prefix . implode($separator, $parts);
}

function resolveVitestProfileDir(array $options): string
{
    $outputDir = $options['outputDir'] ?? '';
    $mode = $options['mode'] ?? '';

    if ($outputDir !== '' && trim($outputDir) !== '') {
        return resolvePath($outputDir);
    }

    $base = rtrim(sys_get_temp_dir(), DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR
        . "openclaw-vitest-{$mode}-profile-";

    do {
        $directory = $base . bin2hex(random_bytes(6));
    } while (file_exists($directory));

    if (!mkdir($directory, 0700, true) && !is_dir($directory)) {
        throw new RuntimeException("Unable to create temporary directory: {$directory}");
    }

    return $directory;
}

function buildVitestProfileCommand(array $options): array
{
    $mode = $options['mode'];
    $outputDir = $options['outputDir'];

    if ($mode === 'main') {
        return [
            'command' => 'node',
            'args' => [
                '--cpu-prof',
                "--cpu-prof-dir={$outputDir}",
                './node_modules/vitest/vitest.mjs',
                'run',
                '--config',
                'test/vitest/vitest.unit.config.ts',
                '--no-file-parallelism',
            ],
        ];
    }

    return [
        'command' => 'pnpm',
        'args' => [
            'vitest',
            'run',
            '--config',
            'test/vitest/vitest.unit.config.ts',
            '--no-file-parallelism',
            '--execArgv=--cpu-prof',
            "--execArgv=--cpu-prof-dir={$outputDir}",
            '--execArgv=--heap-prof',
            "--execArgv=--heap-prof-dir={$outputDir}",
        ],
    ];
}

function formatErrorMessage(Throwable $error): string
{
    return $error->getMessage();
}

function runVitestProfileMain(): void
{
    $parsed = parseArgs(array_slice($_SERVER['argv'] ?? [], 1));
    $outputDir = resolveVitestProfileDir($parsed);

    if (!is_dir($outputDir) && !mkdir($outputDir, 0777, true) && !is_dir($outputDir)) {
        throw new RuntimeException("Unable to create directory: {$outputDir}");
    }

    $plan = buildVitestProfileCommand([
        'mode' => $parsed['mode'],
        'outputDir' => $outputDir,
    ]);

    echo "[run-vitest-profile] writing {$parsed['mode']} profiles to {$outputDir}" . PHP_EOL;

    $command = array_merge([$plan['command']], $plan['args']);
    if (PHP_OS_FAMILY === 'Windows' && $plan['command'] === 'pnpm') {
        $command = implode(' ', array_map('escapeshellarg', $command));
    }

    $process = proc_open(
        $command,
        [
            0 => STDIN,
            1 => STDOUT,
            2 => STDERR,
        ],
        $pipes,
        null,
        getenv()
    );

    if (!is_resource($process)) {
        throw new RuntimeException("Unable to start command: {$plan['command']}");
    }

    $status = proc_close($process);
    exit($status >= 0 ? $status : 1);
}

function normalizeScriptPath(string $path): string
{
    return resolvePath($path);
}

$scriptFilename = $_SERVER['SCRIPT_FILENAME'] ?? '';
if ($scriptFilename !== '' && normalizeScriptPath($scriptFilename) === normalizeScriptPath(__FILE__)) {
    try {
        runVitestProfileMain();
    } catch (Throwable $error) {
        fwrite(STDERR, formatErrorMessage($error) . PHP_EOL);
        exit(1);
    }
}
