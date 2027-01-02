<?php
// abstraction-provenance: {"artifact_sha256": "6aa52aec7b45a7dc9dd2bf72977dccb74938288efeccbb341dc2698c414fc77f", "source_sha256": "30b068d00de57f3979f795548c3348e1511fda4cab0dd01eb16a7d91c71fbb9d", "target_language": "php"}
// bundle-a2ui.mjs — portiert nach php
// Quelle: javascript, Manager: bundle-a2ui.mjs
// Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py
$rootDir = dirname(__DIR__);
$hashFile = $rootDir . DIRECTORY_SEPARATOR . 'src' . DIRECTORY_SEPARATOR . 'canvas-host' . DIRECTORY_SEPARATOR . 'a2ui' . DIRECTORY_SEPARATOR . '.bundle.hash';
$outputFile = $rootDir . DIRECTORY_SEPARATOR . 'src' . DIRECTORY_SEPARATOR . 'canvas-host' . DIRECTORY_SEPARATOR . 'a2ui' . DIRECTORY_SEPARATOR . 'a2ui.bundle.js';
$a2uiRendererDir = $rootDir . DIRECTORY_SEPARATOR . 'vendor' . DIRECTORY_SEPARATOR . 'a2ui' . DIRECTORY_SEPARATOR . 'renderers' . DIRECTORY_SEPARATOR . 'lit';
$a2uiAppDir = $rootDir . DIRECTORY_SEPARATOR . 'apps' . DIRECTORY_SEPARATOR . 'shared' . DIRECTORY_SEPARATOR . 'OpenClawKit' . DIRECTORY_SEPARATOR . 'Tools' . DIRECTORY_SEPARATOR . 'CanvasA2UI';
$inputPaths = [
    $rootDir . DIRECTORY_SEPARATOR . 'package.json',
    $rootDir . DIRECTORY_SEPARATOR . 'pnpm-lock.yaml',
    $a2uiRendererDir,
    $a2uiAppDir,
];
$ignoredBundleHashInputPrefixes = ['vendor/a2ui/renderers/lit/dist'];

$relativeInputPaths = array_map(
    static fn(string $inputPath): string => normalizePath(relativePath($rootDir, $inputPath)),
    $inputPaths
);

function fail(string $message): never
{
    fwrite(STDERR, $message . PHP_EOL);
    fwrite(STDERR, "A2UI bundling failed. Re-run with: pnpm canvas:a2ui:bundle" . PHP_EOL);
    fwrite(STDERR, "If this persists, verify pnpm deps and try again." . PHP_EOL);
    exit(1);
}

function normalizePath(string $filePath): string
{
    return str_replace(DIRECTORY_SEPARATOR, '/', $filePath);
}

function absolutePath(string $filePath): string
{
    if (!str_starts_with($filePath, DIRECTORY_SEPARATOR) && !preg_match('/^[A-Za-z]:[\\\\\/]/', $filePath)) {
        $filePath = getcwd() . DIRECTORY_SEPARATOR . $filePath;
    }

    $filePath = str_replace(['/', '\\'], DIRECTORY_SEPARATOR, $filePath);
    $prefix = '';
    if (preg_match('/^[A-Za-z]:/', $filePath, $matches)) {
        $prefix = $matches[0];
        $filePath = substr($filePath, strlen($prefix));
    } elseif (str_starts_with($filePath, DIRECTORY_SEPARATOR)) {
        $prefix = DIRECTORY_SEPARATOR;
    }

    $parts = [];
    foreach (explode(DIRECTORY_SEPARATOR, $filePath) as $part) {
        if ($part === '' || $part === '.') {
            continue;
        }
        if ($part === '..') {
            if ($parts !== []) {
                array_pop($parts);
            }
            continue;
        }
        $parts[] = $part;
    }

    if ($prefix === DIRECTORY_SEPARATOR) {
        return DIRECTORY_SEPARATOR . implode(DIRECTORY_SEPARATOR, $parts);
    }
    if ($prefix !== '') {
        return $prefix . DIRECTORY_SEPARATOR . implode(DIRECTORY_SEPARATOR, $parts);
    }
    return implode(DIRECTORY_SEPARATOR, $parts);
}

