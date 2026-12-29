<?php
// abstraction-provenance: {"artifact_sha256": "c4b6b810e21c9347cf04a1becb555a111a20406922e515bd617869ce5baecde1", "source_sha256": "033b6d00128ccffceb64f65df6223a18c3c1b1204d86ee3e2331dc484301fb33", "target_language": "php"}
// prepare-extension-package-boundary-artifacts.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/prepare-extension-package-boundary-artifacts.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

use function array_merge;
use function array_slice;
use function basename;
use function chmod;
use function dirname;
use function explode;
use function file_exists;
use function filemtime;
use function fwrite;
use function implode;
use function is_dir;
use function is_file;
use function mkdir;
use function parse_url;
use function realpath;
use function rmdir;
use function scandir;
use function sleep;
use function str_replace;
use function strlen;
use function strpos;
use function substr;
use function sys_get_temp_dir;
use function tempnam;
use function unlink;
use const PHP_EOL;
use const PHP_OS_FAMILY;

// Constants
const REPO_ROOT = __DIR__ . '/..';
const TSC_BIN = __DIR__ . '/node_modules/typescript/bin/tsc.js'; // assuming tsc is available as JS file or use 'tsc' command
const TYPE_INPUT_EXTENSIONS = ['.ts', '.tsx', '.d.ts', '.js', '.mjs', '.json'];
const VALID_MODES = ['all', 'package-boundary'];

const ROOT_DTS_INPUTS = [
  'tsconfig.json',
  'tsconfig.plugin-sdk.dts.json',
  'src/channels/plugins',
  'src/plugin-sdk',
  'src/video-generation/dashscope-compatible.ts',
  'src/video-generation/types.ts',
  'src/types',
];

const ROOT_DTS_OUTPUTS = [
  'dist/plugin-sdk/.tsbuildinfo',
  'dist/plugin-sdk/src/plugin-sdk/error-runtime.d.ts',
  'dist/plugin-sdk/src/plugin-sdk/plugin-entry.d.ts',
  'dist/plugin-sdk/src/plugin-sdk/provider-auth.d.ts',
  'dist/plugin-sdk/src/plugin-sdk/video-generation.d.ts',
];

const PACKAGE_DTS_INPUTS = [
  'tsconfig.json',
  'packages/plugin-sdk/tsconfig.json',
  'src/channels/plugins',
  'src/plugin-sdk',
  'src/video-generation/dashscope-compatible.ts',
  'src/video-generation/types.ts',
  'src/types',
];

const PACKAGE_DTS_OUTPUTS = [
  'packages/plugin-sdk/dist/.tsbuildinfo',
  'packages/plugin-sdk/dist/src/plugin-sdk/error-runtime.d.ts',
  'packages/plugin-sdk/dist/src/plugin-sdk/plugin-entry.d.ts',
  'packages/plugin-sdk/dist/src/plugin-sdk/provider-auth.d.ts',
  'packages/plugin-sdk/dist/src/plugin-sdk/video-generation.d.ts',
];

const ENTRY_SHIMS_INPUTS = [
  'scripts/write-plugin-sdk-entry-dts.ts',
  'scripts/lib/plugin-sdk-entrypoints.json',
  'scripts/lib/plugin-sdk-entries.mjs',
];

function isRelevantTypeInput(string $filePath): bool
{
    $basename = basename($filePath);
    if (strpos($basename, '.test.ts') !== false && substr($basename, -8) === '.test.ts') {
        return false;
    }
    return in_array(pathinfo($filePath, PATHINFO_EXTENSION), TYPE_INPUT_EXTENSIONS, true);
}

function parseMode(array $argv = []): string
{
    $modeArg = null;
    foreach (array_slice($argv, 2) as $arg) {
        if (strpos($arg, '--mode=') === 0) {
            $modeArg = $arg;
            break;
        }
    }
    $mode = $modeArg !== null ? substr($modeArg, strlen('--mode=')) : 'all';
    if (!in_array($mode, VALID_MODES, true)) {
        throw new \Exception("Unknown mode: {$mode}");
    }
    return $mode;
}

