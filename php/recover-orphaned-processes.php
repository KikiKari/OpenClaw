<?php
// abstraction-provenance: {"artifact_sha256": "346c4f5fa7184c641ffae39ba66c13be5289d39c3bdacc08790e7490b4c9db8d", "source_sha256": "fb758d6839889536b8c614e3eeae8bf16b595283b7e0b680d6bbb9606448105e", "target_language": "php"}
// recover-orphaned-processes.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/recover-orphaned-processes.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/**
 * Scan for orphaned coding agent processes after a gateway restart.
 *
 * Background coding agents (Claude Code, Codex CLI) spawned by the gateway
 * can outlive the session that started them when the gateway restarts.
 * This script finds them and reports their state.
 *
 * Usage:
 *   recover-orphaned-processes.php
 *
 * Output: JSON object with `orphaned` array and `ts` timestamp.
 */

function usage(): void
{
    $usage = <<<'USAGE'
Usage: recover-orphaned-processes.php

Scans for likely orphaned coding agent processes and prints JSON.
USAGE;
    echo $usage . PHP_EOL;
}

function sanitizeCommand(string $cmd): string
{
    // Avoid leaking obvious secrets when this diagnostic output is shared.
    $cmd = preg_replace(
        '/(--(?:token|api[-_]?key|password|secret|authorization)\s+)([^\s]+)/i',
        '$1<redacted>',
        $cmd
    );
    $cmd = preg_replace(
        '/((?:token|api[-_]?key|password|secret|authorization)=)([^\s]+)/i',
        '$1<redacted>',
        $cmd
    );
    $cmd = preg_replace(
        '/(Bearer\s+)[A-Za-z0-9._~+\/=-]+/',
        '$1<redacted>',
        $cmd
    );
    return $cmd;
}

function resolveStarted(int $pid): string
{
    $output = '';
    $descriptorspec = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open('ps -o lstart= -p ' . $pid, $descriptorspec, $pipes);
    if (is_resource($process)) {
        fclose($pipes[0]);
        $output = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        fclose($pipes[2]);
        proc_close($process);
    }

    return trim($output) ?: 'unknown';
}

function resolveCwd(int $pid): string
{
    if (PHP_OS_FAMILY === 'Linux') {
        $link = "/proc/{$pid}/cwd";
        if (is_link($link)) {
            $target = readlink($link);
            return $target !== false ? $target : 'unknown';
        }
        return 'unknown';
    }

    $output = '';
    $descriptorspec = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open('lsof -a -d cwd -p ' . $pid . ' -Fn', $descriptorspec, $pipes);
    if (is_resource($process)) {
        fclose($pipes[0]);
        $output = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        fclose($pipes[2]);
        proc_close($process);
    }

    $matches = [];
    if (preg_match('/^n(.+)$/m', $output, $matches)) {
        return $matches[1];
    }

    return 'unknown';
}

function getUserName(): string
{
    $username = getenv('USER') ?: getenv('LOGNAME') ?: '';
    if ($username && !preg_match('/^[a-zA-Z0-9._-]+$/', $username)) {
        $username = '';
    }
    return $username;
}

function runCommand(string $command, array $args = []): string
{
    $cmd = $command;
    if (!empty($args)) {
        $cmd .= ' ' . implode(' ', array_map('escapeshellarg', $args));
    }

    $output = '';
    $descriptorspec = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($cmd, $descriptorspec, $pipes);
    if (is_resource($process)) {
        fclose($pipes[0]);
        $output = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        fclose($pipes[2]);
        proc_close($process);
    }

    return $output;
}

function runPgrep(string $username = ''): array
{
    $args = [];
    if ($username !== '') {
        $args = ['-u', $username, '-f', 'codex|claude'];
    } else {
        $args = ['-f', 'codex|claude'];
    }

    $cmd = 'pgrep ' . implode(' ', array_map('escapeshellarg', $args));
    $output = '';
    $descriptorspec = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($cmd, $descriptorspec, $pipes);
    if (is_resource($process)) {
        fclose($pipes[0]);
        $output = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        fclose($pipes[2]);
        $exitCode = proc_close($process);

        // pgrep exit code 1 = no matches, but still valid output
        if ($exitCode === 1) {
            return [];
        }
    }

    $lines = explode("\n", $output);
    $pids = [];
    foreach ($lines as $line) {
        $line = trim($line);
        if ($line !== '' && ctype_digit($line)) {
            $pids[] = (int)$line;
        }
    }
    return $pids;
}

