<?php
// abstraction-provenance: {"artifact_sha256": "2ce354eda761c21175724c9bc164632dd09a5d03f7232962b905cdaa4f0949a2", "source_sha256": "93ecf5d3490bf6c88b3f288ec409b9375009242d467e26772ba3a10251e1d9b7", "target_language": "php"}
// profile-extension-memory.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/profile-extension-memory.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
const DEFAULT_CONCURRENCY = 6;
const DEFAULT_TIMEOUT_MS = 90000;
const DEFAULT_COMBINED_TIMEOUT_MS = 180000;
const DEFAULT_TOP = 10;
const RSS_MARKER = '__OPENCLAW_MAX_RSS_KB__=';

function printHelp(): void
{
    echo <<<HELP
Usage: php scripts/profile-extension-memory.php [options]

Profiles peak RSS for built bundled plugin entrypoints.
Run pnpm build first if you want stats for the latest source changes.

Options:
  --extension, -e <id>     Limit profiling to one or more extension ids (repeatable)
  --concurrency <n>        Number of per-extension workers (default: 6)
  --timeout-ms <ms>        Per-extension timeout in milliseconds (default: 90000)
  --combined-timeout-ms <ms>
                           Combined-import timeout in milliseconds (default: 180000)
  --top <n>                Show top N entries by delta from baseline (default: 10)
  --json <path>            Write full JSON report to this path
  --skip-combined          Skip the combined all-imports measurement
  --help                   Show this help

Examples:
  pnpm test:extensions:memory
  pnpm test:extensions:memory -- --extension discord
  pnpm test:extensions:memory -- --extension discord --extension telegram --skip-combined

HELP;
}

function parsePositiveInt($raw, string $flagName): int
{
    preg_match('/^\s*[+-]?\d+/', (string) $raw, $matches);
    $parsed = isset($matches[0]) ? (int) trim($matches[0]) : 0;

    if ($parsed <= 0) {
        throw new RuntimeException("{$flagName} must be a positive integer");
    }

    return $parsed;
}

function resolvePath(string $path): string
{
    if ($path === '') {
        return getcwd();
    }

    if ($path[0] === DIRECTORY_SEPARATOR || preg_match('/^[A-Za-z]:[\\\\\/]/', $path)) {
        $absolute = $path;
    } else {
        $absolute = getcwd() . DIRECTORY_SEPARATOR . $path;
    }

    $prefix = '';
    if (preg_match('/^[A-Za-z]:/', $absolute, $match)) {
        $prefix = $match[0];
        $absolute = substr($absolute, strlen($prefix));
    } elseif (str_starts_with($absolute, DIRECTORY_SEPARATOR)) {
        $prefix = DIRECTORY_SEPARATOR;
    }

    $parts = [];
    foreach (preg_split('#[\\\\/]#', $absolute) as $part) {
        if ($part === '' || $part === '.') {
            continue;
        }
        if ($part === '..') {
            array_pop($parts);
            continue;
        }
        $parts[] = $part;
    }

    $joined = implode(DIRECTORY_SEPARATOR, $parts);
    if ($prefix === DIRECTORY_SEPARATOR) {
        return DIRECTORY_SEPARATOR . $joined;
    }
    if ($prefix !== '') {
        return $prefix . DIRECTORY_SEPARATOR . $joined;
    }

    return $joined;
}

