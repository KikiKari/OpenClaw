<?php
// abstraction-provenance: {"artifact_sha256": "fb48fd1679f37fb0fc412dbe14d2e706a6ed42a660f01e71922edca2b24e5983", "source_sha256": "a06acfb1e69451fcfc8e5635f9059bac455efbbaca76e0edae285b866e7f8409", "target_language": "php"}
// run-node.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-node.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/build-stamp.php';
require_once __DIR__ . '/lib/bundled-plugin-paths.php';
require_once __DIR__ . '/runtime-postbuild.php';

$buildScript = 'scripts/tsdown-build.mjs';
$compilerArgs = [$buildScript, '--no-clean'];

$runNodeSourceRoots = ['src', BUNDLED_PLUGIN_ROOT_DIR];
$runNodeConfigFiles = ['tsconfig.json', 'package.json', 'tsdown.config.ts'];
$runNodeWatchedPaths = array_merge($runNodeSourceRoots, $runNodeConfigFiles);

function runNodeNormalizePath($filePath): string
{
    return str_replace('\\', '/', (string) ($filePath ?? ''));
}

function runNodeIsIgnoredSourcePath($relativePath): bool
{
    $normalizedPath = runNodeNormalizePath($relativePath);

    return str_ends_with($normalizedPath, '.test.ts')
        || str_ends_with($normalizedPath, '.test.tsx')
        || str_ends_with($normalizedPath, 'test-helpers.ts');
}

function runNodeIsBuildRelevantSourcePath($relativePath): bool
{
    $normalizedPath = runNodeNormalizePath($relativePath);

    return preg_match('/\.(?:[cm]?[jt]sx?)$/', $normalizedPath) === 1
        && !runNodeIsIgnoredSourcePath($normalizedPath);
}

function isBuildRelevantRunNodePath($repoPath): bool
{
    global $runNodeConfigFiles;

    $normalizedPath = preg_replace('/^\.\/+/', '', runNodeNormalizePath($repoPath));

    if (in_array($normalizedPath, $runNodeConfigFiles, true)) {
        return true;
    }
    if (str_starts_with($normalizedPath, 'src/')) {
        return !runNodeIsIgnoredSourcePath(substr($normalizedPath, strlen('src/')));
    }
    if (str_starts_with($normalizedPath, BUNDLED_PLUGIN_PATH_PREFIX)) {
        return runNodeIsBuildRelevantSourcePath(
            substr($normalizedPath, strlen(BUNDLED_PLUGIN_PATH_PREFIX))
        );
    }

    return false;
}

function runNodeIsRestartRelevantExtensionPath($relativePath): bool
{
    $normalizedPath = runNodeNormalizePath($relativePath);
    $basename = basename($normalizedPath);

    if (in_array($basename, ['openclaw.plugin.json', 'package.json'], true)) {
        return true;
    }

    return runNodeIsBuildRelevantSourcePath($normalizedPath);
}

function isRestartRelevantRunNodePath($repoPath): bool
{
    global $runNodeConfigFiles;

    $normalizedPath = preg_replace('/^\.\/+/', '', runNodeNormalizePath($repoPath));

    if (in_array($normalizedPath, $runNodeConfigFiles, true)) {
        return true;
    }
    if (str_starts_with($normalizedPath, 'src/')) {
        return !runNodeIsIgnoredSourcePath(substr($normalizedPath, strlen('src/')));
    }
    if (str_starts_with($normalizedPath, BUNDLED_PLUGIN_PATH_PREFIX)) {
        return runNodeIsRestartRelevantExtensionPath(
            substr($normalizedPath, strlen(BUNDLED_PLUGIN_PATH_PREFIX))
        );
    }

    return false;
}

function runNodeJoinPath(string ...$parts): string
{
    if ($parts === []) {
        return '.';
    }

    $path = array_shift($parts);
    foreach ($parts as $part) {
        if ($part === '') {
            continue;
        }
        $path = rtrim($path, '/\\') . DIRECTORY_SEPARATOR . ltrim($part, '/\\');
    }

    return $path;
}

