<?php
// abstraction-provenance: {"artifact_sha256": "68d151f260276890da50c848606cc55fe9b16fa4b81dceeb380123b36dbd9a3b", "source_sha256": "12dffdae6f3576ff268694787ca9415cbb1e307cb0b7cb39a0784412c35e1318", "target_language": "php"}
// run-extension-oxlint.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/run-extension-oxlint.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/local-heavy-check-runtime.php';

function runExtensionOxlint(array $params): void
{
    $repoRoot = getcwd();
    if ($repoRoot === false) {
        throw new RuntimeException('Unable to determine the current working directory.');
    }

    $oxlintPath = resolvePath($repoRoot, 'node_modules/.bin/oxlint');
    $env = getProcessEnvironment();

    $releaseLock = acquireLocalHeavyCheckLockSync([
        'cwd' => $repoRoot,
        'env' => $env,
        'toolName' => $params['toolName'],
        'lockName' => $params['lockName'],
    ]);

    $tempDir = createTemporaryDirectory(sys_get_temp_dir(), $params['tempDirPrefix']);
    $tempConfigPath = $tempDir . DIRECTORY_SEPARATOR . 'oxlint.json';
    $exitCode = 0;

    try {
        prepareExtensionPackageBoundaryArtifacts($repoRoot);

        $extensionFiles = [];
        foreach ($params['roots'] as $root) {
            $extensionFiles = array_merge(
                $extensionFiles,
                collectTypeScriptFiles(resolvePath($repoRoot, $root), $repoRoot)
            );
        }

        if (count($extensionFiles) === 0) {
            fwrite(STDERR, $params['emptyMessage'] . PHP_EOL);
            exit(1);
        }

        writeTempOxlintConfig($repoRoot, $tempConfigPath);

        $arguments = array_merge(
            ['-c', $tempConfigPath],
            array_slice($_SERVER['argv'] ?? [], 1),
            $extensionFiles
        );

        $policy = applyLocalOxlintPolicy($arguments, $env);
        $finalArguments = $policy['args'];
        $env = $policy['env'];

        $command = array_merge([$oxlintPath], $finalArguments);
        $result = runCommand(
            $command,
            null,
            $env,
            PHP_OS_FAMILY === 'Windows'
        );

        if ($result['error'] !== null) {
            throw $result['error'];
        }

        $exitCode = $result['status'] ?? 1;
    } finally {
        removeDirectoryRecursively($tempDir);
        $releaseLock();
    }

    exit($exitCode);
}

function prepareExtensionPackageBoundaryArtifacts(string $repoRoot): void
{
    $env = getProcessEnvironment();
    $releaseLock = acquireLocalHeavyCheckLockSync([
        'cwd' => $repoRoot,
        'env' => $env,
        'toolName' => 'extension-package-boundary-artifacts',
        'lockName' => 'extension-package-boundary-artifacts',
    ]);

    $exitCode = 0;

    try {
        $scriptPath = resolvePath(
            $repoRoot,
            'scripts/prepare-extension-package-boundary-artifacts.mjs'
        );

        $result = runCommand(
            [getenv('NODE') ?: 'node', $scriptPath],
            $repoRoot,
            $env,
            false
        );

        if ($result['error'] !== null) {
            throw $result['error'];
        }

        $exitCode = $result['status'] ?? 1;
    } finally {
        $releaseLock();
    }

    if ($exitCode !== 0) {
        $GLOBALS['exitCode'] = $exitCode;
    }
}

