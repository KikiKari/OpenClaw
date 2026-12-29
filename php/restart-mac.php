<?php
// abstraction-provenance: {"artifact_sha256": "bab4e5a5e7f01c1e0f9dade36cbcbe37e1450cc4ebc33d35b9808465611a5a54", "source_sha256": "fbf046d1988d19407db864ee85d468151b410a1dc1cab4374f1f8119c6fb9897", "target_language": "php"}
// restart-mac.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/restart-mac.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// Reset OpenClaw like Trimmy: kill running instances, rebuild, repackage, relaunch, verify.

$scriptDir = realpath(dirname($argv[0])) ?: dirname($argv[0]);
$rootDir = realpath($scriptDir . '/..') ?: $scriptDir . '/..';
$appBundle = getenv('OPENCLAW_APP_BUNDLE') ?: '';
$appProcessPattern = 'OpenClaw.app/Contents/MacOS/OpenClaw';
$debugProcessPattern = $rootDir . '/apps/macos/.build/debug/OpenClaw';
$localProcessPattern = $rootDir . '/apps/macos/.build-local/debug/OpenClaw';
$releaseProcessPattern = $rootDir . '/apps/macos/.build/release/OpenClaw';

$home = getenv('HOME') ?: '';
$launchAgent = $home . '/Library/LaunchAgents/ai.openclaw.mac.plist';
$lockKey = substr(hash('sha256', $rootDir), 0, 8);
$tmpDir = getenv('TMPDIR') ?: '/tmp';
$lockDir = rtrim($tmpDir, '/') . '/openclaw-restart-' . $lockKey;
$lockPidFile = $lockDir . '/pid';
$waitForLock = false;
$logPath = getenv('OPENCLAW_RESTART_LOG') ?: '/tmp/openclaw-restart.log';
$noSign = false;
$sign = false;
$autoDetectSigning = true;
$gatewayWaitSeconds = getenv('OPENCLAW_GATEWAY_WAIT_SECONDS');
$gatewayWaitSeconds = $gatewayWaitSeconds === false ? '0' : $gatewayWaitSeconds;
$launchAgentDisableMarker = $home . '/.openclaw/disable-launchagent';
$attachOnly = true;
$logHandle = null;

function logMessage(string $message): void
{
    global $logHandle;

    fwrite(STDOUT, $message . PHP_EOL);
    if (is_resource($logHandle)) {
        fwrite($logHandle, $message . PHP_EOL);
        fflush($logHandle);
    }
}

function failScript(string $message): never
{
    fwrite(STDERR, 'ERROR: ' . $message . PHP_EOL);
    exit(1);
}

function shellQuote(string $value): string
{
    return "'" . str_replace("'", "'\\''", $value) . "'";
}

/**
 * Runs a command, optionally forwarding its combined output to stdout and the log.
 *
 * @param array<int, string> $command
 * @param array<string, string>|null $environment
 * @return array{0:int,1:string}
 */