function runNodeRelativePath(string $from, string $to): string
{
    $fromReal = realpath($from);
    $toReal = realpath($to);

    $fromPath = runNodeNormalizePath($fromReal !== false ? $fromReal : $from);
    $toPath = runNodeNormalizePath($toReal !== false ? $toReal : $to);

    $fromParts = explode('/', rtrim($fromPath, '/'));
    $toParts = explode('/', rtrim($toPath, '/'));

    while ($fromParts !== [] && $toParts !== [] && $fromParts[0] === $toParts[0]) {
        array_shift($fromParts);
        array_shift($toParts);
    }

    return implode('/', array_merge(array_fill(0, count($fromParts), '..'), $toParts));
}

function runNodeStatMtime($filePath): ?float
{
    $mtime = @filemtime($filePath);

    return $mtime === false ? null : ($mtime * 1000.0);
}

function runNodeIsExcludedSource(string $filePath, string $sourceRoot, string $sourceRootName): bool
{
    $relativePath = runNodeNormalizePath(runNodeRelativePath($sourceRoot, $filePath));
    if (str_starts_with($relativePath, '..')) {
        return false;
    }

    $repoPath = trim($sourceRootName . '/' . $relativePath, '/');

    return !isBuildRelevantRunNodePath($repoPath);
}

function runNodeFindLatestMtime(string $dirPath, ?callable $shouldSkip): ?float
{
    $latest = null;
    $queue = [$dirPath];

    while ($queue !== []) {
        $current = array_pop($queue);
        $entries = @scandir($current);
        if ($entries === false) {
            continue;
        }

        foreach ($entries as $name) {
            if ($name === '.' || $name === '..') {
                continue;
            }

            $fullPath = runNodeJoinPath($current, $name);
            $stat = @lstat($fullPath);
            if ($stat === false) {
                continue;
            }

            $type = $stat['mode'] & 0170000;
            if ($type === 0040000) {
                $queue[] = $fullPath;
                continue;
            }
            if ($type !== 0100000) {
                continue;
            }
            if ($shouldSkip !== null && $shouldSkip($fullPath)) {
                continue;
            }

            $mtime = runNodeStatMtime($fullPath);
            if ($mtime !== null && ($latest === null || $mtime > $latest)) {
                $latest = $mtime;
            }
        }
    }

    return $latest;
}

function runNodeRunSyncCommand(string $command, array $args, array $options): array
{
    $cwd = $options['cwd'] ?? getcwd();
    $argv = array_merge([$command], $args);
    $escaped = implode(' ', array_map('escapeshellarg', $argv));

    $descriptors = [
        0 => ['file', '/dev/null', 'r'],
        1 => ['pipe', 'w'],
        2 => ['file', '/dev/null', 'w'],
    ];

    $process = @proc_open($escaped, $descriptors, $pipes, $cwd ?: null, $options['env'] ?? null);
    if (!is_resource($process)) {
        return ['status' => 1, 'stdout' => ''];
    }

    $stdout = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    $status = proc_close($process);

    return ['status' => $status, 'stdout' => $stdout === false ? '' : $stdout];
}

function runNodeReadGitStatus(array $deps): ?string
{
    global $runNodeWatchedPaths;

    try {
        if (isset($deps['spawnSync']) && is_callable($deps['spawnSync'])) {
            $result = ($deps['spawnSync'])(
                'git',
                array_merge(
                    ['status', '--porcelain', '--untracked-files=normal', '--'],
                    $runNodeWatchedPaths
                ),
                [
                    'cwd' => $deps['cwd'],
                    'encoding' => 'utf8',
                    'stdio' => ['ignore', 'pipe', 'ignore'],
                ]
            );

            if (is_array($result)) {
                $status = $result['status'] ?? null;
                $stdout = $result['stdout'] ?? '';
            } else {
                $status = $result->status ?? null;
                $stdout = $result->stdout ?? '';
            }

            return $status === 0 ? (string) $stdout : null;
        }

        $result = runNodeRunSyncCommand(
            'git',
            array_merge(
                ['status', '--porcelain', '--untracked-files=normal', '--'],
                $runNodeWatchedPaths
            ),
            ['cwd' => $deps['cwd'], 'env' => $deps['env']]
        );

        return $result['status'] === 0 ? $result['stdout'] : null;
    } catch (Throwable $error) {
        return null;
    }
}

