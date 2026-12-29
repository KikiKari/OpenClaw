<?php
// abstraction-provenance: {"artifact_sha256": "60641cb75dc782e9c2a2cca536d55589eb78d17b3e7601b9c88cb08cdb7a74c5", "source_sha256": "e4304c45c5c8b4c5ceb10fa7e3d1ea05a085e5eece7a9787d7e51f3c2bb98c74", "target_language": "php"}
// postinstall-bundled-plugins.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/postinstall-bundled-plugins.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// Runs after install to restore bundled extension runtime deps.
// Installed builds can lazy-load bundled plugin code through root dist chunks,
// so runtime dependencies declared in dist/extensions/*/package.json must also
// resolve from the package root node_modules. Source checkouts resolve bundled
// plugin deps from the workspace root, so stale plugin-local node_modules must
// not linger under extensions/* and shadow the root graph.

use function dirname;
use function explode;
use function file_exists;
use function file_get_contents;
use function implode;
use function is_dir;
use function is_link;
use function json_decode;
use function mkdir;
use function realpath;
use function rmdir;
use function scandir;
use function str_replace;
use function strpos;
use function strrpos;
use function substr;
use function trim;
use function unlink;

const BUNDLED_PLUGIN_INSTALL_TARGETS = [];

function readJson(string $filePath): array
{
    return json_decode(file_get_contents($filePath), true);
}

function dependencySentinelPath(string $depName): string
{
    return 'node_modules/' . str_replace('/', DIRECTORY_SEPARATOR, $depName) . '/package.json';
}

function collectRuntimeDeps(array $packageJson): array
{
    return $packageJson['dependencies'] ?? [] + ($packageJson['optionalDependencies'] ?? []);
}

function discoverBundledPluginRuntimeDeps(array $params = []): array
{
    $extensionsDir = $params['extensionsDir'] ?? __DIR__ . DIRECTORY_SEPARATOR . '..' . DIRECTORY_SEPARATOR . 'dist' . DIRECTORY_SEPARATOR . 'extensions';
    $pathExists = $params['existsSync'] ?? 'file_exists';
    $readDir = $params['readdirSync'] ?? 'scandir';
    $readJsonFile = $params['readJson'] ?? 'readJson';
    $deps = [];

    foreach (BUNDLED_PLUGIN_INSTALL_TARGETS as $target) {
        $deps[$target['name']] = [
            'name' => $target['name'],
            'version' => $target['version'],
            'sentinelPath' => dependencySentinelPath($target['name']),
            'pluginIds' => $target['pluginIds'] ?? [],
        ];
    }

    if (!$pathExists($extensionsDir)) {
        usort($deps, fn($a, $b) => strcmp($a['name'], $b['name']));
        return array_values($deps);
    }

    $entries = $readDir($extensionsDir, $readDir === 'scandir' ? SCANDIR_SORT_NONE : []);
    foreach ($entries as $entry) {
        $fullPath = $extensionsDir . DIRECTORY_SEPARATOR . $entry;
        if (!is_dir($fullPath) || is_link($fullPath)) {
            continue;
        }

        $pluginId = $entry;
        $packageJsonPath = $fullPath . DIRECTORY_SEPARATOR . 'package.json';
        if (!$pathExists($packageJsonPath)) {
            continue;
        }

        try {
            $packageJson = $readJsonFile($packageJsonPath);
            foreach (collectRuntimeDeps($packageJson) as $name => $version) {
                if (isset($deps[$name])) {
                    if ($deps[$name]['version'] !== $version) {
                        continue;
                    }
                    if (!in_array($pluginId, $deps[$name]['pluginIds'], true)) {
                        $deps[$name]['pluginIds'][] = $pluginId;
                    }
                    continue;
                }

                $deps[$name] = [
                    'name' => $name,
                    'version' => $version,
                    'sentinelPath' => dependencySentinelPath($name),
                    'pluginIds' => [$pluginId],
                ];
            }
        } catch (Throwable $e) {
            // Ignore malformed plugin manifests; runtime will surface those separately.
        }
    }

    // Sort pluginIds and deps by name
    foreach ($deps as &$dep) {
        sort($dep['pluginIds']);
    }
    unset($dep);

    uksort($deps, 'strcmp');
    return array_values($deps);
}

