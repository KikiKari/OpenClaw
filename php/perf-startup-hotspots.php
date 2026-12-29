<?php
// abstraction-provenance: {"artifact_sha256": "087492493861db75a483aad21ec50c1f2fcca42a4e183df74f5c905024c537c7", "source_sha256": "55408b572fd0e3d68f1f7059db797774eafe6728c992409ac3d2eab75e6710aa", "target_language": "php"}
// perf-startup-hotspots.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/apps/android/scripts/perf-startup-hotspots.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
$scriptDir = __DIR__;
$androidDir = dirname($scriptDir);

$package = 'ai.openclaw.app';
$activity = '.MainActivity';
$durationSeconds = '10';
$outputPerfData = '';

function usage(): void
{
    echo <<<'EOF'
Usage:
  ./scripts/perf-startup-hotspots.sh [--package <pkg>] [--activity <activity>] [--duration <sec>] [--out <perf.data>]

Captures startup CPU profile via simpleperf (app_profiler.py), then prints concise hotspot summaries.
Default package/activity target OpenClaw Android startup.
EOF;
    echo "\n";
}

function fail(string $message, int $status): never
{
    fwrite(STDERR, $message . "\n");
    exit($status);
}

function findExecutable(string $name): ?string
{
    $path = getenv('PATH') ?: '';
    foreach (explode(PATH_SEPARATOR, $path) as $directory) {
        $candidate = rtrim($directory, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . $name;
        if (is_file($candidate) && is_executable($candidate)) {
            return $candidate;
        }
    }
    return null;
}

function runCommand(
    array $command,
    ?string $cwd = null,
    ?string $stdoutFile = null,
    ?string $stderrFile = null
): int {
    $descriptors = [
        0 => ['file', '/dev/null', 'r'],
        1 => ['file', $stdoutFile ?? '/dev/null', 'w'],
        2 => ['file', $stderrFile ?? '/dev/null', 'w'],
    ];

    $process = @proc_open($command, $descriptors, $pipes, $cwd);
    if (!is_resource($process)) {
        return 127;
    }

    return proc_close($process);
}

function runCapture(array $command, ?string $cwd = null): array
{
    $stdoutFile = tempnam(sys_get_temp_dir(), 'php-capture-out-');
    $stderrFile = tempnam(sys_get_temp_dir(), 'php-capture-err-');
    if ($stdoutFile === false || $stderrFile === false) {
        fail("Unable to create temporary files.", 1);
    }

    $status = runCommand($command, $cwd, $stdoutFile, $stderrFile);
    $stdout = file_get_contents($stdoutFile);
    $stderr = file_get_contents($stderrFile);
    @unlink($stdoutFile);
    @unlink($stderrFile);

    return [$status, $stdout === false ? '' : $stdout, $stderr === false ? '' : $stderr];
}

function removeDirectory(string $directory): void
{
    if (!is_dir($directory)) {
        return;
    }

    $items = scandir($directory);
    if ($items !== false) {
        foreach ($items as $item) {
            if ($item === '.' || $item === '..') {
                continue;
            }
            $path = $directory . DIRECTORY_SEPARATOR . $item;
            if (is_dir($path) && !is_link($path)) {
                removeDirectory($path);
            } else {
                @unlink($path);
            }
        }
    }

    @rmdir($directory);
}

function makeTemporaryDirectory(): string
{
    $base = rtrim(sys_get_temp_dir(), DIRECTORY_SEPARATOR);
    for ($attempt = 0; $attempt < 100; $attempt++) {
        $directory = $base . DIRECTORY_SEPARATOR . 'openclaw-android-hotspots.'
            . bin2hex(random_bytes(3));
        if (@mkdir($directory, 0700)) {
            return $directory;
        }
    }

    fail("Unable to create temporary directory.", 1);
}

function tailLines(string $path, int $count): string
{
    $contents = @file_get_contents($path);
    if ($contents === false || $contents === '') {
        return '';
    }

    $lines = preg_split('/(?<=\n)/', $contents, -1, PREG_SPLIT_NO_EMPTY);
    if ($lines === false) {
        return '';
    }

    return implode('', array_slice($lines, -$count));
}

function csvRowsAfterHeader(string $path): array
{
    $contents = @file_get_contents($path);
    if ($contents === false || $contents === '') {
        return [];
    }

    $lines = preg_split('/\r?\n/', $contents);
    if ($lines === false) {
        return [];
    }

    $started = false;
    $rows = [];
    foreach ($lines as $line) {
        if (!$started && str_starts_with($line, 'Overhead|')) {
            $started = true;
        }
        if ($started) {
            $rows[] = $line;
        }
    }

    // Matches `tail -n +2`: discard the CSV header row.
    return array_slice($rows, 1);
}

for ($i = 1, $argc = count($argv); $i < $argc;) {
    $argument = $argv[$i];
    switch ($argument) {
        case '--package':
            $package = $argv[$i + 1] ?? '';
            $i += 2;
            break;
        case '--activity':
            $activity = $argv[$i + 1] ?? '';
            $i += 2;
            break;
        case '--duration':
            $durationSeconds = $argv[$i + 1] ?? '';
            $i += 2;
            break;
        case '--out':
            $outputPerfData = $argv[$i + 1] ?? '';
            $i += 2;
            break;
        case '-h':
        case '--help':
            usage();
            exit(0);
        default:
            fwrite(STDERR, "Unknown arg: {$argument}\n");
            usage();
            exit(2);
    }
}

if (findExecutable('uv') === null) {
    fail("uv required but missing.", 1);
}

$adb = findExecutable('adb');
if ($adb === null) {
    fail("adb required but missing.", 1);
}

if ($outputPerfData === '') {
    $outputPerfData = '/tmp/openclaw-startup-' . date('Ymd-His') . '.perf.data';
}

[$adbStatus, $adbOutput] = runCapture([$adb, 'devices']);
if ($adbStatus !== 0) {
    exit($adbStatus);
}

$deviceCount = 0;
$deviceLines = preg_split('/\r?\n/', $adbOutput);
if ($deviceLines !== false) {
    foreach (array_slice($deviceLines, 1) as $line) {
        $fields = preg_split('/\s+/', trim($line));
        if ($fields !== false && count($fields) >= 2 && $fields[1] === 'device') {
            $deviceCount++;
        }
    }
}

if ($deviceCount < 1) {
    fail("No connected Android device (adb state=device).", 1);
}

$simpleperfDir = '';
$ndkHome = getenv('ANDROID_NDK_HOME') ?: '';
$ndkRoot = getenv('ANDROID_NDK_ROOT') ?: '';

if ($ndkHome !== '' && is_file($ndkHome . '/simpleperf/app_profiler.py')) {
    $simpleperfDir = $ndkHome . '/simpleperf';
} elseif ($ndkRoot !== '' && is_file($ndkRoot . '/simpleperf/app_profiler.py')) {
    $simpleperfDir = $ndkRoot . '/simpleperf';
} else {
    $home = getenv('HOME') ?: '';
    $ndkDirectories = glob($home . '/Library/Android/sdk/ndk/*/simpleperf', GLOB_ONLYDIR) ?: [];
    usort($ndkDirectories, 'strnatcmp');
    if ($ndkDirectories !== []) {
        $latestSimpleperf = $ndkDirectories[count($ndkDirectories) - 1];
        if (is_file($latestSimpleperf . '/app_profiler.py')) {
            $simpleperfDir = $latestSimpleperf;
        }
    }
}

if ($simpleperfDir === '') {
    fail(
        "simpleperf not found. Set ANDROID_NDK_HOME or install NDK under ~/Library/Android/sdk/ndk/.",
        1
    );
}

$appProfiler = $simpleperfDir . '/app_profiler.py';
$reportPy = $simpleperfDir . '/report.py';
$ndkPath = realpath(dirname($simpleperfDir));
if ($ndkPath === false) {
    fail("Unable to resolve NDK path.", 1);
}

$tmpDir = makeTemporaryDirectory();
register_shutdown_function(static function () use ($tmpDir): void {
    removeDirectory($tmpDir);
});

$captureLog = $tmpDir . '/capture.log';
$dsoCsv = $tmpDir . '/dso.csv';
$symbolsCsv = $tmpDir . '/symbols.csv';
$childrenTxt = $tmpDir . '/children.txt';

$installStatus = runCommand(
    ['./gradlew', ':app:installDebug', '--console=plain'],
    $androidDir,
    $tmpDir . '/install.log',
    $tmpDir . '/install.log'
);
if ($installStatus !== 0) {
    exit($installStatus);
}

$uv = findExecutable('uv');
if ($uv === null) {
    fail("uv required but missing.", 1);
}

$captureStatus = runCommand(
    [
        $uv,
        'run',
        '--no-project',
        'python3',
        $appProfiler,
        '-p',
        $package,
        '-a',
        $activity,
        '-o',
        $outputPerfData,
        '--ndk_path',
        $ndkPath,
        '-r',
        "-e task-clock:u -f 1000 -g --duration $durationSeconds",
    ],
    null,
    $captureLog,
    $captureLog
);

if ($captureStatus !== 0) {
    fwrite(STDERR, "simpleperf capture failed. tail(capture_log):\n");
    fwrite(STDERR, tailLines($captureLog, 120));
    exit($captureStatus);
}

$reportCommands = [
    [
        $uv,
        'run',
        '--no-project',
        'python3',
        $reportPy,
        '-i',
        $outputPerfData,
        '--sort',
        'dso',
        '--csv',
        '--csv-separator',
        '|',
        '--include-process-name',
        $package,
    ],
    [
        $uv,
        'run',
        '--no-project',
        'python3',
        $reportPy,
        '-i',
        $outputPerfData,
        '--sort',
        'dso,symbol',
        '--csv',
        '--csv-separator',
        '|',
        '--include-process-name',
        $package,
    ],
    [
        $uv,
        'run',
        '--no-project',
        'python3',
        $reportPy,
        '-i',
        $outputPerfData,
        '--children',
        '--sort',
        'dso,symbol',
        '-n',
        '--percent-limit',
        '0.2',
        '--include-process-name',
        $package,
    ],
];

$reportFiles = [
    [$dsoCsv, $tmpDir . '/report-dso.err'],
    [$symbolsCsv, $tmpDir . '/report-symbols.err'],
    [$childrenTxt, $tmpDir . '/report-children.err'],
];

foreach ($reportCommands as $index => $command) {
    [$stdoutFile, $stderrFile] = $reportFiles[$index];
    $status = runCommand($command, null, $stdoutFile, $stderrFile);
    if ($status !== 0) {
        exit($status);
    }
}

echo "perf_data={$outputPerfData}\n\n";
echo "top_dso_self:\n";
foreach (array_slice(csvRowsAfterHeader($dsoCsv), 0, 10) as $line) {
    $fields = explode('|', $line);
    printf("  %s  %s\n", $fields[0] ?? '', $fields[1] ?? '');
}

echo "\ntop_symbols_self:\n";
foreach (array_slice(csvRowsAfterHeader($symbolsCsv), 0, 20) as $line) {
    $fields = explode('|', $line);
    printf("  %s  %s :: %s\n", $fields[0] ?? '', $fields[1] ?? '', $fields[2] ?? '');
}

echo "\napp_path_clues_children:\n";
$childrenContents = @file_get_contents($childrenTxt);
if ($childrenContents !== false && $childrenContents !== '') {
    $patterns = [
        '/androidx\.compose/',
        '/MainActivity/',
        '/NodeRuntime/',
        '/NodeForegroundService/',
        '/SecurePrefs/',
        '/WebView/',
        '/libwebviewchromium/',
    ];
    $printed = 0;
    foreach (preg_split('/\r?\n/', $childrenContents) ?: [] as $line) {
        foreach ($patterns as $pattern) {
            if (preg_match($pattern, $line) === 1) {
                echo $line . "\n";
                $printed++;
                break;
            }
        }
        if ($printed >= 20) {
            break;
        }
    }
}
