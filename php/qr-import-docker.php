<?php
// abstraction-provenance: {"artifact_sha256": "7f5c1b26d6e0379770817eb4c50b87e337d0a252d7791261e2c9618ee08b333a", "source_sha256": "ce0f93167c11e62f243a62f6a5af39094d3ac2aa1e3580b3b497c5c2a95b332b", "target_language": "php"}
// qr-import-docker.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/qr-import-docker.sh
// Erzeugt: 2026-12-11 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

error_reporting(E_ALL);
ini_set('display_errors', '1');

if (!defined('STDOUT')) {
    define('STDOUT', fopen('php://stdout', 'wb'));
}
if (!defined('STDERR')) {
    define('STDERR', fopen('php://stderr', 'wb'));
}

set_error_handler(static function (int $severity, string $message, string $file, int $line): bool {
    if (!(error_reporting() & $severity)) {
        return false;
    }
    throw new ErrorException($message, 0, $severity, $file, $line);
});

set_exception_handler(static function (Throwable $exception): void {
    fwrite(STDERR, 'Error: ' . $exception->getMessage() . "\n");
    exit(1);
});

$rootDir = realpath(dirname(__DIR__, 2));
if ($rootDir === false) {
    fwrite(STDERR, "Unable to resolve repository root\n");
    exit(1);
}

$imageName = getenv('OPENCLAW_QR_SMOKE_IMAGE');
if ($imageName === false || $imageName === '') {
    $imageName = 'openclaw-qr-smoke';
}

function run_logged(string $name, array $command, string $rootDir): int
{
    $logDir = getenv('E2E_LOG_DIR');
    if ($logDir === false || $logDir === '') {
        $logDir = $rootDir . '/.e2e-logs';
    }

    if (!is_dir($logDir) && !@mkdir($logDir, 0777, true) && !is_dir($logDir)) {
        throw new RuntimeException("Unable to create log directory: {$logDir}");
    }

    $logFile = rtrim($logDir, '/') . '/' . $name . '.log';
    $log = @fopen($logFile, 'wb');
    if ($log === false) {
        throw new RuntimeException("Unable to open log file: {$logFile}");
    }

    $commandLine = implode(' ', array_map('escapeshellarg', $command)) . ' 2>&1';
    $process = proc_open(
        $commandLine,
        [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ],
        $pipes
    );

    if (!is_resource($process)) {
        fclose($log);
        throw new RuntimeException('Unable to start command: ' . $commandLine);
    }

    fclose($pipes[0]);
    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    $stdoutOpen = true;
    $stderrOpen = true;

    while ($stdoutOpen || $stderrOpen) {
        $read = [];
        if ($stdoutOpen) {
            $read[] = $pipes[1];
        }
        if ($stderrOpen) {
            $read[] = $pipes[2];
        }

        $write = null;
        $except = null;
        $selected = stream_select($read, $write, $except, null);
        if ($selected === false) {
            break;
        }

        foreach ($read as $stream) {
            $chunk = fread($stream, 8192);
            if ($chunk === false || ($chunk === '' && feof($stream))) {
                fclose($stream);
                if ($stream === $pipes[1]) {
                    $stdoutOpen = false;
                } else {
                    $stderrOpen = false;
                }
                continue;
            }

            if ($chunk === '') {
                continue;
            }

            fwrite($log, $chunk);
            if ($stream === $pipes[1]) {
                fwrite(STDOUT, $chunk);
            } else {
                fwrite(STDERR, $chunk);
            }
        }
    }

    foreach ([$pipes[1], $pipes[2]] as $pipe) {
        if (is_resource($pipe)) {
            fclose($pipe);
        }
    }

    $exitCode = proc_close($process);
    fclose($log);

    return $exitCode;
}

fwrite(STDOUT, "Building Docker image...\n");
$buildExitCode = run_logged('qr-import-build', [
    'docker',
    'build',
    '-t',
    $imageName,
    '-f',
    $rootDir . '/scripts/e2e/Dockerfile.qr-import',
    $rootDir,
], $rootDir);
if ($buildExitCode !== 0) {
    exit($buildExitCode);
}

fwrite(STDOUT, "Running qrcode-terminal import smoke...\n");
$runExitCode = run_logged('qr-import-run', [
    'docker',
    'run',
    '--rm',
    '-t',
    $imageName,
    'node',
    '-e',
    "import('qrcode-terminal').then((m)=>m.default.generate('qr-smoke',{small:true}))",
], $rootDir);
if ($runExitCode !== 0) {
    exit($runExitCode);
}