function collectNewestMtime(array $paths, array $params = []): float
{
    $rootDir = $params['rootDir'] ?? REPO_ROOT;
    $includeFile = $params['includeFile'] ?? static fn($path) => true;
    $newestMtimeMs = 0.0;

    $visit = function (string $entryPath) use (&$visit, $rootDir, $includeFile, &$newestMtimeMs): void {
        if (!file_exists($entryPath)) {
            return;
        }
        $stats = stat($entryPath);
        if ($stats['mode'] & 040000) { // is_dir
            $dir = dir($entryPath);
            while (($child = $dir->read()) !== false) {
                if ($child === '.' || $child === '..') {
                    continue;
                }
                $visit($entryPath . '/' . $child);
            }
            $dir->close();
            return;
        }
        if (!$includeFile($entryPath)) {
            return;
        }
        $newestMtimeMs = max($newestMtimeMs, $stats['mtime'] * 1000);
    };

    foreach ($paths as $relativePath) {
        $visit(realpath($rootDir . '/' . $relativePath) ?: $rootDir . '/' . $relativePath);
    }

    return $newestMtimeMs;
}

function collectOldestMtime(array $paths, array $params = []): ?float
{
    $rootDir = $params['rootDir'] ?? REPO_ROOT;
    $oldestMtimeMs = PHP_INT_MAX;

    foreach ($paths as $relativePath) {
        $absolutePath = realpath($rootDir . '/' . $relativePath);
        if ($absolutePath === false || !file_exists($absolutePath)) {
            return null;
        }
        $stats = stat($absolutePath);
        $oldestMtimeMs = min($oldestMtimeMs, $stats['mtime'] * 1000);
    }

    return $oldestMtimeMs === PHP_INT_MAX ? null : $oldestMtimeMs;
}

function isArtifactSetFresh(array $params): bool
{
    $newestInputMtimeMs = collectNewestMtime($params['inputPaths'], [
        'rootDir' => $params['rootDir'] ?? REPO_ROOT,
        'includeFile' => $params['includeFile'] ?? static fn($path) => true,
    ]);
    $oldestOutputMtimeMs = collectOldestMtime($params['outputPaths'], [
        'rootDir' => $params['rootDir'] ?? REPO_ROOT,
    ]);

    return $oldestOutputMtimeMs !== null && $oldestOutputMtimeMs >= $newestInputMtimeMs;
}

function hasMissingOutput(array $paths): bool
{
    foreach ($paths as $relativePath) {
        if (!file_exists(REPO_ROOT . '/' . $relativePath)) {
            return true;
        }
    }
    return false;
}

function removeIncrementalStateForMissingOutput(array $params): void
{
    if (!hasMissingOutput($params['outputPaths'])) {
        return;
    }
    $buildInfoPath = REPO_ROOT . '/' . $params['tsBuildInfoPath'];
    if (file_exists($buildInfoPath)) {
        unlink($buildInfoPath);
    }
}

function createPrefixedOutputWriter(string $label, $target): array
{
    $buffered = '';
    $prefix = '[' . $label . '] ';

    return [
        'write' => function ($chunk) use (&$buffered, $prefix, $target) {
            $buffered .= $chunk;
            while (true) {
                $newlineIndex = strpos($buffered, "\n");
                if ($newlineIndex === false) {
                    return;
                }
                $line = substr($buffered, 0, $newlineIndex + 1);
                $buffered = substr($buffered, $newlineIndex + 1);
                fwrite($target, $prefix . $line);
            }
        },
        'flush' => function () use (&$buffered, $prefix, $target) {
            if ($buffered === '') {
                return;
            }
            fwrite($target, $prefix . $buffered);
            $buffered = '';
        },
    ];
}

function abortSiblingSteps(?array $abortController): void
{
    if ($abortController !== null && !$abortController['aborted']) {
        $abortController['aborted'] = true;
    }
}