function parseArgs(array $argv): array
{
    $options = [
        'extensions' => [],
        'concurrency' => DEFAULT_CONCURRENCY,
        'timeoutMs' => DEFAULT_TIMEOUT_MS,
        'combinedTimeoutMs' => DEFAULT_COMBINED_TIMEOUT_MS,
        'top' => DEFAULT_TOP,
        'jsonPath' => null,
        'skipCombined' => false,
    ];

    for ($index = 0; $index < count($argv); $index++) {
        $arg = $argv[$index];

        switch ($arg) {
            case '--':
                break;

            case '--extension':
            case '-e':
                $next = $argv[$index + 1] ?? null;
                if (!$next) {
                    throw new RuntimeException("{$arg} requires a value");
                }
                $options['extensions'][] = $next;
                $index++;
                break;

            case '--concurrency':
                $options['concurrency'] = parsePositiveInt($argv[$index + 1] ?? null, $arg);
                $index++;
                break;

            case '--timeout-ms':
                $options['timeoutMs'] = parsePositiveInt($argv[$index + 1] ?? null, $arg);
                $index++;
                break;

            case '--combined-timeout-ms':
                $options['combinedTimeoutMs'] = parsePositiveInt($argv[$index + 1] ?? null, $arg);
                $index++;
                break;

            case '--top':
                $options['top'] = parsePositiveInt($argv[$index + 1] ?? null, $arg);
                $index++;
                break;

            case '--json':
                $next = $argv[$index + 1] ?? null;
                if (!$next) {
                    throw new RuntimeException("{$arg} requires a value");
                }
                $options['jsonPath'] = resolvePath($next);
                $index++;
                break;

            case '--skip-combined':
                $options['skipCombined'] = true;
                break;

            case '--help':
            case '-h':
                printHelp();
                exit(0);

            default:
                throw new RuntimeException("Unknown argument: {$arg}");
        }
    }

    return $options;
}

function parseMaxRssMb(string $stderr): ?float
{
    preg_match_all('/^' . preg_quote(RSS_MARKER, '/') . '(\d+)\s*$/m', $stderr, $matches);
    if (empty($matches[1])) {
        return null;
    }

    return ((float) end($matches[1])) / 1024;
}

function summarizeStderr(string $stderr, int $lines = 8): string
{
    $trimmed = trim($stderr);
    if ($trimmed === '') {
        return '';
    }

    $filtered = array_values(array_filter(
        explode("\n", $trimmed),
        static fn(string $line): bool => $line !== ''
    ));

    return implode("\n", array_slice($filtered, 0, $lines));
}

function buildImportBody(array $entryFiles, string $label): string
{
    $imports = [];
    foreach ($entryFiles as $filePath) {
        $imports[] = 'await import(' . json_encode($filePath, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE) . ');';
    }

    return implode("\n", $imports)
        . "\nconsole.log(" . json_encode($label) . ");\nprocess.exit(0);\n";
}