function relativePath(string $from, string $to): string
{
    $from = absolutePath($from);
    $to = absolutePath($to);

    $fromDrive = '';
    $toDrive = '';
    if (preg_match('/^[A-Za-z]:/', $from, $matches)) {
        $fromDrive = strtolower($matches[0]);
        $from = substr($from, strlen($matches[0]));
    }
    if (preg_match('/^[A-Za-z]:/', $to, $matches)) {
        $toDrive = strtolower($matches[0]);
        $to = substr($to, strlen($matches[0]));
    }
    if ($fromDrive !== $toDrive) {
        return $toDrive . $to;
    }

    $fromParts = array_values(array_filter(explode(DIRECTORY_SEPARATOR, trim($from, DIRECTORY_SEPARATOR)), 'strlen'));
    $toParts = array_values(array_filter(explode(DIRECTORY_SEPARATOR, trim($to, DIRECTORY_SEPARATOR)), 'strlen'));

    $common = 0;
    $limit = min(count($fromParts), count($toParts));
    while ($common < $limit && $fromParts[$common] === $toParts[$common]) {
        $common++;
    }

    return implode(DIRECTORY_SEPARATOR, array_merge(
        array_fill(0, count($fromParts) - $common, '..'),
        array_slice($toParts, $common)
    ));
}

function isBundleHashInputPath(string $filePath, ?string $repoRoot = null): bool
{
    global $rootDir, $ignoredBundleHashInputPrefixes;

    $repoRoot ??= $rootDir;
    $relative = normalizePath(relativePath($repoRoot, $filePath));

    foreach ($ignoredBundleHashInputPrefixes as $ignoredPath) {
        if ($relative === $ignoredPath || str_starts_with($relative, $ignoredPath . '/')) {
            return false;
        }
    }

    return true;
}

function getLocalRolldownCliCandidates(?string $repoRoot = null): array
{
    global $rootDir;

    $repoRoot ??= $rootDir;
    return [
        $repoRoot . DIRECTORY_SEPARATOR . 'node_modules' . DIRECTORY_SEPARATOR . 'rolldown' . DIRECTORY_SEPARATOR . 'bin' . DIRECTORY_SEPARATOR . 'cli.mjs',
        $repoRoot . DIRECTORY_SEPARATOR . 'node_modules' . DIRECTORY_SEPARATOR . '.pnpm' . DIRECTORY_SEPARATOR . 'node_modules' . DIRECTORY_SEPARATOR . 'rolldown' . DIRECTORY_SEPARATOR . 'bin' . DIRECTORY_SEPARATOR . 'cli.mjs',
        $repoRoot . DIRECTORY_SEPARATOR . 'node_modules' . DIRECTORY_SEPARATOR . '.pnpm' . DIRECTORY_SEPARATOR . 'rolldown@1.0.0-rc.12' . DIRECTORY_SEPARATOR . 'node_modules' . DIRECTORY_SEPARATOR . 'rolldown' . DIRECTORY_SEPARATOR . 'bin' . DIRECTORY_SEPARATOR . 'cli.mjs',
    ];
}

function pathExists(string $targetPath): bool
{
    return @stat($targetPath) !== false;
}

function walkFiles(string $entryPath, array &$files): void
{
    if (!isBundleHashInputPath($entryPath)) {
        return;
    }

    $stat = @stat($entryPath);
    if ($stat === false) {
        throw new RuntimeException("Unable to access path: {$entryPath}");
    }

    if (($stat['mode'] & 0170000) !== 0040000) {
        $files[] = $entryPath;
        return;
    }

    $entries = @scandir($entryPath);
    if ($entries === false) {
        throw new RuntimeException("Unable to read directory: {$entryPath}");
    }

    foreach ($entries as $entry) {
        if ($entry === '.' || $entry === '..') {
            continue;
        }
        walkFiles($entryPath . DIRECTORY_SEPARATOR . $entry, $files);
    }
}

