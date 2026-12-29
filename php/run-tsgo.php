<?php
// abstraction-provenance: {"artifact_sha256": "40a52f2d2667e2cb463b39a1f015baf6b2ef33ebfae2d5b4837f103bdc45296c", "source_sha256": "5425378c778f4ef6ac0e8404ecffe774c2d3aea6bad539b4fd772554e566f469", "target_language": "php"}
// run-tsgo.mjs — portiert nach php
// Quelle: javascript, Manager: run-tsgo.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/lib/local-heavy-check-runtime.php';

$cwd = getcwd();
if ($cwd === false) {
    throw new RuntimeException('Unable to determine the current working directory.');
}

$policy = applyLocalTsgoPolicy(array_slice($argv, 1), getenv());
$finalArgs = $policy['args'];
$env = $policy['env'];

$tsgoPath = $cwd . DIRECTORY_SEPARATOR . 'node_modules' . DIRECTORY_SEPARATOR . '.bin' . DIRECTORY_SEPARATOR . 'tsgo';
$tsBuildInfoFile = readFlagValue($finalArgs, '--tsBuildInfoFile');

if ($tsBuildInfoFile !== null && $tsBuildInfoFile !== '') {
    $buildInfoPath = isAbsolutePath($tsBuildInfoFile)
        ? $tsBuildInfoFile
        : $cwd . DIRECTORY_SEPARATOR . $tsBuildInfoFile;
    $buildInfoDirectory = dirname($buildInfoPath);

    if (!is_dir($buildInfoDirectory) && !mkdir($buildInfoDirectory, 0777, true) && !is_dir($buildInfoDirectory)) {
        throw new RuntimeException('Unable to create directory: ' . $buildInfoDirectory);
    }
}

$releaseLock = acquireLocalHeavyCheckLockSync([
    'cwd' => $cwd,
    'env' => $env,
    'toolName' => 'tsgo',
]);

$exitCode = 1;

try {
    $descriptors = [
        0 => STDIN,
        1 => STDOUT,
        2 => STDERR,
    ];

    if (PHP_OS_FAMILY === 'Windows') {
        $command = escapeshellarg($tsgoPath);
        foreach ($finalArgs as $arg) {
            $command .= ' ' . escapeshellarg((string) $arg);
        }
    } else {
        $command = array_merge([$tsgoPath], array_map('strval', $finalArgs));
    }

    $process = @proc_open($command, $descriptors, $pipes, $cwd, $env);
    if (!is_resource($process)) {
        throw new RuntimeException('Unable to start tsgo.');
    }

    $status = proc_close($process);
    $exitCode = $status >= 0 ? $status : 1;
} finally {
    $releaseLock();
}

exit($exitCode);

function readFlagValue(array $args, string $name): ?string
{
    for ($index = 0, $count = count($args); $index < $count; $index++) {
        $arg = (string) $args[$index];

        if ($arg === $name) {
            return isset($args[$index + 1]) ? (string) $args[$index + 1] : null;
        }

        if (str_starts_with($arg, $name . '=')) {
            return substr($arg, strlen($name) + 1);
        }
    }

    return null;
}

function isAbsolutePath(string $path): bool
{
    return str_starts_with($path, '/')
        || str_starts_with($path, '\\')
        || (strlen($path) >= 3 && ctype_alpha($path[0]) && $path[1] === ':' && ($path[2] === '\\' || $path[2] === '/'));
}