function runNodeParseGitStatusPaths(string $output): array
{
    $paths = [];

    foreach (explode("\n", $output) as $line) {
        foreach (explode(' -> ', substr($line, 3)) as $entry) {
            $entry = runNodeNormalizePath(trim($entry));
            if ($entry !== '') {
                $paths[] = $entry;
            }
        }
    }

    return $paths;
}

function runNodeHasDirtySourceTree(array $deps): ?bool
{
    $output = runNodeReadGitStatus($deps);
    if ($output === null) {
        return null;
    }

    foreach (runNodeParseGitStatusPaths($output) as $repoPath) {
        if (isBuildRelevantRunNodePath($repoPath)) {
            return true;
        }
    }

    return false;
}

function runNodeReadBuildStamp(array $deps): array
{
    $mtime = runNodeStatMtime($deps['buildStampPath']);
    if ($mtime === null) {
        return ['mtime' => null, 'head' => null];
    }

    try {
        $raw = trim((string) file_get_contents($deps['buildStampPath']));
        if (!str_starts_with($raw, '{')) {
            return ['mtime' => $mtime, 'head' => null];
        }

        $parsed = json_decode($raw);
        $head = isset($parsed->head) && is_string($parsed->head) && trim($parsed->head) !== ''
            ? trim($parsed->head)
            : null;

        return ['mtime' => $mtime, 'head' => $head];
    } catch (Throwable $error) {
        return ['mtime' => $mtime, 'head' => null];
    }
}

function runNodeHasSourceMtimeChanged(float $stampMtime, array $deps): bool
{
    $latestSourceMtime = null;

    foreach ($deps['sourceRoots'] as $sourceRoot) {
        $sourceMtime = runNodeFindLatestMtime(
            $sourceRoot['path'],
            fn(string $candidate): bool => runNodeIsExcludedSource(
                $candidate,
                $sourceRoot['path'],
                $sourceRoot['name']
            )
        );

        if ($sourceMtime !== null
            && ($latestSourceMtime === null || $sourceMtime > $latestSourceMtime)
        ) {
            $latestSourceMtime = $sourceMtime;
        }
    }

    return $latestSourceMtime !== null && $latestSourceMtime > $stampMtime;
}

function resolveBuildRequirement(array $deps): array
{
    if (($deps['env']['OPENCLAW_FORCE_BUILD'] ?? null) === '1') {
        return ['shouldBuild' => true, 'reason' => 'force_build'];
    }

    $stamp = runNodeReadBuildStamp($deps);
    if ($stamp['mtime'] === null) {
        return ['shouldBuild' => true, 'reason' => 'missing_build_stamp'];
    }
    if (runNodeStatMtime($deps['distEntry']) === null) {
        return ['shouldBuild' => true, 'reason' => 'missing_dist_entry'];
    }

    foreach ($deps['configFiles'] as $filePath) {
        $mtime = runNodeStatMtime($filePath);
        if ($mtime !== null && $mtime > $stamp['mtime']) {
            return ['shouldBuild' => true, 'reason' => 'config_newer'];
        }
    }

    $currentHead = function_exists('resolveGitHead') ? resolveGitHead($deps) : null;
    if ($currentHead && !$stamp['head']) {
        return ['shouldBuild' => true, 'reason' => 'build_stamp_missing_head'];
    }
    if ($currentHead && $stamp['head'] && $currentHead !== $stamp['head']) {
        return ['shouldBuild' => true, 'reason' => 'git_head_changed'];
    }
    if ($currentHead) {
        $dirty = runNodeHasDirtySourceTree($deps);
        if ($dirty === true) {
            return ['shouldBuild' => true, 'reason' => 'dirty_watched_tree'];
        }
        if ($dirty === false) {
            return ['shouldBuild' => false, 'reason' => 'clean'];
        }
    }

    if (runNodeHasSourceMtimeChanged($stamp['mtime'], $deps)) {
        return ['shouldBuild' => true, 'reason' => 'source_mtime_newer'];
    }

    return ['shouldBuild' => false, 'reason' => 'clean'];
}

