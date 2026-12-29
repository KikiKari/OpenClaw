<?php
// abstraction-provenance: {"artifact_sha256": "a8eb573e7792f8047f665ada109f918b31ff79e789dcc6279ce34fc5e58c3f32", "source_sha256": "9da46bf831d7d99c68850d766b0c55de71b630dac716192c623cc171a4285e04", "target_language": "php"}
// perf-online-benchmark.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/apps/android/scripts/perf-online-benchmark.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

function usage(): void
{
    echo <<<'EOF'
Usage:
  ./scripts/perf-online-benchmark.php [options]

Measures the fully-online Android app path on a connected device/emulator.
Assumes the app can reach a live gateway and will show "Connected" in the UI.

Options:
  --device <serial>          adb device serial
  --package <pkg>            package name (default: ai.openclaw.app)
  --activity <activity>      launch activity (default: .MainActivity)
  --skip-install             skip :app:installDebug
  --launch-runs <n>          launch-to-connected runs (default: 4)
  --screen-loops <n>         screen benchmark loops (default: 6)
  --chat-loops <n>           chat benchmark loops (default: 8)
  --screen-mode <mode>       transition | scroll (default: transition)
  --chat-mode <mode>         session-switch | scroll (default: session-switch)
  -h, --help                 show help
EOF;
}

function failWithCode(string $message, int $code = 1): never
{
    fwrite(STDERR, $message . PHP_EOL);
    throw new RuntimeException('', $code);
}

function requireCommand(string $name): string
{
    $path = trim((string)shell_exec('command -v ' . escapeshellarg($name) . ' 2>/dev/null'));
    if ($path === '') {
        failWithCode("$name required but missing.");
    }
    return $path;
}

/**
 * Run a command and return its standard output.
 *
 * @param list<string> $command
 */