function startCase(array $config): array
{
    $nodeBinary = getenv('NODE_BINARY');
    if ($nodeBinary === false || $nodeBinary === '') {
        $nodeBinary = 'node';
    }

    $command = [
        $nodeBinary,
        '--import',
        $config['hookPath'],
        '--input-type=module',
        '--eval',
        $config['body'],
    ];

    $descriptors = [
        0 => ['file', '/dev/null', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes, $config['repoRoot'], $config['env']);
    if (!is_resource($process)) {
        throw new RuntimeException('Failed to start Node.js process');
    }

    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    return [
        'process' => $process,
        'pipes' => [1 => $pipes[1], 2 => $pipes[2]],
        'stdout' => '',
        'stderr' => '',
        'name' => $config['name'],
        'startedAt' => hrtime(true),
        'timeoutMs' => $config['timeoutMs'],
        'timedOut' => false,
        'processDone' => false,
        'exitCode' => null,
        'signal' => null,
    ];
}

function pollCases(array &$states): array
{
    $read = [];
    $streamOwners = [];

    foreach ($states as $key => &$state) {
        if (!$state['timedOut'] && !$state['processDone']) {
            $elapsedMs = (hrtime(true) - $state['startedAt']) / 1000000;
            if ($elapsedMs >= $state['timeoutMs']) {
                $state['timedOut'] = true;
                @proc_terminate($state['process'], 9);
            }
        }

        foreach ([1, 2] as $pipeNumber) {
            $pipe = $state['pipes'][$pipeNumber] ?? null;
            if (is_resource($pipe)) {
                $read[] = $pipe;
                $streamOwners[(int) $pipe] = [$key, $pipeNumber];
            }
        }
    }
    unset($state);

    if ($read !== []) {
        $write = null;
        $except = null;
        @stream_select($read, $write, $except, 0, 100000);

        foreach ($read as $stream) {
            $owner = $streamOwners[(int) $stream] ?? null;
            if ($owner === null || !isset($states[$owner[0]])) {
                continue;
            }

            [$key, $pipeNumber] = $owner;
            $data = stream_get_contents($stream);
            if ($data !== false && $data !== '') {
                if ($pipeNumber === 1) {
                    $states[$key]['stdout'] .= $data;
                } else {
                    $states[$key]['stderr'] .= $data;
                }
            }
        }
    } else {
        usleep(100000);
    }

    $completed = [];
    foreach ($states as $key => &$state) {
        $status = proc_get_status($state['process']);
        if (!$status['running'] && !$state['processDone']) {
            $state['processDone'] = true;
            $state['exitCode'] = $status['exitcode'];
            $state['signal'] = $status['signaled'] ? $status['termsig'] : null;
        }

        foreach ([1, 2] as $pipeNumber) {
            $pipe = $state['pipes'][$pipeNumber] ?? null;
            if (!is_resource($pipe)) {
                continue;
            }

            $data = stream_get_contents($pipe);
            if ($data !== false && $data !== '') {
                if ($pipeNumber === 1) {
                    $state['stdout'] .= $data;
                } else {
                    $state['stderr'] .= $data;
                }
            }

            if (feof($pipe)) {
                fclose($pipe);
                $state['pipes'][$pipeNumber] = null;
            }
        }

        if (
            $state['processDone']
            && !is_resource($state['pipes'][1])
            && !is_resource($state['pipes'][2])
        ) {
            $closedCode = proc_close($state['process']);
            if ($state['signal'] !== null) {
                $state['exitCode'] = null;
            } elseif ($state['exitCode'] === null || $state['exitCode'] < 0) {
                $state['exitCode'] = $closedCode;
            }

            $state['maxRssMb'] = parseMaxRssMb($state['stderr']);
            $completed[$key] = $state;
            unset($states[$key]);
        }
    }
    unset($state);

    return $completed;
}

function runCase(array $config): array
{
    $states = [0 => startCase($config)];
    while ($states !== []) {
        $completed = pollCases($states);
        if (isset($completed[0])) {
            return $completed[0];
        }
    }

    throw new RuntimeException('Failed to collect process result');
}

function findExtensionEntries(string $repoRoot): array
{
    $extensionsDir = $repoRoot . DIRECTORY_SEPARATOR . 'dist' . DIRECTORY_SEPARATOR . 'extensions';
    if (!is_dir($extensionsDir)) {
        throw new RuntimeException('dist/extensions not found. Run pnpm build first.');
    }

    $entries = [];
    foreach (scandir($extensionsDir) ?: [] as $dir) {
        if ($dir === '.' || $dir === '..') {
            continue;
        }

        $file = $extensionsDir . DIRECTORY_SEPARATOR . $dir . DIRECTORY_SEPARATOR . 'index.js';
        if (is_file($file)) {
            $entries[] = ['dir' => $dir, 'file' => $file];
        }
    }

    usort($entries, static fn(array $a, array $b): int => strcmp($a['dir'], $b['dir']));

    if (count($entries) === 0) {
        throw new RuntimeException('No built bundled plugin entrypoints found in the dist plugin tree');
    }

    return $entries;
}

function createTempDirectory(): string
{
    $base = sys_get_temp_dir() . DIRECTORY_SEPARATOR . 'openclaw-extension-memory-';

    do {
        $path = $base . bin2hex(random_bytes(8));
    } while (file_exists($path));

    if (!mkdir($path, 0700)) {
        throw new RuntimeException('Failed to create temporary directory');
    }

    return $path;
}

function removeDirectory(string $path): void
{
    if (!is_dir($path)) {
        @unlink($path);
        return;
    }

    $iterator = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($path, FilesystemIterator::SKIP_DOTS),
        RecursiveIteratorIterator::CHILD_FIRST
    );

    foreach ($iterator as $item) {
        if ($item->isDir() && !$item->isLink()) {
            @rmdir($item->getPathname());
        } else {
            @unlink($item->getPathname());
        }
    }

    @rmdir($path);
}