function writeTempOxlintConfig(string $repoRoot, string $configPath): void
{
    $sourcePath = resolvePath($repoRoot, '.oxlintrc.json');
    $configContents = file_get_contents($sourcePath);

    if ($configContents === false) {
        throw new RuntimeException("Unable to read {$sourcePath}.");
    }

    $config = json_decode($configContents);

    if (json_last_error() !== JSON_ERROR_NONE) {
        throw new RuntimeException('Invalid JSON in .oxlintrc.json: ' . json_last_error_msg());
    }

    if (is_object($config)) {
        unset($config->{'$schema'});
    }

    if (is_object($config) && isset($config->ignorePatterns) && is_array($config->ignorePatterns)) {
        foreach ($config->ignorePatterns as $pattern) {
            if (!is_string($pattern)) {
                throw new TypeError('Ignore patterns must be strings.');
            }

            if (isTopLevelExtensionsIgnorePattern($pattern)) {
                $encodedPattern = json_encode($pattern, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
                throw new RuntimeException(
                    'Refusing to run extension oxlint with .oxlintrc.json ignore pattern '
                    . $encodedPattern
                    . '. Remove the top-level extensions ignore so root and focused lint agree.'
                );
            }
        }
    }

    $json = json_encode(
        $config,
        JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE
    );

    if ($json === false) {
        throw new RuntimeException('Unable to encode the temporary oxlint configuration.');
    }

    $json = preg_replace_callback(
        '/^( +)/m',
        static fn(array $matches): string => str_repeat(' ', intdiv(strlen($matches[1]), 2)),
        $json
    );

    if (file_put_contents($configPath, $json . PHP_EOL) === false) {
        throw new RuntimeException("Unable to write {$configPath}.");
    }
}

function isTopLevelExtensionsIgnorePattern(string $pattern): bool
{
    $normalized = str_replace('\\', '/', trim($pattern));
    $normalized = preg_replace('/^\.?\//', '', $normalized);

    return in_array($normalized, ['extensions', 'extensions/', 'extensions/**'], true);
}

function collectTypeScriptFiles(string $directoryPath, string $repoRoot): array
{
    $entries = scandir($directoryPath);

    if ($entries === false) {
        throw new RuntimeException("Unable to read directory {$directoryPath}.");
    }

    $entries = array_values(array_diff($entries, ['.', '..']));
    usort($entries, static fn(string $a, string $b): int => strcoll($a, $b));

    $files = [];

    foreach ($entries as $entry) {
        $entryPath = $directoryPath . DIRECTORY_SEPARATOR . $entry;

        if (is_link($entryPath)) {
            continue;
        }

        if (is_dir($entryPath)) {
            $files = array_merge(
                $files,
                collectTypeScriptFiles($entryPath, $repoRoot)
            );
            continue;
        }

        if (!is_file($entryPath)) {
            continue;
        }

        if (!str_ends_with($entry, '.ts') && !str_ends_with($entry, '.tsx')) {
            continue;
        }

        $relativePath = substr($entryPath, strlen(rtrim($repoRoot, DIRECTORY_SEPARATOR)) + 1);
        $files[] = str_replace(DIRECTORY_SEPARATOR, '/', $relativePath);
    }

    return $files;
}

function runCommand(
    array $command,
    ?string $cwd,
    array $env,
    bool $useShell
): array {
    if ($useShell) {
        $commandString = implode(' ', array_map('escapeshellarg', $command));
        $commandForProcess = $commandString;
    } else {
        $commandForProcess = $command;
    }

    $descriptors = [
        0 => STDIN,
        1 => STDOUT,
        2 => STDERR,
    ];

    $process = @proc_open(
        $commandForProcess,
        $descriptors,
        $pipes,
        $cwd,
        $env,
        ['bypass_shell' => !$useShell]
    );

    if (!is_resource($process)) {
        return [
            'status' => null,
            'error' => new RuntimeException('Unable to start process: ' . implode(' ', $command)),
        ];
    }

    $status = proc_close($process);

    return [
        'status' => $status === -1 ? null : $status,
        'error' => null,
    ];
}

function getProcessEnvironment(): array
{
    $environment = getenv();

    if (!is_array($environment)) {
        return [];
    }

    return array_map(
        static fn($value): string => (string) $value,
        $environment
    );
}

function resolvePath(string $basePath, string $path): string
{
    if (preg_match('~^(?:/|[A-Za-z]:[\\\\/])~', $path) === 1) {
        return normalizePath($path);
    }

    return normalizePath($basePath . DIRECTORY_SEPARATOR . $path);
}

function normalizePath(string $path): string
{
    $path = str_replace('\\', '/', $path);
    $prefix = '';

    if (preg_match('/^[A-Za-z]:/', $path, $matches) === 1) {
        $prefix = $matches[0];
        $path = substr($path, strlen($prefix));
    } elseif (str_starts_with($path, '/')) {
        $prefix = '/';
    }

    $parts = [];
    foreach (explode('/', $path) as $part) {
        if ($part === '' || $part === '.') {
            continue;
        }

        if ($part === '..') {
            if (count($parts) > 0 && end($parts) !== '..') {
                array_pop($parts);
            } elseif ($prefix === '') {
                $parts[] = '..';
            }
            continue;
        }

        $parts[] = $part;
    }

    $normalized = $prefix . implode('/', $parts);

    return $normalized === '' ? '.' : $normalized;
}

function createTemporaryDirectory(string $baseDirectory, string $prefix): string
{
    $baseDirectory = rtrim($baseDirectory, DIRECTORY_SEPARATOR);

    for ($attempt = 0; $attempt < 100; $attempt++) {
        $path = $baseDirectory . DIRECTORY_SEPARATOR . $prefix . bin2hex(random_bytes(6));

        if (@mkdir($path, 0700)) {
            return $path;
        }
    }

    throw new RuntimeException('Unable to create a temporary directory.');
}

function removeDirectoryRecursively(string $directoryPath): void
{
    if (!file_exists($directoryPath) && !is_link($directoryPath)) {
        return;
    }

    if (is_link($directoryPath) || !is_dir($directoryPath)) {
        @unlink($directoryPath);
        return;
    }

    $entries = scandir($directoryPath);
    if ($entries !== false) {
        foreach ($entries as $entry) {
            if ($entry === '.' || $entry === '..') {
                continue;
            }

            removeDirectoryRecursively($directoryPath . DIRECTORY_SEPARATOR . $entry);
        }
    }

    @rmdir($directoryPath);
}