function runCommand(array $command, ?string $cwd = null, ?array $environment = null, string $mode = 'tee'): array
{
    $nullDevice = PHP_OS_FAMILY === 'Windows' ? 'NUL' : '/dev/null';
    $descriptors = $mode === 'suppress'
        ? [
            0 => ['file', $nullDevice, 'r'],
            1 => ['file', $nullDevice, 'w'],
            2 => ['file', $nullDevice, 'w'],
        ]
        : [
            0 => ['file', $nullDevice, 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ];

    $process = @proc_open($command, $descriptors, $pipes, $cwd, $environment);
    if (!is_resource($process)) {
        return [127, ''];
    }

    if ($mode === 'suppress') {
        return [proc_close($process), ''];
    }

    foreach ($pipes as $pipe) {
        stream_set_blocking($pipe, false);
    }

    $captured = '';
    while (true) {
        $read = [];
        foreach ($pipes as $pipe) {
            if (!feof($pipe)) {
                $read[] = $pipe;
            }
        }

        if ($read === []) {
            break;
        }

        $write = null;
        $except = null;
        $selected = @stream_select($read, $write, $except, 1);
        if ($selected === false) {
            usleep(10000);
            continue;
        }
        if ($selected === 0) {
            continue;
        }

        foreach ($read as $pipe) {
            $chunk = fread($pipe, 8192);
            if ($chunk === false || $chunk === '') {
                continue;
            }

            $captured .= $chunk;
            if ($mode === 'tee') {
                fwrite(STDOUT, $chunk);
                if (is_resource($GLOBALS['logHandle'])) {
                    fwrite($GLOBALS['logHandle'], $chunk);
                    fflush($GLOBALS['logHandle']);
                }
            }
        }
    }

    foreach ($pipes as $pipe) {
        fclose($pipe);
    }

    return [proc_close($process), $captured];
}

function runShell(string $command, string $cwd): array
{
    return runCommand(['bash', '-lc', $command], $cwd);
}

/**
 * @param array<int, string> $command
 */
function runStep(string $label, array $command): void
{
    logMessage('==> ' . $label);
    [$status] = runCommand($command);
    if ($status !== 0) {
        failScript($label . ' failed');
    }
}

function removeTree(string $path): void
{
    if (is_link($path) || is_file($path)) {
        @unlink($path);
        return;
    }

    if (!is_dir($path)) {
        return;
    }

    $entries = @scandir($path);
    if ($entries !== false) {
        foreach ($entries as $entry) {
            if ($entry !== '.' && $entry !== '..') {
                removeTree($path . DIRECTORY_SEPARATOR . $entry);
            }
        }
    }

    @rmdir($path);
}

function cleanupLock(): void
{
    global $lockDir;
    removeTree($lockDir);
}

register_shutdown_function('cleanupLock');

function processIsRunning(string $pid): bool
{
    if ($pid === '' || !ctype_digit($pid)) {
        return false;
    }

    if (function_exists('posix_kill')) {
        return @posix_kill((int)$pid, 0);
    }

    [$status] = runCommand(['kill', '-0', $pid], null, null, 'suppress');
    return $status === 0;
}

function acquireLock(): void
{
    global $lockDir, $lockPidFile, $waitForLock;

    while (true) {
        if (@mkdir($lockDir, 0777)) {
            file_put_contents($lockPidFile, (string)getmypid() . PHP_EOL);
            return;
        }

        $existingPid = '';
        if (is_file($lockPidFile)) {
            $contents = @file_get_contents($lockPidFile);
            if ($contents !== false) {
                $existingPid = trim($contents);
            }
        }

        if ($existingPid !== '' && processIsRunning($existingPid)) {
            if ($waitForLock) {
                logMessage('==> Another restart is running (pid ' . $existingPid . '); waiting...');
                while (processIsRunning($existingPid)) {
                    sleep(1);
                }
                continue;
            }

            logMessage('==> Another restart is running (pid ' . $existingPid . '); re-run with --wait.');
            exit(0);
        }

        removeTree($lockDir);
    }
}

function checkSigningKeys(): bool
{
    [$status, $output] = runCommand(
        ['security', 'find-identity', '-p', 'codesigning', '-v'],
        null,
        null,
        'capture'
    );

    return $status === 0
        && preg_match('/(Developer ID Application|Apple Distribution|Apple Development)/', $output) === 1;
}

function pkillCommand(array $arguments): void
{
    runCommand($arguments, null, null, 'suppress');
}

function processExists(array $arguments): bool
{
    [$status] = runCommand($arguments, null, null, 'suppress');
    return $status === 0;
}

function killAllOpenClaw(): void
{
    global $appProcessPattern, $debugProcessPattern, $localProcessPattern, $releaseProcessPattern;

    for ($attempt = 0; $attempt < 10; $attempt++) {
        pkillCommand(['pkill', '-f', $appProcessPattern]);
        pkillCommand(['pkill', '-f', $debugProcessPattern]);
        pkillCommand(['pkill', '-f', $localProcessPattern]);
        pkillCommand(['pkill', '-f', $releaseProcessPattern]);
        pkillCommand(['pkill', '-x', 'OpenClaw']);

        if (!processExists(['pgrep', '-f', $appProcessPattern])
            && !processExists(['pgrep', '-f', $debugProcessPattern])
            && !processExists(['pgrep', '-f', $localProcessPattern])
            && !processExists(['pgrep', '-f', $releaseProcessPattern])
            && !processExists(['pgrep', '-x', 'OpenClaw'])) {
            return;
        }

        usleep(300000);
    }
}

function stopLaunchAgent(): void
{
    global $home;
    $uid = getenv('UID');
    if ($uid === false || $uid === '') {
        $uid = trim((string)shell_exec('id -u'));
    }
    runCommand(['launchctl', 'bootout', 'gui/' . $uid . '/ai.openclaw.mac'], null, null, 'suppress');
}

function chooseAppBundle(): void
{
    global $appBundle, $rootDir;

    if ($appBundle !== '' && is_dir($appBundle)) {
        return;
    }

    if (is_dir('/Applications/OpenClaw.app')) {
        $appBundle = '/Applications/OpenClaw.app';
        return;
    }

    $distBundle = $rootDir . '/dist/OpenClaw.app';
    if (is_dir($distBundle)) {
        $appBundle = $distBundle;
        if (!is_dir($appBundle . '/Contents/Frameworks/Sparkle.framework')) {
            failScript('dist/OpenClaw.app missing Sparkle after packaging');
        }
        return;
    }

    failScript('App bundle not found. Set OPENCLAW_APP_BUNDLE to your installed OpenClaw.app');
}

$usage = basename($argv[0]);
foreach (array_slice($argv, 1) as $arg) {
    switch ($arg) {
        case '--wait':
        case '-w':
            $waitForLock = true;
            break;
        case '--no-sign':
            $noSign = true;
            $autoDetectSigning = false;
            break;
        case '--sign':
            $sign = true;
            $autoDetectSigning = false;
            break;
        case '--attach-only':
            $attachOnly = true;
            break;
        case '--no-attach-only':
            $attachOnly = false;
            break;
        case '--help':
        case '-h':
            logMessage('Usage: ' . $usage . ' [--wait] [--no-sign] [--sign] [--attach-only|--no-attach-only]');
            logMessage('  --wait    Wait for other restart to complete instead of exiting');
            logMessage('  --no-sign Force no code signing (fastest for development)');
            logMessage('  --sign    Force code signing (will fail if no signing key available)');
            logMessage('  --attach-only    Launch app with --attach-only (skip launchd install)');
            logMessage('  --no-attach-only Launch app without attach-only override');
            logMessage('');
            logMessage('Env:');
            logMessage('  OPENCLAW_GATEWAY_WAIT_SECONDS=0  Wait time before gateway port check (unsigned only)');
            logMessage('');
            logMessage('Unsigned recovery:');
            logMessage('  node openclaw.mjs daemon install --force --runtime node');
            logMessage('  node openclaw.mjs daemon restart');
            logMessage('');
            logMessage('Reset unsigned overrides:');
            logMessage('  rm ~/.openclaw/disable-launchagent');
            logMessage('');
            logMessage('Default behavior: Auto-detect signing keys, fallback to --no-sign if none found');
            exit(0);
    }
}

if ($noSign && $sign) {
    failScript('Cannot use --sign and --no-sign together');
}

$logDirectory = dirname($logPath);
if (!is_dir($logDirectory)) {
    @mkdir($logDirectory, 0777, true);
}
@unlink($logPath);
$logHandle = @fopen($logPath, 'ab');
logMessage('==> Log: ' . $logPath);

$path = $rootDir . '/node_modules/.bin:' . (getenv('PATH') ?: '');
putenv('PATH=' . $path);

if ($noSign) {
    logMessage('==> Using --no-sign (unsigned flow enabled)');
}
if ($attachOnly) {
    logMessage('==> Using --attach-only (skip launchd install)');
}

acquireLock();

logMessage('==> Killing existing OpenClaw instances');
killAllOpenClaw();
stopLaunchAgent();

// Bundle Gateway-hosted Canvas A2UI assets.
runStep('bundle canvas a2ui', ['bash', '-lc', 'cd ' . shellQuote($rootDir) . ' && pnpm canvas:a2ui:bundle']);

// 2) Rebuild into the same path the packager consumes (.build).
runStep(
    'clean build cache',
    ['bash', '-lc', 'cd ' . shellQuote($rootDir . '/apps/macos') . ' && rm -rf .build .build-swift .swiftpm 2>/dev/null || true']
);
runStep('swift build', ['bash', '-lc', 'cd ' . shellQuote($rootDir . '/apps/macos') . ' && swift build -q --product OpenClaw']);

if ($autoDetectSigning) {
    if (checkSigningKeys()) {
        logMessage('==> Signing keys detected, will code sign');
        $sign = true;
    } else {
        logMessage('==> No signing keys found, will skip code signing (--no-sign)');
        $noSign = true;
    }
}

if ($noSign) {
    putenv('ALLOW_ADHOC_SIGNING=1');
    putenv('SIGN_IDENTITY=-');
    @mkdir($home . '/.openclaw', 0777, true);
    runStep('disable launchagent writes', ['/usr/bin/touch', $launchAgentDisableMarker]);
} elseif ($sign) {
    if (!checkSigningKeys()) {
        failScript('No signing identity found. Use --no-sign or install a signing key.');
    }
    putenv('ALLOW_ADHOC_SIGNING');
    putenv('SIGN_IDENTITY');
}

// 3) Package app (no embedded gateway).
$skipTsc = getenv('SKIP_TSC');
$skipTsc = $skipTsc === false || $skipTsc === '' ? '1' : $skipTsc;
$packageCommand = 'cd ' . shellQuote($rootDir)
    . ' && SKIP_TSC=' . shellQuote($skipTsc) . ' '
    . shellQuote($rootDir . '/scripts/package-mac-app.sh');
runStep('package app', ['bash', '-lc', $packageCommand]);

chooseAppBundle();

// When signed, clear any previous launchagent override marker.
if (!$noSign && !$attachOnly && is_file($launchAgentDisableMarker)) {
    runStep('clear launchagent disable marker', ['/bin/rm', '-f', $launchAgentDisableMarker]);
}

// When unsigned, ensure the gateway LaunchAgent targets the repo CLI (before the app launches).
// This reduces noisy "could not connect" errors during app startup.
if ($noSign && !$attachOnly) {
    runStep(
        'install gateway launch agent (unsigned)',
        ['bash', '-lc', 'cd ' . shellQuote($rootDir) . ' && node openclaw.mjs daemon install --force --runtime node']
    );
    runStep(
        'restart gateway daemon (unsigned)',
        ['bash', '-lc', 'cd ' . shellQuote($rootDir) . ' && node openclaw.mjs daemon restart']
    );

    if (is_numeric($gatewayWaitSeconds) && (float)$gatewayWaitSeconds > 0) {
        runStep('wait for gateway (unsigned)', ['sleep', (string)$gatewayWaitSeconds]);
    } elseif (!is_numeric($gatewayWaitSeconds)) {
        failScript('integer expression expected for OPENCLAW_GATEWAY_WAIT_SECONDS');
    }

    $gatewayScript = <<<'JS'
const fs = require("node:fs");
const path = require("node:path");
try {
  const raw = fs.readFileSync(path.join(process.env.HOME, ".openclaw", "openclaw.json"), "utf8");
  const cfg = JSON.parse(raw);
  const port = cfg && cfg.gateway && typeof cfg.gateway.port === "number" ? cfg.gateway.port : 18789;
  process.stdout.write(String(port));
} catch {
  process.stdout.write("18789");
}
JS;
    $gatewayEnvironment = getenv();
    $gatewayEnvironment['HOME'] = $home;
    [$gatewayStatus, $gatewayPort] = runCommand(
        ['node', '-e', $gatewayScript],
        null,
        $gatewayEnvironment,
        'capture'
    );
    $gatewayPort = trim($gatewayPort);
    if ($gatewayStatus !== 0 || $gatewayPort === '') {
        $gatewayPort = '18789';
    }

    $portCommand = 'lsof -iTCP:' . escapeshellarg($gatewayPort) . ' -sTCP:LISTEN | head -n 5 || true';
    runStep(
        'verify gateway port ' . $gatewayPort . ' (unsigned)',
        ['bash', '-lc', $portCommand]
    );
}

$openArguments = ['/usr/bin/open', $appBundle];
if ($attachOnly) {
    $openArguments[] = '--args';
    $openArguments[] = '--attach-only';
}

$currentUser = getenv('USER');
if ($currentUser === false || $currentUser === '') {
    $currentUser = trim((string)shell_exec('id -un'));
}
$logName = getenv('LOGNAME');
if ($logName === false || $logName === '') {
    $logName = trim((string)shell_exec('id -un'));
}
$lang = getenv('LANG');
if ($lang === false || $lang === '') {
    $lang = 'en_US.UTF-8';
}

$cleanEnvironment = [
    'HOME' => $home,
    'USER' => $currentUser,
    'LOGNAME' => $logName,
    'TMPDIR' => $tmpDir,
    'PATH' => '/usr/bin:/bin:/usr/sbin:/sbin',
    'LANG' => $lang,
];

// 4) Launch the installed app in the foreground so the menu bar extra appears.
// LaunchServices can inherit a huge environment from this shell (secrets, prompt vars, etc.).
// That can cause launchd spawn failures and is undesirable for a GUI app anyway.
runStep('launch app', $openArguments);
[$launchStatus] = runCommand($openArguments, null, $cleanEnvironment);
if ($launchStatus !== 0) {
    failScript('launch app failed');
}

// 5) Verify the app is alive.
usleep(1500000);
if (processExists(['pgrep', '-f', $appProcessPattern])) {
    logMessage('OK: OpenClaw is running.');
} else {
    failScript('App exited immediately. Check ' . $logPath . ' or Console.app (User Reports).');
}

if ($noSign && !$attachOnly) {
    $plistPath = $home . '/Library/LaunchAgents/ai.openclaw.gateway.plist';
    $showCommand = '/usr/bin/plutil -p ' . shellQuote($plistPath) . ' | head -n 40 || true';
    runStep(
        'show gateway launch agent args (unsigned)',
        ['bash', '-lc', $showCommand]
    );
}
