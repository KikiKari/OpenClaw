<?php
// abstraction-provenance: {"artifact_sha256": "2c79a6dbbec9da920f1eeb65a30a03e231eeaef64804ea4aa89c03bbcd6ececb", "source_sha256": "b31f1bce542d41c8328b88079d7d58fa9d018f246f3f05fa532df8fe4ef6e153", "target_language": "php"}
// sandbox-common-setup.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/sandbox-common-setup.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function envOrDefault(string $name, string $default): string
{
    $value = getenv($name);
    return $value === false || $value === '' ? $default : $value;
}

function runCommand(array $command, bool $captureStdout = false, bool $discardOutput = false): array
{
    $stdoutSpec = $captureStdout
        ? ['pipe', 'w']
        : ($discardOutput ? ['file', '/dev/null', 'w'] : STDOUT);
    $stderrSpec = $discardOutput ? ['file', '/dev/null', 'w'] : STDERR;

    $process = proc_open(
        $command,
        [
            0 => STDIN,
            1 => $stdoutSpec,
            2 => $stderrSpec,
        ],
        $pipes
    );

    if (!is_resource($process)) {
        return [1, ''];
    }

    $output = '';
    if ($captureStdout) {
        $output = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
    }

    return [proc_close($process), $output];
}

$baseImage = envOrDefault('BASE_IMAGE', 'openclaw-sandbox:bookworm-slim');
$targetImage = envOrDefault('TARGET_IMAGE', 'openclaw-sandbox-common:bookworm-slim');
$packages = envOrDefault(
    'PACKAGES',
    'curl wget jq coreutils grep nodejs npm python3 git ca-certificates golang-go rustc cargo unzip pkg-config libasound2-dev build-essential file'
);
$installPnpm = envOrDefault('INSTALL_PNPM', '1');
$installBun = envOrDefault('INSTALL_BUN', '1');
$bunInstallDir = envOrDefault('BUN_INSTALL_DIR', '/opt/bun');
$installBrew = envOrDefault('INSTALL_BREW', '1');
$brewInstallDir = envOrDefault('BREW_INSTALL_DIR', '/home/linuxbrew/.linuxbrew');
$finalUser = envOrDefault('FINAL_USER', 'sandbox');
$useBuildx = envOrDefault('OPENCLAW_DOCKER_BUILD_USE_BUILDX', '0');
$cacheFrom = envOrDefault('OPENCLAW_DOCKER_BUILD_CACHE_FROM', '');
$cacheTo = envOrDefault('OPENCLAW_DOCKER_BUILD_CACHE_TO', '');

[$inspectStatus] = runCommand(['docker', 'image', 'inspect', $baseImage], false, true);

if ($inspectStatus !== 0) {
    fwrite(STDOUT, "Base image missing: {$baseImage}\n");
    fwrite(STDOUT, "Building base image via scripts/sandbox-setup.sh...\n");

    [$setupStatus] = runCommand(['scripts/sandbox-setup.sh']);
    if ($setupStatus !== 0) {
        exit($setupStatus);
    }
}

fwrite(STDOUT, "Building {$targetImage} with: {$packages}\n");

$buildCommand = ['docker', 'build'];
if ($useBuildx === '1') {
    $buildCommand = ['docker', 'buildx', 'build', '--load'];

    if ($cacheFrom !== '') {
        $buildCommand[] = '--cache-from';
        $buildCommand[] = $cacheFrom;
    }

    if ($cacheTo !== '') {
        $buildCommand[] = '--cache-to';
        $buildCommand[] = $cacheTo;
    }
}

$buildCommand = array_merge($buildCommand, [
    '-t',
    $targetImage,
    '-f',
    'Dockerfile.sandbox-common',
    '--build-arg',
    "BASE_IMAGE={$baseImage}",
    '--build-arg',
    "PACKAGES={$packages}",
    '--build-arg',
    "INSTALL_PNPM={$installPnpm}",
    '--build-arg',
    "INSTALL_BUN={$installBun}",
    '--build-arg',
    "BUN_INSTALL_DIR={$bunInstallDir}",
    '--build-arg',
    "INSTALL_BREW={$installBrew}",
    '--build-arg',
    "BREW_INSTALL_DIR={$brewInstallDir}",
    '--build-arg',
    "FINAL_USER={$finalUser}",
    '.',
]);

[$buildStatus] = runCommand($buildCommand);
if ($buildStatus !== 0) {
    exit($buildStatus);
}

[, $containerIds] = runCommand(
    ['docker', 'ps', '-aq', '--filter', 'label=openclaw.sandbox=1'],
    true
);
$containerIds = rtrim($containerIds, "\n");

fwrite(
    STDOUT,
    "Built {$targetImage}.\n" .
    "To use it, set agents.defaults.sandbox.docker.image to \"{$targetImage}\" and restart.\n" .
    "If you want a clean re-create, remove old sandbox containers:\n" .
    "  docker rm -f {$containerIds}\n"
);