function runNodeFormatBuildReason(string $reason): string
{
    $labels = [
        'force_build' => 'forced by OPENCLAW_FORCE_BUILD',
        'missing_build_stamp' => 'build stamp missing',
        'missing_dist_entry' => 'dist entry missing',
        'config_newer' => 'config newer than build stamp',
        'build_stamp_missing_head' => 'build stamp missing git head',
        'git_head_changed' => 'git head changed',
        'dirty_watched_tree' => 'dirty watched source tree',
        'source_mtime_newer' => 'source mtime newer than build stamp',
        'clean' => 'clean',
    ];

    return $labels[$reason] ?? $reason;
}

function runNodeGetSignalExitCode(string $signal): int
{
    return match ($signal) {
        'SIGINT' => 130,
        'SIGTERM' => 143,
        default => 1,
    };
}

function runNodeLogRunner(string $message, array $deps): void
{
    if (($deps['env']['OPENCLAW_RUNNER_LOG'] ?? null) === '0') {
        return;
    }

    $line = "[openclaw] {$message}\n";
    $stderr = $deps['stderr'] ?? STDERR;

    if (is_resource($stderr)) {
        fwrite($stderr, $line);
    } elseif (is_object($stderr) && method_exists($stderr, 'write')) {
        $stderr->write($line);
    }
}

function runNodeWaitForProcess(string $command, array $args, array $deps): array
{
    $argv = array_merge([$command], $args);
    $escaped = implode(' ', array_map('escapeshellarg', $argv));

    $descriptors = [
        0 => ['file', 'php://stdin', 'r'],
        1 => ['file', 'php://stdout', 'w'],
        2 => ['file', 'php://stderr', 'w'],
    ];

    $process = @proc_open(
        $escaped,
        $descriptors,
        $pipes,
        $deps['cwd'],
        $deps['env']
    );

    if (!is_resource($process)) {
        return ['exitCode' => 1, 'exitSignal' => null, 'forwardedSignal' => null];
    }

    $forwardedSignal = null;
    $previousAsyncSignals = function_exists('pcntl_async_signals')
        ? pcntl_async_signals(true)
        : null;
    $previousHandlers = [];

    if (function_exists('pcntl_signal')) {
        foreach (['SIGINT', 'SIGTERM'] as $signalName) {
            if (!defined($signalName)) {
                continue;
            }

            $signalNumber = constant($signalName);
            $previousHandlers[$signalName] = pcntl_signal_get_handler($signalNumber);
            pcntl_signal($signalNumber, function () use (&$forwardedSignal, $signalName, $signalNumber, $process): void {
                if ($forwardedSignal !== null) {
                    return;
                }
                $forwardedSignal = $signalName;
                @proc_terminate($process, $signalNumber);
            });
        }
    }

    $exitCode = null;
    $exitSignal = null;

    try {
        while (true) {
            if (function_exists('pcntl_signal_dispatch')) {
                pcntl_signal_dispatch();
            }

            $status = proc_get_status($process);
            if (!$status['running']) {
                if (!empty($status['signaled'])) {
                    $exitSignal = $status['termsig'] === SIGINT
                        ? 'SIGINT'
                        : ($status['termsig'] === SIGTERM ? 'SIGTERM' : null);
                }
                $exitCode = $status['exitcode'] >= 0 ? $status['exitcode'] : null;
                break;
            }

            usleep(50000);
        }
    } finally {
        if (function_exists('pcntl_signal')) {
            foreach ($previousHandlers as $signalName => $handler) {
                pcntl_signal(constant($signalName), $handler);
            }
        }
        if ($previousAsyncSignals !== null && function_exists('pcntl_async_signals')) {
            pcntl_async_signals($previousAsyncSignals);
        }
    }

    $closeCode = proc_close($process);
    if ($exitCode === null && $closeCode >= 0) {
        $exitCode = $closeCode;
    }

    return [
        'exitCode' => $exitCode,
        'exitSignal' => $exitSignal,
        'forwardedSignal' => $forwardedSignal,
    ];
}

function runNodeRunOpenClaw(array $deps): int
{
    $result = runNodeWaitForProcess(
        $deps['execPath'],
        array_merge(['openclaw.mjs'], $deps['args']),
        $deps
    );

    if ($result['exitSignal'] !== null) {
        return runNodeGetSignalExitCode($result['exitSignal']);
    }
    if ($result['forwardedSignal'] !== null) {
        return runNodeGetSignalExitCode($result['forwardedSignal']);
    }

    return $result['exitCode'] ?? 1;
}