function createNestedNpmInstallEnv(array $env = []): array
{
    $nextEnv = $env;
    unset($nextEnv['npm_config_global'], $nextEnv['npm_config_location'], $nextEnv['npm_config_prefix']);
    return $nextEnv;
}

function isSourceCheckoutRoot(array $params): bool
{
    $packageRoot = $params['packageRoot'] ?? dirname(__DIR__);
    $pathExists = $params['existsSync'] ?? 'file_exists';

    return $pathExists($packageRoot . DIRECTORY_SEPARATOR . '.git') &&
           $pathExists($packageRoot . DIRECTORY_SEPARATOR . 'src') &&
           $pathExists($packageRoot . DIRECTORY_SEPARATOR . 'extensions');
}

function pruneBundledPluginSourceNodeModules(array $params = []): void
{
    $extensionsDir = $params['extensionsDir'] ?? dirname(__DIR__) . DIRECTORY_SEPARATOR . 'extensions';
    $pathExists = $params['existsSync'] ?? 'file_exists';
    $readDir = $params['readdirSync'] ?? 'scandir';
    $removePath = $params['rmSync'] ?? function (string $path): void {
        if (is_link($path)) {
            unlink($path);
        } elseif (is_dir($path)) {
            $files = scandir($path);
            foreach ($files as $file) {
                if ($file === '.' || $file === '..') {
                    continue;
                }
                $fullPath = $path . DIRECTORY_SEPARATOR . $file;
                if (is_dir($fullPath) && !is_link($fullPath)) {
                    pruneBundledPluginSourceNodeModules([
                        'extensionsDir' => $fullPath,
                        'existsSync' => $pathExists,
                        'readdirSync' => $readDir,
                        'rmSync' => $removePath,
                    ]);
                } else {
                    unlink($fullPath);
                }
            }
            rmdir($path);
        } else {
            unlink($path);
        }
    };

    if (!$pathExists($extensionsDir)) {
        return;
    }

    $entries = $readDir($extensionsDir, SCANDIR_SORT_NONE);
    foreach ($entries as $entry) {
        $pluginDir = $extensionsDir . DIRECTORY_SEPARATOR . $entry;
        if (!is_dir($pluginDir) || is_link($pluginDir)) {
            continue;
        }

        if (!$pathExists($pluginDir . DIRECTORY_SEPARATOR . 'package.json')) {
            continue;
        }

        $nodeModulesPath = $pluginDir . DIRECTORY_SEPARATOR . 'node_modules';
        if ($pathExists($nodeModulesPath)) {
            $removePath($nodeModulesPath);
        }
    }
}

function shouldRunBundledPluginPostinstall(array $params): bool
{
    $env = $params['env'] ?? $_SERVER;
    $disableEnv = 'OPENCLAW_DISABLE_BUNDLED_PLUGIN_POSTINSTALL';
    if (isset($env[$disableEnv]) && trim($env[$disableEnv]) !== '') {
        return false;
    }

    $pathExists = $params['existsSync'] ?? 'file_exists';
    $extensionsDir = $params['extensionsDir'] ?? dirname(__DIR__) . DIRECTORY_SEPARATOR . 'dist' . DIRECTORY_SEPARATOR . 'extensions';
    if (!$pathExists($extensionsDir)) {
        return false;
    }

    return true;
}