function runNodeStep(string $label, array $args, int $timeoutMs, array $params = []): void
{
    $abortController = $params['abortController'] ?? null;
    $proc = proc_open(
        'node ' . implode(' ', array_map('escapeshellarg', $args)),
        [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ],
        $pipes,
        REPO_ROOT,
        null,
        ['bypass_shell' => true]
    );

    if ($proc === false) {
        throw new \Exception($label . ' failed to start: process could not be created');
    }

    $settled = false;
    $stdoutWriter = createPrefixedOutputWriter($label, fopen('php://stdout', 'w'));
    $stderrWriter = createPrefixedOutputWriter($label, fopen('php://stderr', 'w'));

    $timer = null;
    $timerCallback = function () use (&$timer, &$settled, $label, $timeoutMs, $abortController, $stdoutWriter, $stderrWriter, $proc) {
        if ($settled) {
            return;
        }
        proc_terminate($proc);
        $settled = true;
        $stdoutWriter['flush']();
        $stderrWriter['flush']();
        abortSiblingSteps($abortController);
        throw new \Exception($label . ' timed out after ' . $timeoutMs . 'ms');
    };

    $timer = null;
    if ($timeoutMs > 0) {
        $timer = setTimeout($timeoutMs / 1000, $timerCallback);
    }

    $readers = [];
    $readers[] = [
        'pipe' => $pipes[1],
        'writer' => $stdoutWriter,
    ];
    $readers[] = [
        'pipe' => $pipes[2],
        'writer' => $stderrWriter,
    ];

    $bufferedData = '';
    $bufferedErr = '';

    $start = microtime(true);
    while (true) {
        $read = [];
        foreach ($readers as $reader) {
            $read[] = $reader['pipe'];
        }

        $write = [];
        $except = [];
        $numChanged = stream_select($read, $write, $except, 0, 100000); // 100ms

        if ($numChanged > 0) {
            foreach ($read as $pipe) {
                foreach ($readers as $reader) {
                    if ($reader['pipe'] === $pipe) {
                        $chunk = fread($pipe, 8192);
                        if ($chunk === '' || $chunk === false) {
                            continue 2;
                        }
                        $reader['writer']['write']($chunk);
                    }
                }
            }
        }

        $status = proc_get_status($proc);
        if (!$status['running']) {
            break;
        }

        if ($timeoutMs > 0 && (microtime(true) - $start) * 1000 > $timeoutMs) {
            $timerCallback();
        }

        if (isset($abortController) && $abortController['aborted']) {
            proc_terminate($proc);
            $settled = true;
            $stdoutWriter['flush']();
            $stderrWriter['flush']();
            abortSiblingSteps($abortController);
            throw new \Exception($label . ' canceled after sibling failure');
        }
    }

    if ($timer !== null) {
        clearTimeout($timer);
    }

    $exitCode = proc_close($proc);
    $settled = true;
    $stdoutWriter['flush']();
    $stderrWriter['flush']();

    if ($exitCode !== 0) {
        abortSiblingSteps($abortController);
        throw new \Exception($label . ' failed with exit code ' . ($exitCode ?? 1));
    }
}

function runNodeStepsInParallel(array $steps): void
{
    $abortController = ['aborted' => false];
    $results = [];
    $processes = [];

    foreach ($steps as $step) {
        $proc = proc_open(
            'node ' . implode(' ', array_map('escapeshellarg', $step['args'])),
            [
                0 => ['pipe', 'r'],
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w'],
            ],
            $pipes,
            REPO_ROOT,
            null,
            ['bypass_shell' => true]
        );
        if ($proc === false) {
            throw new \Exception($step['label'] . ' failed to start: process could not be created');
        }

        $processes[] = [
            'label' => $step['label'],
            'proc' => $proc,
            'pipes' => $pipes,
            'timeout' => $step['timeoutMs'],
            'start' => microtime(true),
            'abortController' => &$abortController,
        ];
    }

    $running = true;
    while ($running) {
        $running = false;
        foreach ($processes as &$procData) {
            if ($procData['proc'] === null) {
                continue;
            }
            $running = true;

            $status = proc_get_status($procData['proc']);
            if (!$status['running']) {
                $exitCode = proc_close($procData['proc']);
                $procData['proc'] = null;
                if ($exitCode !== 0) {
                    throw new \Exception($procData['label'] . ' failed with exit code ' . ($exitCode ?? 1));
                }
                continue;
            }

            // Read stdout and stderr
            $stdoutWriter = createPrefixedOutputWriter($procData['label'], fopen('php://stdout', 'w'));
            $stderrWriter = createPrefixedOutputWriter($procData['label'], fopen('php://stderr', 'w'));

            $read = [$procData['pipes'][1], $procData['pipes'][2]];
            $write = [];
            $except = [];
            $numChanged = stream_select($read, $write, $except, 0, 100000);

            if ($numChanged > 0) {
                foreach ($read as $pipe) {
                    if ($pipe === $procData['pipes'][1]) {
                        $chunk = fread($pipe, 8192);
                        if ($chunk !== '' && $chunk !== false) {
                            $stdoutWriter['write']($chunk);
                        }
                    } elseif ($pipe === $procData['pipes'][2]) {
                        $chunk = fread($pipe, 8192);
                        if ($chunk !== '' && $chunk !== false) {
                            $stderrWriter['write']($chunk);
                        }
                    }
                }
            }

            // Check timeout
            if ($procData['timeout'] > 0 && (microtime(true) - $procData['start']) * 1000 > $procData['timeout']) {
                proc_terminate($procData['proc']);
                $procData['proc'] = null;
                throw new \Exception($procData['label'] . ' timed out after ' . $procData['timeout'] . 'ms');
            }

            // Check abort
            if ($abortController['aborted']) {
                proc_terminate($procData['proc']);
                $procData['proc'] = null;
                throw new \Exception($procData['label'] . ' canceled after sibling failure');
            }
        }
        unset($procData);

        if (!$running) {
            break;
        }
        usleep(100000);
    }
}