function runProcess(array $command, ?string $cwd = null, bool $inheritStdio = false): array
{
    $descriptors = $inheritStdio
        ? [
            0 => STDIN,
            1 => STDOUT,
            2 => STDERR,
        ]
        : [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ];

    $process = @proc_open($command, $descriptors, $pipes, $cwd, null);
    if (!is_resource($process)) {
        return ['status' => 1, 'stdout' => '', 'stderr' => 'Unable to start process'];
    }

    if (!$inheritStdio) {
        fclose($pipes[0]);
        $stdout = stream_get_contents($pipes[1]);
        $stderr = stream_get_contents($pipes[2]);
        fclose($pipes[1]);
        fclose($pipes[2]);
    } else {
        $stdout = '';
        $stderr = '';
    }

    $status = proc_close($process);
    return ['status' => $status, 'stdout' => $stdout, 'stderr' => $stderr];
}

function listTrackedInputFiles(): ?array
{
    global $rootDir, $relativeInputPaths;

    $result = runProcess(
        array_merge(['git', 'ls-files', '--'], $relativeInputPaths),
        $rootDir
    );

    if ($result['status'] !== 0) {
        return null;
    }

    $files = [];
    foreach (explode("\n", $result['stdout']) as $filePath) {
        if ($filePath === '') {
            continue;
        }
        $absoluteFilePath = $rootDir . DIRECTORY_SEPARATOR . str_replace(['/', '\\'], DIRECTORY_SEPARATOR, $filePath);
        if (isBundleHashInputPath($absoluteFilePath)) {
            $files[] = $absoluteFilePath;
        }
    }

    return $files;
}

function computeHash(): string
{
    global $rootDir, $inputPaths;

    $files = listTrackedInputFiles();
    if ($files === null) {
        $files = [];
        foreach ($inputPaths as $inputPath) {
            walkFiles($inputPath, $files);
        }
    }

    usort($files, static fn(string $left, string $right): int => strcmp(normalizePath($left), normalizePath($right)));

    $hash = hash_init('sha256');
    foreach ($files as $filePath) {
        $contents = @file_get_contents($filePath);
        if ($contents === false) {
            throw new RuntimeException("Unable to read file: {$filePath}");
        }
        hash_update($hash, normalizePath(relativePath($rootDir, $filePath)));
        hash_update($hash, "\0");
        hash_update($hash, $contents);
        hash_update($hash, "\0");
    }

    return hash_final($hash);
}

function windowsQuoteArgument(string $argument): string
{
    if ($argument === '') {
        return '""';
    }
    if (!preg_match('/[\s"]/u', $argument)) {
        return $argument;
    }

    $quoted = '"';
    $backslashes = 0;
    $length = strlen($argument);
    for ($i = 0; $i < $length; $i++) {
        $char = $argument[$i];
        if ($char === '\\') {
            $backslashes++;
            continue;
        }
        if ($char === '"') {
            $quoted .= str_repeat('\\', $backslashes * 2 + 1) . '"';
            $backslashes = 0;
            continue;
        }
        $quoted .= str_repeat('\\', $backslashes) . $char;
        $backslashes = 0;
    }
    $quoted .= str_repeat('\\', $backslashes * 2) . '"';
    return $quoted;
}