function runNodeSyncRuntimeArtifacts(array $deps): bool
{
    try {
        if (!function_exists('runRuntimePostBuild')) {
            throw new RuntimeException('Runtime post-build function is unavailable');
        }
        runRuntimePostBuild(['cwd' => $deps['cwd']]);
    } catch (Throwable $error) {
        runNodeLogRunner(
            'Failed to write runtime build artifacts: ' . ($error->getMessage() ?: 'unknown error'),
            $deps
        );
        return false;
    }

    return true;
}

function runNodeWriteBuildStamp(array $deps): void
{
    try {
        if (!function_exists('writeBuildStamp')) {
            throw new RuntimeException('Build stamp function is unavailable');
        }
        writeBuildStamp([
            'cwd' => $deps['cwd'],
            'fs' => $deps['fs'] ?? null,
            'spawnSync' => $deps['spawnSync'] ?? null,
        ]);
    } catch (Throwable $error) {
        runNodeLogRunner(
            'Failed to write build stamp: ' . ($error->getMessage() ?: 'unknown error'),
            $deps
        );
    }
}

function runNodeMain(array $params = []): int
{
    global $runNodeSourceRoots, $runNodeConfigFiles, $compilerArgs;

    $cwd = $params['cwd'] ?? getcwd();
    $env = isset($params['env'])
        ? $params['env']
        : array_merge(getenv() ?: [], $_ENV);

    $execPath = $params['execPath'] ?? ($env['NODE_BINARY'] ?? 'node');
    $args = $params['args'] ?? array_slice($_SERVER['argv'] ?? [], 1);

    $deps = [
        'spawnSync' => $params['spawnSync'] ?? null,
        'fs' => $params['fs'] ?? null,
        'stderr' => $params['stderr'] ?? STDERR,
        'execPath' => $execPath,
        'cwd' => $cwd,
        'args' => $args,
        'env' => $env,
    ];

    $deps['distRoot'] = runNodeJoinPath($cwd, 'dist');
    $deps['distEntry'] = runNodeJoinPath($deps['distRoot'], 'entry.js');
    $deps['buildStampPath'] = runNodeJoinPath($deps['distRoot'], '.buildstamp');
    $deps['sourceRoots'] = array_map(
        fn(string $sourceRoot): array => [
            'name' => $sourceRoot,
            'path' => runNodeJoinPath($cwd, $sourceRoot),
        ],
        $runNodeSourceRoots
    );
    $deps['configFiles'] = array_map(
        fn(string $filePath): string => runNodeJoinPath($cwd, $filePath),
        $runNodeConfigFiles
    );

    $buildRequirement = resolveBuildRequirement($deps);
    if (!$buildRequirement['shouldBuild']) {
        if (($env['OPENCLAW_WATCH_MODE'] ?? null) !== '1'
            && !runNodeSyncRuntimeArtifacts($deps)
        ) {
            return 1;
        }

        return runNodeRunOpenClaw($deps);
    }

    runNodeLogRunner(
        'Building TypeScript (dist is stale: ' . $buildRequirement['reason']
            . ' - ' . runNodeFormatBuildReason($buildRequirement['reason']) . ').',
        $deps
    );

    $buildResult = runNodeWaitForProcess($execPath, $compilerArgs, $deps);
    if ($buildResult['exitSignal'] !== null) {
        return runNodeGetSignalExitCode($buildResult['exitSignal']);
    }
    if ($buildResult['forwardedSignal'] !== null) {
        return runNodeGetSignalExitCode($buildResult['forwardedSignal']);
    }
    if ($buildResult['exitCode'] !== 0 && $buildResult['exitCode'] !== null) {
        return $buildResult['exitCode'];
    }
    if (!runNodeSyncRuntimeArtifacts($deps)) {
        return 1;
    }

    runNodeWriteBuildStamp($deps);

    return runNodeRunOpenClaw($deps);
}

if (isset($_SERVER['SCRIPT_FILENAME'])
    && realpath($_SERVER['SCRIPT_FILENAME']) === realpath(__FILE__)
) {
    try {
        exit(runNodeMain());
    } catch (Throwable $error) {
        fwrite(STDERR, (string) $error . "\n");
        exit(1);
    }
}