function runBundledPluginPostinstall(array $params = []): void
{
    $env = $params['env'] ?? $_SERVER;
    $extensionsDir = $params['extensionsDir'] ?? dirname(__DIR__) . DIRECTORY_SEPARATOR . 'dist' . DIRECTORY_SEPARATOR . 'extensions';
    $packageRoot = $params['packageRoot'] ?? dirname(__DIR__);
    $spawn = $params['spawnSync'] ?? null;
    $pathExists = $params['existsSync'] ?? 'file_exists';
    $log = $params['log'] ?? new class {
        public function log(string $message): void { echo $message . PHP_EOL; }
        public function warn(string $message): void { fwrite(STDERR, $message . PHP_EOL); }
    };

    $disableEnv = 'OPENCLAW_DISABLE_BUNDLED_PLUGIN_POSTINSTALL';
    if (isset($env[$disableEnv]) && trim($env[$disableEnv]) !== '') {
        return;
    }

    if (isSourceCheckoutRoot(['packageRoot' => $packageRoot, 'existsSync' => $pathExists])) {
        try {
            pruneBundledPluginSourceNodeModules([
                'extensionsDir' => $packageRoot . DIRECTORY_SEPARATOR . 'extensions',
                'existsSync' => $pathExists,
                'readdirSync' => $params['readdirSync'] ?? 'scandir',
                'rmSync' => $params['rmSync'] ?? null,
            ]);
        } catch (Throwable $e) {
            $log->warn("[postinstall] could not prune bundled plugin source node_modules: " . $e->getMessage());
        }
        return;
    }

    if (!shouldRunBundledPluginPostinstall([
        'env' => $env,
        'extensionsDir' => $extensionsDir,
        'packageRoot' => $packageRoot,
        'existsSync' => $pathExists,
    ])) {
        return;
    }

    $runtimeDeps = $params['runtimeDeps'] ?? discoverBundledPluginRuntimeDeps([
        'extensionsDir' => $extensionsDir,
        'existsSync' => $pathExists,
    ]);

    $missingSpecs = [];
    foreach ($runtimeDeps as $dep) {
        $sentinelPath = $packageRoot . DIRECTORY_SEPARATOR . $dep['sentinelPath'];
        if (!$pathExists($sentinelPath)) {
            $missingSpecs[] = $dep['name'] . '@' . $dep['version'];
        }
    }

    if (empty($missingSpecs)) {
        return;
    }

    try {
        $nestedEnv = createNestedNpmInstallEnv($env);
        $npmRunner = $params['npmRunner'] ?? resolveNpmRunner([
            'env' => $nestedEnv,
            'execPath' => $params['execPath'] ?? PHP_BINARY,
            'existsSync' => $pathExists,
            'platform' => $params['platform'] ?? PHP_OS_FAMILY,
            'comSpec' => $params['comSpec'] ?? null,
            'npmArgs' => array_merge(['install', '--omit=dev', '--no-save', '--package-lock=false'], $missingSpecs),
        ]);

        $command = $npmRunner['command'];
        $args = $npmRunner['args'];
        $env = $npmRunner['env'] ?? $nestedEnv;

        $cmd = $command . ' ' . implode(' ', array_map('escapeshellarg', $args));
        $descriptorSpec = [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ];

        $process = proc_open($cmd, $descriptorSpec, $pipes, $packageRoot, $env);
        if (!is_resource($process)) {
            throw new RuntimeException('Failed to spawn npm process');
        }

        fclose($pipes[0]);

        $stdout = stream_get_contents($pipes[1]);
        fclose($pipes[1]);

        $stderr = stream_get_contents($pipes[2]);
        fclose($pipes[2]);

        $exitCode = proc_close($process);

        if ($exitCode !== 0) {
            $output = trim(implode("\n", array_filter([$stderr, $stdout])));
            throw new RuntimeException($output ?: 'npm install failed');
        }

        $log->log("[postinstall] installed bundled plugin deps: " . implode(', ', $missingSpecs));
    } catch (Throwable $e) {
        $log->warn("[postinstall] could not install bundled plugin deps: " . $e->getMessage());
    }
}

// Simulate resolveNpmRunner
function resolveNpmRunner(array $params): array
{
    $env = $params['env'] ?? $_SERVER;
    $execPath = $params['execPath'] ?? PHP_BINARY;
    $platform = $params['platform'] ?? PHP_OS_FAMILY;
    $comSpec = $params['comSpec'] ?? null;
    $npmArgs = $params['npmArgs'] ?? [];

    $command = 'npm';
    $args = $npmArgs;
    $shell = false;
    $windowsVerbatimArguments = false;

    if ($platform === 'Windows') {
        $shell = true;
        $command = $comSpec ?? 'cmd.exe';
        $args = ['/d', '/s', '/c', '"' . implode(' ', $args) . '"'];
        $windowsVerbatimArguments = true;
    }

    return [
        'command' => $command,
        'args' => $args,
        'env' => $env,
        'shell' => $shell,
        'windowsVerbatimArguments' => $windowsVerbatimArguments,
    ];
}

// Main execution
if (php_sapi_name() === 'cli' && isset($argv[0]) && realpath($argv[0]) === realpath(__FILE__)) {
    runBundledPluginPostinstall();
}
