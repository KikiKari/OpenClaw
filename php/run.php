<?php
// abstraction-provenance: {"artifact_sha256": "1ffebc6227cfc18a467eba829ec4d46409d4e0335799c2b142254c8f8571e1c4", "source_sha256": "9bab70cc20775da1defcfadbbbef9ceb0f983a51d1a3988a76a20843d64c8471", "target_language": "php"}
// run.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-nonroot/run.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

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

/**
 * @return array{int, string, string}
 */
function runCommand(array $command): array
{
    $process = @proc_open(
        $command,
        [
            0 => ['file', '/dev/null', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ],
        $pipes
    );

    if (!is_resource($process)) {
        return [127, '', ''];
    }

    $stdout = '';
    $stderr = '';
    $streams = [$pipes[1], $pipes[2]];

    while ($streams !== []) {
        $read = $streams;
        $write = null;
        $except = null;

        if (@stream_select($read, $write, $except, null) === false) {
            break;
        }

        foreach ($read as $stream) {
            $chunk = fread($stream, 8192);
            if ($chunk === '' || $chunk === false) {
                $key = array_search($stream, $streams, true);
                if ($key !== false) {
                    fclose($streams[$key]);
                    unset($streams[$key]);
                    $streams = array_values($streams);
                }
                continue;
            }

            if ($stream === $pipes[1]) {
                $stdout .= $chunk;
            } else {
                $stderr .= $chunk;
            }
        }
    }

    return [proc_close($process), $stdout, $stderr];
}

function runInherited(array $command): int
{
    $process = @proc_open(
        $command,
        [
            0 => ['file', '/dev/null', 'r'],
            1 => ['file', 'php://stdout', 'w'],
            2 => ['file', 'php://stderr', 'w'],
        ],
        $pipes
    );

    if (!is_resource($process)) {
        return 127;
    }

    return proc_close($process);
}

function fail(string $message, int $status = 1): never
{
    fwrite(STDERR, $message . PHP_EOL);
    exit($status);
}

$installUrl = getenv('OPENCLAW_INSTALL_URL');
if ($installUrl === false || $installUrl === '') {
    $installUrl = 'https://openclaw.bot/install.sh';
}

$packageName = getenv('OPENCLAW_INSTALL_PACKAGE');
if ($packageName === false || $packageName === '') {
    $packageName = 'openclaw';
}

echo "==> Pre-flight: ensure git absent\n";
if (findExecutable('git') !== null) {
    fail('git is present unexpectedly');
}

echo "==> Pre-flight: ensure supported Node is already present\n";
if (findExecutable('node') === null) {
    fail('node: command not found', 127);
}

[$nodeStatus, $nodeOutput, $nodeError] = runCommand([
    'node',
    '-p',
    'process.versions.node',
]);

if ($nodeError !== '') {
    fwrite(STDERR, $nodeError);
}

if ($nodeStatus !== 0) {
    exit($nodeStatus);
}

$nodeVersion = trim($nodeOutput);
if (!preg_match('/^(\d+)\.(\d+)/', $nodeVersion, $matches)
    || ((int) $matches[1] < 22)
    || ((int) $matches[1] === 22 && (int) $matches[2] < 16)
) {
    fwrite(STDERR, "unsupported node {$nodeVersion}\n");
    exit(1);
}

if (findExecutable('npm') === null) {
    fail('npm: command not found', 127);
}

echo "==> Run installer (non-root user)\n";
$pipeline = 'curl -fsSL ' . escapeshellarg($installUrl) . ' | bash';
$installerStatus = runInherited(['bash', '-o', 'pipefail', '-c', $pipeline]);
if ($installerStatus !== 0) {
    exit($installerStatus);
}

$home = getenv('HOME');
if ($home === false || $home === '') {
    fail('HOME is not set');
}
$path = getenv('PATH') ?: '';
putenv('PATH=' . $home . '/.npm-global/bin:' . $path);

echo "==> Verify git installed\n";
if (findExecutable('git') === null) {
    fail('git: command not found', 127);
}

$expectedVersion = getenv('OPENCLAW_INSTALL_EXPECT_VERSION');
if ($expectedVersion === false || $expectedVersion === '') {
    [$npmStatus, $latestVersion, $npmError] = runCommand([
        'npm',
        'view',
        $packageName,
        'version',
        '--silent',
    ]);

    if ($npmStatus !== 0) {
        if ($npmError !== '') {
            fwrite(STDERR, $npmError);
        }
        exit($npmStatus);
    }

    $expectedVersion = trim($latestVersion);
}

echo "==> Verify CLI installed\n";
if (findExecutable('openclaw') === null) {
    fail('openclaw: command not found', 127);
}

[$cliStatus, $cliOutput, $cliError] = runCommand(['openclaw', '--version']);
if ($cliError !== '') {
    fwrite(STDERR, $cliError);
}
if ($cliStatus !== 0) {
    exit($cliStatus);
}

$reportedVersion = trim($cliOutput);
if (preg_match('/\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?/', $reportedVersion, $versionMatch)) {
    $reportedVersion = $versionMatch[0];
}

if ($reportedVersion !== $expectedVersion) {
    fail("installed CLI version mismatch: expected {$expectedVersion}, got {$reportedVersion}");
}

echo "OK\n";