function runStep(string $command, array $arguments): void
{
    $isWindows = PHP_OS_FAMILY === 'Windows';

    if ($isWindows && preg_match('/\.(cmd|bat)$/i', $command)) {
        $comSpec = getenv('ComSpec') ?: 'cmd.exe';
        $commandLine = implode(' ', array_map('windowsQuoteArgument', array_merge([$command], $arguments)));
        $process = @proc_open(
            [$comSpec, '/d', '/s', '/c', '"' . $commandLine . '"'],
            [
                0 => STDIN,
                1 => STDOUT,
                2 => STDERR,
            ],
            $pipes,
            $GLOBALS['rootDir'],
            null
        );
    } else {
        $process = @proc_open(
            array_merge([$command], $arguments),
            [
                0 => STDIN,
                1 => STDOUT,
                2 => STDERR,
            ],
            $pipes,
            $GLOBALS['rootDir'],
            null
        );
    }

    if (!is_resource($process)) {
        exit(1);
    }

    $status = proc_close($process);
    if ($status !== 0) {
        exit($status >= 0 ? $status : 1);
    }
}

function runPnpm(array $pnpmArgs): void
{
    $npmExecPath = getenv('npm_execpath');
    if ($npmExecPath !== false && $npmExecPath !== '') {
        runStep('node', array_merge([$npmExecPath], $pnpmArgs));
        return;
    }

    $command = PHP_OS_FAMILY === 'Windows' ? 'pnpm.cmd' : 'pnpm';
    runStep($command, $pnpmArgs);
}

function main(): void
{
    global $a2uiRendererDir, $a2uiAppDir, $outputFile, $hashFile, $rootDir;

    $hasRendererDir = pathExists($a2uiRendererDir);
    $hasAppDir = pathExists($a2uiAppDir);
    $hasOutputFile = pathExists($outputFile);

    if (!$hasRendererDir || !$hasAppDir) {
        if ($hasOutputFile) {
            echo "A2UI sources missing; keeping prebuilt bundle." . PHP_EOL;
            return;
        }

        if (getenv('OPENCLAW_SPARSE_PROFILE') !== false || getenv('OPENCLAW_A2UI_SKIP_MISSING') === '1') {
            fwrite(STDERR, "A2UI sources missing; skipping bundle because OPENCLAW_A2UI_SKIP_MISSING=1 or OPENCLAW_SPARSE_PROFILE is set." . PHP_EOL);
            return;
        }

        fail("A2UI sources missing and no prebuilt bundle found at: {$outputFile}");
    }

    $currentHash = computeHash();
    if (pathExists($hashFile)) {
        $previousHash = trim((string) file_get_contents($hashFile));
        if ($previousHash === $currentHash && $hasOutputFile) {
            echo "A2UI bundle up to date; skipping." . PHP_EOL;
            return;
        }
    }

    runPnpm([
        '-s',
        'exec',
        'tsc',
        '-p',
        $a2uiRendererDir . DIRECTORY_SEPARATOR . 'tsconfig.json',
    ]);

    $localRolldownCli = null;
    foreach (getLocalRolldownCliCandidates($rootDir) as $candidate) {
        if (pathExists($candidate)) {
            $localRolldownCli = $candidate;
            break;
        }
    }

    if ($localRolldownCli !== null) {
        runStep('node', [
            $localRolldownCli,
            '-c',
            $a2uiAppDir . DIRECTORY_SEPARATOR . 'rolldown.config.mjs',
        ]);
    } else {
        runPnpm([
            '-s',
            'exec',
            'rolldown',
            '-c',
            $a2uiAppDir . DIRECTORY_SEPARATOR . 'rolldown.config.mjs',
        ]);
    }

    if (@file_put_contents($hashFile, $currentHash . "\n") === false) {
        throw new RuntimeException("Unable to write hash file: {$hashFile}");
    }
}

$scriptFilename = $_SERVER['SCRIPT_FILENAME'] ?? '';
if ($scriptFilename !== '' && realpath($scriptFilename) === realpath(__FILE__)) {
    try {
        main();
    } catch (Throwable $error) {
        fail($error->getMessage());
    }
}