function runCommand(array $command, ?string $cwd = null, bool $check = true): string
{
    $process = proc_open(
        $command,
        [
            0 => ['file', '/dev/null', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ],
        $pipes,
        $cwd
    );

    if (!is_resource($process)) {
        throw new RuntimeException('Failed to start command: ' . implode(' ', $command));
    }

    $stdout = stream_get_contents($pipes[1]);
    $stderr = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    $status = proc_close($process);

    if ($check && $status !== 0) {
        throw new RuntimeException(trim($stderr) !== '' ? trim($stderr) : 'Command failed: ' . implode(' ', $command));
    }

    return $stdout === false ? '' : $stdout;
}

function pauseSeconds(float $seconds): void
{
    if ($seconds > 0) {
        usleep((int)round($seconds * 1_000_000));
    }
}

/** @param list<string> $arguments */
function adbCommand(array $arguments): string
{
    global $adbPath, $deviceSerial;

    $command = [$adbPath];
    if ($deviceSerial !== '') {
        $command[] = '-s';
        $command[] = $deviceSerial;
    }
    return runCommand(array_merge($command, $arguments));
}

function appendSummary(string $line): void
{
    global $runDir;
    file_put_contents($runDir . '/summary.txt', $line . PHP_EOL, FILE_APPEND);
}

function dumpUi(string $name): string
{
    global $runDir;

    $file = $runDir . '/ui-' . $name . '.xml';
    adbCommand(['shell', 'uiautomator', 'dump', '/sdcard/' . $name . '.xml']);
    file_put_contents($file, adbCommand(['shell', 'cat', '/sdcard/' . $name . '.xml']));
    return $file;
}

function uiHas(string $pattern, string $name): bool
{
    $file = dumpUi($name);
    $contents = file_get_contents($file);
    return $contents !== false && @preg_match('~' . $pattern . '~', $contents) === 1;
}

function waitForPattern(string $pattern, string $prefix): bool
{
    global $pollAttempts, $pollIntervalSeconds;

    for ($attempt = 1; $attempt <= (int)$pollAttempts; $attempt++) {
        if (uiHas($pattern, $prefix . '-' . $attempt)) {
            return true;
        }
        pauseSeconds((float)$pollIntervalSeconds);
    }
    return false;
}

function ensureConnected(): void
{
    if (!waitForPattern('text="Connected"', 'connected')) {
        failWithCode('App never reached visible Connected state.');
    }
}

function ensureScreenOnline(): void
{
    global $tabScreenX, $tabY;

    adbCommand(['shell', 'input', 'tap', (string)$tabScreenX, (string)$tabY]);
    pauseSeconds(2);
    if (!uiHas('android\.webkit\.WebView', 'screen')) {
        failWithCode('Screen benchmark expected a live WebView.');
    }
}

function ensureChatOnline(): void
{
    global $tabChatX, $tabY;

    adbCommand(['shell', 'input', 'tap', (string)$tabChatX, (string)$tabY]);
    pauseSeconds(2);
    if (!uiHas('Type a message', 'chat')) {
        failWithCode('Chat benchmark expected the live chat composer.');
    }
}

function captureMem(string $file): void
{
    global $package;
    file_put_contents($file, adbCommand(['shell', 'dumpsys', 'meminfo', $package]));
}

/**
 * Start the CPU sampler in a background process.
 *
 * @return resource
 */
function startCpuSampler(string $file, int $samples)
{
    global $adbPath, $deviceSerial, $package;

    file_put_contents($file, '');
    $adbCommand = escapeshellarg($adbPath);
    if ($deviceSerial !== '') {
        $adbCommand .= ' -s ' . escapeshellarg($deviceSerial);
    }

    $awkPath = escapeshellarg(requireCommand('awk'));
    $awkProgram = escapeshellarg('$NF==pkg { print $9 }');
    $command = 'for i in $(seq 1 ' . (int)$samples . '); do '
        . $adbCommand . ' shell top -b -n 1 | '
        . $awkPath . ' -v pkg=' . escapeshellarg($package) . ' ' . $awkProgram
        . ' >> ' . escapeshellarg($file) . '; sleep 0.5; done';

    $process = proc_open(
        $command,
        [
            0 => ['file', '/dev/null', 'r'],
            1 => ['file', '/dev/null', 'w'],
            2 => ['file', '/dev/null', 'w'],
        ],
        $pipes
    );

    if (!is_resource($process)) {
        throw new RuntimeException('Failed to start CPU sampler.');
    }
    return $process;
}

/** @return list<float> */
function numericLines(string $file): array
{
    $contents = file_get_contents($file);
    if ($contents === false) {
        return [];
    }

    $values = [];
    foreach (preg_split('/\R/', trim($contents)) ?: [] as $line) {
        if ($line !== '' && is_numeric(trim($line))) {
            $values[] = (float)trim($line);
        }
    }
    return $values;
}

function summarizeCpu(string $file, string $prefix): void
{
    $values = numericLines($file);
    $count = count($values);
    $average = $count > 0 ? array_sum($values) / $count : 0.0;
    sort($values, SORT_NUMERIC);

    if ($count === 0) {
        $median = 0.0;
        $maximum = '';
    } else {
        $middle = intdiv($count, 2);
        $median = $count % 2 === 1
            ? $values[$middle]
            : ($values[$middle - 1] + $values[$middle]) / 2;
        $maximum = (string)$values[$count - 1];
        if (floor((float)$maximum) === (float)$maximum) {
            $maximum = (string)(int)$maximum;
        }
    }

    appendSummary(sprintf('%s.cpu_avg_pct=%.1f', $prefix, $average));
    appendSummary(sprintf('%s.cpu_median_pct=%.1f', $prefix, $median));
    appendSummary($prefix . '.cpu_peak_pct=' . $maximum);
    appendSummary($prefix . '.cpu_count=' . $count);
}

function summarizeMem(string $file, string $prefix): void
{
    $contents = file_get_contents($file);
    if ($contents === false) {
        return;
    }

    foreach (preg_split('/\R/', $contents) ?: [] as $line) {
        $fields = preg_split('/\s+/', trim($line));
        if (!$fields || $fields[0] === '') {
            continue;
        }

        if (str_contains($line, 'TOTAL PSS:')) {
            appendSummary($prefix . '.pss_kb=' . ($fields[2] ?? ''));
            appendSummary($prefix . '.rss_kb=' . ($fields[5] ?? ''));
        }
        if (str_contains($line, 'Graphics:')) {
            appendSummary($prefix . '.graphics_kb=' . ($fields[1] ?? ''));
        }
        if (str_contains($line, 'WebViews:')) {
            appendSummary($prefix . '.webviews=' . end($fields));
        }
    }
}

function summarizeGfx(string $file, string $prefix): void
{
    $contents = file_get_contents($file);
    if ($contents === false) {
        return;
    }

    foreach (preg_split('/\R/', $contents) ?: [] as $line) {
        $fields = preg_split('/\s+/', trim($line));
        if (!$fields || $fields[0] === '') {
            continue;
        }

        if (str_contains($line, 'Total frames rendered:')) {
            appendSummary($prefix . '.frames=' . ($fields[3] ?? ''));
        }

        if (str_contains($line, 'Janky frames:') && isset($fields[3]) && str_contains($fields[3], '(')) {
            $percentage = preg_replace('/[()%]/', '', $fields[3]);
            appendSummary($prefix . '.janky_frames=' . ($fields[2] ?? ''));
            appendSummary($prefix . '.janky_pct=' . $percentage);
        }

        foreach ([50, 90, 95, 99] as $percentile) {
            if (str_contains($line, $percentile . 'th percentile:')) {
                appendSummary($prefix . '.p' . $percentile . '_ms=' . str_replace('ms', '', $fields[2] ?? ''));
            }
        }
    }
}

function summarizeLaunchRuns(): void
{
    global $runDir;

    $contents = file_get_contents($runDir . '/launch-runs.txt');
    if ($contents === false) {
        return;
    }

    $metrics = [
        'total_time_ms' => [],
        'connected_ms' => [],
    ];

    foreach (preg_split('/\R/', $contents) ?: [] as $line) {
        foreach (array_keys($metrics) as $key) {
            if (preg_match('/(?:^|\s)' . preg_quote($key, '/') . '=([0-9]+)/', $line, $matches)) {
                $metrics[$key][] = (int)$matches[1];
            }
        }
    }

    foreach ($metrics as $key => $values) {
        if (count($values) === 0) {
            continue;
        }

        $name = $key === 'total_time_ms' ? 'total_time' : 'connected';
        appendSummary(sprintf('launch.%s_avg_ms=%.1f', $name, array_sum($values) / count($values)));
        appendSummary('launch.' . $name . '_min_ms=' . min($values));
        appendSummary('launch.' . $name . '_max_ms=' . max($values));
    }
}

function measureLaunch(): void
{
    global $runDir, $launchRuns, $package, $activity, $pollAttempts, $pollIntervalSeconds;

    file_put_contents($runDir . '/launch-runs.txt', '');

    for ($run = 1; $run <= (int)$launchRuns; $run++) {
        adbCommand(['shell', 'am', 'force-stop', $package]);
        pauseSeconds(1);
        $startMs = (int)floor(microtime(true) * 1000);

        $amOutput = adbCommand(['shell', 'am', 'start', '-W', '-n', $package . '/' . $activity]);
        $totalTime = null;
        if (preg_match('/TotalTime:\s*([^\s]+)/', $amOutput, $matches)) {
            $totalTime = preg_replace('/\s/', '', $matches[1]);
        }

        $connectedMs = 'timeout';
        for ($attempt = 1; $attempt <= (int)$pollAttempts; $attempt++) {
            if (uiHas('text="Connected"', 'launch-run-' . $run)) {
                $connectedMs = (string)((int)floor(microtime(true) * 1000) - $startMs);
                break;
            }
            pauseSeconds((float)$pollIntervalSeconds);
        }

        $line = 'run=' . $run
            . ' total_time_ms=' . ($totalTime ?? 'na')
            . ' connected_ms=' . $connectedMs;
        file_put_contents($runDir . '/launch-runs.txt', $line . PHP_EOL, FILE_APPEND);
        echo $line . PHP_EOL;
    }

    summarizeLaunchRuns();
}

function runScreenBenchmark(): void
{
    global $runDir, $package, $screenMode, $screenLoops, $tabScreenX, $tabChatX, $tabY;
    global $centerX, $screenSwipeBottomY, $screenSwipeTopY, $screenSwipeMidY, $screenSwipeLowY;

    ensureScreenOnline();
    captureMem($runDir . '/screen-mem-before.txt');
    adbCommand(['shell', 'dumpsys', 'gfxinfo', $package, 'reset']);

    $sampler = startCpuSampler($runDir . '/screen-cpu.txt', 18);

    if ($screenMode === 'transition') {
        for ($i = 0; $i < (int)$screenLoops; $i++) {
            adbCommand(['shell', 'input', 'tap', (string)$tabScreenX, (string)$tabY]);
            pauseSeconds(1.0);
            adbCommand(['shell', 'input', 'tap', (string)$tabChatX, (string)$tabY]);
            pauseSeconds(0.8);
        }
    } else {
        adbCommand(['shell', 'input', 'tap', (string)$tabScreenX, (string)$tabY]);
        pauseSeconds(1.5);
        for ($i = 0; $i < (int)$screenLoops; $i++) {
            adbCommand(['shell', 'input', 'swipe', (string)$centerX, (string)$screenSwipeBottomY, (string)$centerX, (string)$screenSwipeTopY, '250']);
            pauseSeconds(0.35);
            adbCommand(['shell', 'input', 'swipe', (string)$centerX, (string)$screenSwipeMidY, (string)$centerX, (string)$screenSwipeLowY, '250']);
            pauseSeconds(0.35);
        }
    }

    proc_close($sampler);
    file_put_contents($runDir . '/screen-gfx.txt', adbCommand(['shell', 'dumpsys', 'gfxinfo', $package]));
    captureMem($runDir . '/screen-mem-after.txt');
    summarizeGfx($runDir . '/screen-gfx.txt', 'screen');
    summarizeCpu($runDir . '/screen-cpu.txt', 'screen');
    summarizeMem($runDir . '/screen-mem-before.txt', 'screen.before');
    summarizeMem($runDir . '/screen-mem-after.txt', 'screen.after');
}

function runChatBenchmark(): void
{
    global $runDir, $package, $chatMode, $chatLoops;
    global $chatSessionLeftX, $chatSessionRightX, $chatSessionY, $centerX;
    global $chatSwipeBottomY, $chatSwipeTopY, $chatSwipeMidY;

    ensureChatOnline();
    captureMem($runDir . '/chat-mem-before.txt');
    adbCommand(['shell', 'dumpsys', 'gfxinfo', $package, 'reset']);

    $sampler = startCpuSampler($runDir . '/chat-cpu.txt', 18);

    if ($chatMode === 'session-switch') {
        for ($i = 0; $i < (int)$chatLoops; $i++) {
            adbCommand(['shell', 'input', 'tap', (string)$chatSessionLeftX, (string)$chatSessionY]);
            pauseSeconds(0.8);
            adbCommand(['shell', 'input', 'tap', (string)$chatSessionRightX, (string)$chatSessionY]);
            pauseSeconds(0.8);
        }
    } else {
        for ($i = 0; $i < (int)$chatLoops; $i++) {
            adbCommand(['shell', 'input', 'swipe', (string)$centerX, (string)$chatSwipeBottomY, (string)$centerX, (string)$chatSwipeTopY, '250']);
            pauseSeconds(0.35);
            adbCommand(['shell', 'input', 'swipe', (string)$centerX, (string)$chatSwipeMidY, (string)$centerX, (string)$chatSwipeBottomY, '250']);
            pauseSeconds(0.35);
        }
    }

    proc_close($sampler);
    file_put_contents($runDir . '/chat-gfx.txt', adbCommand(['shell', 'dumpsys', 'gfxinfo', $package]));
    captureMem($runDir . '/chat-mem-after.txt');
    summarizeGfx($runDir . '/chat-gfx.txt', 'chat');
    summarizeCpu($runDir . '/chat-cpu.txt', 'chat');
    summarizeMem($runDir . '/chat-mem-before.txt', 'chat.before');
    summarizeMem($runDir . '/chat-mem-after.txt', 'chat.after');
}

$scriptDir = realpath(__DIR__) ?: __DIR__;
$androidDir = realpath($scriptDir . '/..') ?: dirname($scriptDir);
$resultsDir = $androidDir . '/benchmark/results';

$package = 'ai.openclaw.app';
$activity = '.MainActivity';
$deviceSerial = '';
$installApp = true;
$launchRuns = '4';
$screenLoops = '6';
$chatLoops = '8';
$pollAttempts = '40';
$pollIntervalSeconds = '0.3';
$screenMode = 'transition';
$chatMode = 'session-switch';

try {
    $arguments = $argv;
    array_shift($arguments);

    while (count($arguments) > 0) {
        $argument = array_shift($arguments);
        switch ($argument) {
            case '--device':
                $deviceSerial = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '--package':
                $package = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '--activity':
                $activity = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '--skip-install':
                $installApp = false;
                break;
            case '--launch-runs':
                $launchRuns = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '--screen-loops':
                $screenLoops = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '--chat-loops':
                $chatLoops = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '--screen-mode':
                $screenMode = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '--chat-mode':
                $chatMode = (string)($arguments[0] ?? '');
                if (count($arguments) > 0) {
                    array_shift($arguments);
                }
                break;
            case '-h':
            case '--help':
                usage();
                exit(0);
            default:
                fwrite(STDERR, 'Unknown arg: ' . $argument . PHP_EOL);
                usageToStderr:
                fwrite(STDERR, <<<'EOF'
Usage:
  ./scripts/perf-online-benchmark.php [options]

Measures the fully-online Android app path on a connected device/emulator.
Assumes the app can reach a live gateway and will show "Connected" in the UI.

Options:
  --device <serial>          adb device serial
  --package <pkg>            package name (default: ai.openclaw.app)
  --activity <activity>      launch activity (default: .MainActivity)
  --skip-install             skip :app:installDebug
  --launch-runs <n>          launch-to-connected runs (default: 4)
  --screen-loops <n>         screen benchmark loops (default: 6)
  --chat-loops <n>           chat benchmark loops (default: 8)
  --screen-mode <mode>       transition | scroll (default: transition)
  --chat-mode <mode>         session-switch | scroll (default: session-switch)
  -h, --help                 show help
EOF);
                throw new RuntimeException('', 2);
        }
    }

    $adbPath = requireCommand('adb');
    requireCommand('awk');
    requireCommand('rg');
    requireCommand('node');

    $deviceOutput = runCommand([$adbPath, 'devices']);
    $deviceCount = 0;
    $deviceLines = preg_split('/\R/', $deviceOutput) ?: [];
    foreach (array_slice($deviceLines, 1) as $line) {
        $fields = preg_split('/\s+/', trim($line));
        if (isset($fields[1]) && $fields[1] === 'device') {
            $deviceCount++;
        }
    }

    if ($deviceSerial === '' && $deviceCount < 1) {
        failWithCode('No connected Android device (adb state=device).');
    }

    if ($deviceSerial === '' && $deviceCount > 1) {
        fwrite(STDERR, "Multiple adb devices found. Pass --device <serial>." . PHP_EOL);
        fwrite(STDERR, runCommand([$adbPath, 'devices', '-l'], null, false));
        throw new RuntimeException('', 1);
    }

    if ($screenMode !== 'transition' && $screenMode !== 'scroll') {
        failWithCode('Unsupported --screen-mode: ' . $screenMode, 2);
    }

    if ($chatMode !== 'session-switch' && $chatMode !== 'scroll') {
        failWithCode('Unsupported --chat-mode: ' . $chatMode, 2);
    }

    if (!is_dir($resultsDir) && !mkdir($resultsDir, 0777, true) && !is_dir($resultsDir)) {
        throw new RuntimeException('Failed to create results directory.');
    }

    $timestamp = date('Ymd-His');
    $runDir = $resultsDir . '/online-' . $timestamp;
    if (!mkdir($runDir, 0777, true) && !is_dir($runDir)) {
        throw new RuntimeException('Failed to create run directory.');
    }

    try {
        if ($installApp) {
            $log = fopen($runDir . '/install.log', 'wb');
            if ($log === false) {
                throw new RuntimeException('Failed to open install log.');
            }
            $process = proc_open(
                ['./gradlew', ':app:installDebug', '--console=plain'],
                [
                    0 => ['file', '/dev/null', 'r'],
                    1 => $log,
                    2 => $log,
                ],
                $pipes,
                $androidDir
            );
            if (!is_resource($process)) {
                fclose($log);
                throw new RuntimeException('Failed to start Gradle install.');
            }
            $status = proc_close($process);
            fclose($log);
            if ($status !== 0) {
                throw new RuntimeException('Gradle install failed. See ' . $runDir . '/install.log');
            }
        }

        $sizeOutput = adbCommand(['shell', 'wm', 'size']);
        $displayWidth = null;
        $displayHeight = null;
        if (preg_match('/Physical size:\s*(\d+)x(\d+)/', $sizeOutput, $matches)) {
            $displayWidth = (int)$matches[1];
            $displayHeight = (int)$matches[2];
        }

        if ($displayWidth === null || $displayHeight === null) {
            failWithCode('Failed to read device display size.');
        }

        $pctOf = static fn(int $total, float $percentage): int => (int)($total * $percentage);

        $tabConnectX = $pctOf($displayWidth, 0.11);
        $tabChatX = $pctOf($displayWidth, 0.31);
        $tabScreenX = $pctOf($displayWidth, 0.69);
        $tabY = $pctOf($displayHeight, 0.93);
        $chatSessionY = $pctOf($displayHeight, 0.13);
        $chatSessionLeftX = $pctOf($displayWidth, 0.16);
        $chatSessionRightX = $pctOf($displayWidth, 0.85);
        $centerX = $pctOf($displayWidth, 0.50);
        $screenSwipeTopY = $pctOf($displayHeight, 0.27);
        $screenSwipeMidY = $pctOf($displayHeight, 0.38);
        $screenSwipeLowY = $pctOf($displayHeight, 0.75);
        $screenSwipeBottomY = $pctOf($displayHeight, 0.77);
        $chatSwipeTopY = $pctOf($displayHeight, 0.29);
        $chatSwipeMidY = $pctOf($displayHeight, 0.38);
        $chatSwipeBottomY = $pctOf($displayHeight, 0.71);

        file_put_contents($runDir . '/summary.txt', 'device.serial=' . ($deviceSerial !== '' ? $deviceSerial : 'default') . PHP_EOL);
        appendSummary('device.display=' . $displayWidth . 'x' . $displayHeight);
        appendSummary('config.launch_runs=' . $launchRuns);
        appendSummary('config.screen_loops=' . $screenLoops);
        appendSummary('config.chat_loops=' . $chatLoops);
        appendSummary('config.screen_mode=' . $screenMode);
        appendSummary('config.chat_mode=' . $chatMode);

        ensureConnected();
        measureLaunch();
        ensureConnected();
        runScreenBenchmark();
        ensureConnected();
        runChatBenchmark();

        foreach (glob($runDir . '/ui-*.xml') ?: [] as $file) {
            @unlink($file);
        }

        echo 'results_dir=' . $runDir . PHP_EOL;
        readfile($runDir . '/summary.txt');
    } finally {
        foreach (glob($runDir . '/ui-*.xml') ?: [] as $file) {
            @unlink($file);
        }
    }
} catch (Throwable $exception) {
    if ($exception->getMessage() !== '') {
        fwrite(STDERR, $exception->getMessage() . PHP_EOL);
    }
    $code = $exception->getCode();
    exit(is_int($code) && $code >= 1 && $code <= 255 ? $code : 1);
}