function main(array $argv = []): void
{
    try {
        $mode = parseMode($argv);

        $rootDtsFresh = isArtifactSetFresh([
            'inputPaths' => ROOT_DTS_INPUTS,
            'outputPaths' => ROOT_DTS_OUTPUTS,
            'includeFile' => 'isRelevantTypeInput',
        ]);

        $packageDtsFresh = isArtifactSetFresh([
            'inputPaths' => PACKAGE_DTS_INPUTS,
            'outputPaths' => PACKAGE_DTS_OUTPUTS,
            'includeFile' => 'isRelevantTypeInput',
        ]);

        $entryShimsFresh = isArtifactSetFresh([
            'inputPaths' => array_merge(ENTRY_SHIMS_INPUTS, [
                'dist/plugin-sdk/.tsbuildinfo',
                'packages/plugin-sdk/dist/.tsbuildinfo',
            ]),
            'outputPaths' => ['dist/plugin-sdk/.boundary-entry-shims.stamp'],
        ]);

        $pendingSteps = [];

        if ($mode === 'all') {
            if (!$rootDtsFresh) {
                removeIncrementalStateForMissingOutput([
                    'outputPaths' => ROOT_DTS_OUTPUTS,
                    'tsBuildInfoPath' => 'dist/plugin-sdk/.tsbuildinfo',
                ]);
                $pendingSteps[] = [
                    'label' => 'plugin-sdk boundary dts',
                    'args' => [TSC_BIN, '-p', 'tsconfig.plugin-sdk.dts.json'],
                    'timeoutMs' => 300_000,
                ];
            } else {
                fwrite(STDOUT, "[plugin-sdk boundary dts] fresh; skipping\n");
            }
        }

        if (!$packageDtsFresh) {
            removeIncrementalStateForMissingOutput([
                'outputPaths' => PACKAGE_DTS_OUTPUTS,
                'tsBuildInfoPath' => 'packages/plugin-sdk/dist/.tsbuildinfo',
            ]);
            $pendingSteps[] = [
                'label' => 'plugin-sdk package boundary dts',
                'args' => [TSC_BIN, '-p', 'packages/plugin-sdk/tsconfig.json'],
                'timeoutMs' => 300_000,
            ];
        } else {
            fwrite(STDOUT, "[plugin-sdk package boundary dts] fresh; skipping\n");
        }

        if (count($pendingSteps) > 0) {
            runNodeStepsInParallel($pendingSteps);
        }

        if ($mode === 'all' && (!$entryShimsFresh || count($pendingSteps) > 0)) {
            runNodeStep(
                'plugin-sdk boundary root shims',
                ['--import', 'tsx', realpath(REPO_ROOT . '/scripts/write-plugin-sdk-entry-dts.ts')],
                120_000
            );
        } elseif ($mode === 'all') {
            fwrite(STDOUT, "[plugin-sdk boundary root shims] fresh; skipping\n");
        }
    } catch (\Throwable $error) {
        fwrite(STDERR, $error->getMessage() . "\n");
        exit(1);
    }
}

// Entry point
if (php_sapi_name() === 'cli' && (isset($argv[0]) && basename($argv[0]) === basename(__FILE__))) {
    main($argv);
}
