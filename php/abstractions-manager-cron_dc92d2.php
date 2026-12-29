<?php
// abstraction-provenance: {"artifact_sha256": "1169f3fbc9c937528db11cbc6b747077af86ca936b61f61bbfbbc456fa467ad0", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "php"}
// abstractions-manager-cron.sh — portiert nach php
// Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
$initialEnvironment = getenv();
if (!is_array($initialEnvironment)) {
    $initialEnvironment = [];
}

$command = [
    '/bin/bash',
    '--noprofile',
    '--norc',
    '-c',
    'set -eo pipefail; export PATH="/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin"; set -a; . /home/openclaw/.openclaw/.env; set +a; /usr/bin/env -0 >&3',
];

$descriptors = [
    0 => ['file', 'php://stdin', 'r'],
    1 => ['file', 'php://stdout', 'w'],
    2 => ['file', 'php://stderr', 'w'],
    3 => ['pipe', 'w'],
];

$process = proc_open($command, $descriptors, $pipes, null, $initialEnvironment);
if (!is_resource($process)) {
    exit(1);
}

$environmentOutput = stream_get_contents($pipes[3]);
fclose($pipes[3]);
$environmentStatus = proc_close($process);

if ($environmentStatus !== 0) {
    exit($environmentStatus);
}

$environment = [];
foreach (explode("\0", $environmentOutput) as $entry) {
    if ($entry === '') {
        continue;
    }

    $separator = strpos($entry, '=');
    if ($separator === false) {
        continue;
    }

    $environment[substr($entry, 0, $separator)] = substr($entry, $separator + 1);
}

if (empty($environment['OPENROUTER_API_KEY'])) {
    fwrite(STDERR, 'OPENROUTER_API_KEY fehlt' . PHP_EOL);
    exit(1);
}

$environment['GITHUB_TOKEN'] =
    ($environment['GITHUB_TOKEN'] ?? '') !== ''
        ? $environment['GITHUB_TOKEN']
        : ((($environment['GH_TOKEN'] ?? '') !== '')
            ? $environment['GH_TOKEN']
            : ($environment['GH_ACCESS_TOKEN'] ?? ''));

$lockPath = '/home/openclaw/.openclaw/locks/abstractions-manager.lock';
$lockFile = @fopen($lockPath, 'c');
if ($lockFile === false) {
    exit(1);
}

$deadline = microtime(true) + 900;
while (!flock($lockFile, LOCK_EX | LOCK_NB)) {
    if (microtime(true) >= $deadline) {
        fclose($lockFile);
        exit(1);
    }
    usleep(100000);
}

$arguments = array_merge(
    [
        '/usr/bin/python3',
        '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py',
    ],
    array_slice($argv, 1)
);

$descriptors = [
    0 => ['file', 'php://stdin', 'r'],
    1 => ['file', 'php://stdout', 'w'],
    2 => ['file', 'php://stderr', 'w'],
];

$process = proc_open($arguments, $descriptors, $pipes, null, $environment);
if (!is_resource($process)) {
    exit(1);
}

exit(proc_close($process));