function runPs(array $args): array
{
    $cmd = 'ps ' . implode(' ', array_map('escapeshellarg', $args));
    $output = '';
    $descriptorspec = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($cmd, $descriptorspec, $pipes);
    if (is_resource($process)) {
        fclose($pipes[0]);
        $output = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        fclose($pipes[2]);
        proc_close($process);
    }

    $lines = explode("\n", $output);
    $result = [];
    foreach ($lines as $line) {
        $line = trim($line);
        if ($line !== '') {
            $result[] = $line;
        }
    }
    return $result;
}

// Parse arguments
if (in_array('--help', $argv, true) || in_array('-h', $argv, true)) {
    usage();
    exit(0);
}

if (count($argv) > 1) {
    usage();
    exit(2);
}

// Check if node is available
if (!exec('command -v node', $output, $returnVar) || $returnVar !== 0) {
    $ts = 'unknown';
    $dateOutput = [];
    exec('date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null', $dateOutput, $returnVar);
    if ($returnVar === 0 && !empty($dateOutput)) {
        $ts = trim($dateOutput[0]);
    }
    if ($ts === '') {
        $ts = 'unknown';
    }
    echo json_encode([
        'error' => 'node not found on PATH',
        'orphaned' => [],
        'ts' => $ts,
    ], JSON_UNESCAPED_SLASHES) . PHP_EOL;
    exit(0);
}

// Get username
$username = getUserName();

// Try pgrep first
$pgrepPids = [];
$pgrepAvailable = true;
try {
    $pgrepPids = runPgrep($username);
} catch (Exception $e) {
    $pgrepAvailable = false;
}

if ($pgrepAvailable && empty($pgrepPids)) {
    // pgrep ran successfully but found no matches — no orphans
    echo json_encode([
        'orphaned' => [],
        'ts' => (new DateTime())->format(DateTime::ATOM),
    ], JSON_UNESCAPED_SLASHES) . PHP_EOL;
    exit(0);
}

// Prepare candidate PIDs
$candidatePids = $pgrepPids;

// Prepare ps arguments
$psArgs = [];
if (!empty($candidatePids)) {
    $pidList = implode(',', $candidatePids);
    $psArgs = ['-o', 'pid=,command=', '-p', $pidList];
} elseif (!$pgrepAvailable && $username !== '') {
    // pgrep not installed — fall back to user-scoped ps scan
    $psArgs = ['-U', $username, '-o', 'pid=,command='];
} elseif (!$pgrepAvailable) {
    // pgrep not installed and no username — full scan as last resort
    $psArgs = ['-axo', 'pid=,command='];
} else {
    // pgrep ran successfully but found no matches — no orphans
    $psArgs = [];
}

// Run ps command
$lines = [];
if (!empty($psArgs)) {
    $lines = runPs($psArgs);
}

// Patterns
$includePattern = '/codex|claude/i';
$excludePatterns = [
    '/openclaw-gateway/i',
    '/signal-cli/i',
    '/node_modules\/\.bin\/openclaw/i',
    '/recover-orphaned-processes\.sh/i',
];

$orphaned = [];
foreach ($lines as $rawLine) {
    $line = trim($rawLine);
    if ($line === '') {
        continue;
    }

    $match = [];
    if (!preg_match('/^(\d+)\s+(.+)$/', $line, $match)) {
        continue;
    }

    $pid = (int)$match[1];
    $cmd = $match[2];

    if (!is_int($pid) || $pid <= 0 || $pid === getmypid()) {
        continue;
    }

    if (!preg_match($includePattern, $cmd)) {
        continue;
    }

    foreach ($excludePatterns as $pattern) {
        if (preg_match($pattern, $cmd)) {
            continue 2;
        }
    }

    $orphaned[] = [
        'pid' => $pid,
        'cmd' => sanitizeCommand($cmd),
        'cwd' => resolveCwd($pid),
        'started' => resolveStarted($pid),
    ];
}

// Output JSON
echo json_encode([
    'orphaned' => $orphaned,
    'ts' => (new DateTime())->format(DateTime::ATOM),
], JSON_UNESCAPED_SLASHES) . PHP_EOL;