function statusFor(array $result): string
{
    if ($result['timedOut']) {
        return 'timeout';
    }

    return $result['exitCode'] === 0 ? 'ok' : 'fail';
}

function main(): void
{
    $options = parseArgs(array_slice($GLOBALS['argv'], 1));
    $repoRoot = getcwd();
    $allEntries = findExtensionEntries($repoRoot);

    if (count($options['extensions']) === 0) {
        $selectedEntries = $allEntries;
    } else {
        $selectedEntries = array_values(array_filter(
            $allEntries,
            static fn(array $entry): bool => in_array($entry['dir'], $options['extensions'], true)
        ));
    }

    $missing = array_values(array_filter(
        $options['extensions'],
        static fn(string $id): bool => !array_filter(
            $allEntries,
            static fn(array $entry): bool => $entry['dir'] === $id
        )
    ));

    if (count($missing) > 0) {
        throw new RuntimeException('Unknown built extension ids: ' . implode(', ', $missing));
    }
    if (count($selectedEntries) === 0) {
        throw new RuntimeException('No extensions selected for profiling');
    }

    $tmpHome = createTempDirectory();
    $hookPath = $tmpHome . DIRECTORY_SEPARATOR . 'measure-rss.mjs';
    $jsonPath = $options['jsonPath'] ?? (sys_get_temp_dir() . DIRECTORY_SEPARATOR . 'openclaw-extension-memory.json');

    $hook = implode("\n", [
        "process.on('exit', () => {",
        "  const usage = typeof process.resourceUsage === 'function' ? process.resourceUsage() : null;",
        "  if (usage && typeof usage.maxRSS === 'number') console.error('" . RSS_MARKER . "' + String(usage.maxRSS));",
        '});',
        '',
    ]);
    if (file_put_contents($hookPath, $hook) === false) {
        removeDirectory($tmpHome);
        throw new RuntimeException('Failed to write RSS measurement hook');
    }

    $env = getenv();
    if (!is_array($env)) {
        $env = [];
    }
    $env['HOME'] = $tmpHome;
    $env['USERPROFILE'] = $tmpHome;
    $env['XDG_CONFIG_HOME'] = $tmpHome . DIRECTORY_SEPARATOR . '.config';
    $env['XDG_DATA_HOME'] = $tmpHome . DIRECTORY_SEPARATOR . '.local' . DIRECTORY_SEPARATOR . 'share';
    $env['XDG_CACHE_HOME'] = $tmpHome . DIRECTORY_SEPARATOR . '.cache';
    $env['NODE_DISABLE_COMPILE_CACHE'] = '1';
    $env['OPENCLAW_NO_RESPAWN'] = '1';
    if (!isset($env['TERM'])) {
        $env['TERM'] = 'dumb';
    }
    if (!isset($env['LANG'])) {
        $env['LANG'] = 'C.UTF-8';
    }

    try {
        $baseline = runCase([
            'repoRoot' => $repoRoot,
            'env' => $env,
            'hookPath' => $hookPath,
            'name' => 'baseline',
            'body' => 'process.exit(0)',
            'timeoutMs' => $options['timeoutMs'],
        ]);

        $combined = $options['skipCombined']
            ? null
            : runCase([
                'repoRoot' => $repoRoot,
                'env' => $env,
                'hookPath' => $hookPath,
                'name' => 'combined',
                'body' => buildImportBody(
                    array_column($selectedEntries, 'file'),
                    'IMPORTED_ALL'
                ),
                'timeoutMs' => $options['combinedTimeoutMs'],
            ]);

        $pending = $selectedEntries;
        $nextIndex = 0;
        $active = [];
        $results = [];

        while ($pending !== [] || $active !== []) {
            while ($pending !== [] && count($active) < min($options['concurrency'], count($selectedEntries))) {
                $entry = array_shift($pending);
                $active[$nextIndex] = startCase([
                    'repoRoot' => $repoRoot,
                    'env' => $env,
                    'hookPath' => $hookPath,
                    'name' => $entry['dir'],
                    'body' => buildImportBody([$entry['file']], 'IMPORTED'),
                    'timeoutMs' => $options['timeoutMs'],
                ]);
                $active[$nextIndex]['entry'] = $entry;
                $nextIndex++;
            }

            $completed = pollCases($active);
            foreach ($completed as $result) {
                $entry = $result['entry'];
                $status = statusFor($result);
                $results[] = [
                    'dir' => $entry['dir'],
                    'file' => $entry['file'],
                    'status' => $status,
                    'maxRssMb' => $result['maxRssMb'],
                    'deltaFromBaselineMb' => $result['maxRssMb'] !== null && $baseline['maxRssMb'] !== null
                        ? $result['maxRssMb'] - $baseline['maxRssMb']
                        : null,
                    'stderrPreview' => summarizeStderr($result['stderr']),
                ];

                $rss = $result['maxRssMb'] === null
                    ? 'n/a'
                    : number_format($result['maxRssMb'], 1, '.', '') . ' MB';
                echo "[extension-memory] {$entry['dir']}: {$status} {$rss}\n";
            }
        }

        usort($results, static fn(array $a, array $b): int => strcmp($a['dir'], $b['dir']));

        $top = array_values(array_filter(
            $results,
            static fn(array $entry): bool => $entry['status'] === 'ok'
                && is_float($entry['deltaFromBaselineMb'])
        ));
        usort(
            $top,
            static fn(array $a, array $b): int => $b['deltaFromBaselineMb'] <=> $a['deltaFromBaselineMb']
        );
        $top = array_slice($top, 0, $options['top']);

        $report = [
            'generatedAt' => gmdate('Y-m-d\TH:i:s') . sprintf('.%03dZ', (int) ((microtime(true) * 1000) % 1000)),
            'repoRoot' => $repoRoot,
            'selectedExtensions' => array_column($selectedEntries, 'dir'),
            'baseline' => [
                'status' => statusFor($baseline),
                'maxRssMb' => $baseline['maxRssMb'],
            ],
            'combined' => $combined === null
                ? null
                : [
                    'status' => statusFor($combined),
                    'maxRssMb' => $combined['maxRssMb'],
                    'stderrPreview' => summarizeStderr($combined['stderr'], 12),
                ],
            'counts' => [
                'totalEntries' => count($selectedEntries),
                'ok' => count(array_filter($results, static fn(array $entry): bool => $entry['status'] === 'ok')),
                'fail' => count(array_filter($results, static fn(array $entry): bool => $entry['status'] === 'fail')),
                'timeout' => count(array_filter($results, static fn(array $entry): bool => $entry['status'] === 'timeout')),
            ],
            'options' => [
                'concurrency' => $options['concurrency'],
                'timeoutMs' => $options['timeoutMs'],
                'combinedTimeoutMs' => $options['combinedTimeoutMs'],
                'skipCombined' => $options['skipCombined'],
            ],
            'topByDeltaMb' => $top,
            'results' => $results,
        ];

        $json = json_encode(
            $report,
            JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE
        );
        if ($json === false || file_put_contents($jsonPath, $json . "\n") === false) {
            throw new RuntimeException("Failed to write JSON report to {$jsonPath}");
        }

        echo "[extension-memory] report: {$jsonPath}\n";

        $summary = [
            'baselineMb' => $report['baseline']['maxRssMb'],
            'combinedMb' => $report['combined']['maxRssMb'] ?? null,
            'counts' => $report['counts'],
            'topByDeltaMb' => $report['topByDeltaMb'],
        ];
        echo json_encode(
            $summary,
            JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE
        ) . "\n";
    } finally {
        removeDirectory($tmpHome);
    }
}

try {
    main();
} catch (Throwable $error) {
    fwrite(STDERR, '[extension-memory] ' . $error->getMessage() . "\n");
    exit(1);
}
