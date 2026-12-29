<?php
// abstraction-provenance: {"artifact_sha256": "eab9fa3d52b143efd0884d505e8e7f41f1d40f7292cf5519eca8ccc31531c4f5", "source_sha256": "fd0e09df4d2dcc4aafd9784f264f0b9e5a046c02335886978c614026a9f3648c", "target_language": "php"}
// runtime-postbuild.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/runtime-postbuild.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
require_once __DIR__ . '/copy-bundled-plugin-metadata.php';
require_once __DIR__ . '/copy-plugin-sdk-root-alias.php';
require_once __DIR__ . '/runtime-postbuild-shared.php';
require_once __DIR__ . '/stage-bundled-plugin-runtime-deps.php';
require_once __DIR__ . '/stage-bundled-plugin-runtime.php';
require_once __DIR__ . '/write-official-channel-catalog.php';

if (!defined('RUNTIME_POSTBUILD_ROOT')) {
    define('RUNTIME_POSTBUILD_ROOT', dirname(__DIR__));
}

const STATIC_EXTENSION_ASSETS = [
    // acpx MCP proxy — co-deployed alongside the acpx index bundle so that
    // `path.resolve(dirname(import.meta.url), "mcp-proxy.mjs")` resolves correctly
    // at runtime from the built ACPX extension directory.
    [
        'src' => 'extensions/acpx/src/runtime-internals/mcp-proxy.mjs',
        'dest' => 'dist/extensions/acpx/mcp-proxy.mjs',
    ],
    // diffs viewer runtime bundle — co-deployed inside the plugin package so the
    // built bundle can resolve `./assets/viewer-runtime.js` from dist.
    [
        'src' => 'extensions/diffs/assets/viewer-runtime.js',
        'dest' => 'dist/extensions/diffs/assets/viewer-runtime.js',
    ],
];

function runtimePostBuildGetParam($params, string $key, $default)
{
    if (is_array($params) && array_key_exists($key, $params)) {
        return $params[$key] ?? $default;
    }

    if (is_object($params) && property_exists($params, $key)) {
        return $params->{$key} ?? $default;
    }

    return $default;
}

function runtimePostBuildJoinPath(string ...$parts): string
{
    if ($parts === []) {
        return '';
    }

    $path = array_shift($parts);
    foreach ($parts as $part) {
        $path = rtrim($path, '/\\') . DIRECTORY_SEPARATOR . ltrim($part, '/\\');
    }

    return $path;
}

function listStaticExtensionAssetOutputs($params = []): array
{
    $assets = runtimePostBuildGetParam($params, 'assets', STATIC_EXTENSION_ASSETS);
    $outputs = [];

    foreach ($assets as $asset) {
        $dest = is_array($asset) ? ($asset['dest'] ?? '') : ($asset->dest ?? '');
        $outputs[] = str_replace('\\', '/', $dest);
    }

    sort($outputs, SORT_STRING);
    return $outputs;
}

function copyStaticExtensionAssets($params = []): void
{
    $rootDir = runtimePostBuildGetParam($params, 'rootDir', RUNTIME_POSTBUILD_ROOT);
    $assets = runtimePostBuildGetParam($params, 'assets', STATIC_EXTENSION_ASSETS);
    $fsImpl = runtimePostBuildGetParam($params, 'fs', null);
    $warn = runtimePostBuildGetParam($params, 'warn', null);

    foreach ($assets as $asset) {
        $src = is_array($asset) ? ($asset['src'] ?? '') : ($asset->src ?? '');
        $dest = is_array($asset) ? ($asset['dest'] ?? '') : ($asset->dest ?? '');
        $srcPath = runtimePostBuildJoinPath($rootDir, $src);
        $destPath = runtimePostBuildJoinPath($rootDir, $dest);

        if (is_object($fsImpl) && method_exists($fsImpl, 'existsSync')) {
            $exists = $fsImpl->existsSync($srcPath);
        } else {
            $exists = file_exists($srcPath);
        }

        if ($exists) {
            $destDir = dirname($destPath);

            if (is_object($fsImpl) && method_exists($fsImpl, 'mkdirSync')) {
                $fsImpl->mkdirSync($destDir, ['recursive' => true]);
            } elseif (!is_dir($destDir) && !mkdir($destDir, 0777, true) && !is_dir($destDir)) {
                throw new RuntimeException("Unable to create directory: {$destDir}");
            }

            if (is_object($fsImpl) && method_exists($fsImpl, 'copyFileSync')) {
                $fsImpl->copyFileSync($srcPath, $destPath);
            } elseif (!copy($srcPath, $destPath)) {
                throw new RuntimeException("Unable to copy {$srcPath} to {$destPath}");
            }
        } else {
            $message = "[runtime-postbuild] static asset not found, skipping: {$src}";
            if (is_callable($warn)) {
                $warn($message);
            } else {
                fwrite(STDERR, $message . PHP_EOL);
            }
        }
    }
}

function writeStableRootRuntimeAliases($params = []): void
{
    $rootDir = runtimePostBuildGetParam($params, 'rootDir', RUNTIME_POSTBUILD_ROOT);
    $distDir = runtimePostBuildJoinPath($rootDir, 'dist');
    $fsImpl = runtimePostBuildGetParam($params, 'fs', null);
    $entries = [];

    try {
        if (is_object($fsImpl) && method_exists($fsImpl, 'readdirSync')) {
            $entries = $fsImpl->readdirSync($distDir, ['withFileTypes' => true]);
        } else {
            $names = @scandir($distDir);
            if ($names === false) {
                return;
            }

            foreach ($names as $name) {
                if ($name === '.' || $name === '..') {
                    continue;
                }

                $entries[] = (object) [
                    'name' => $name,
                    'isFile' => is_file(runtimePostBuildJoinPath($distDir, $name)),
                ];
            }
        }
    } catch (Throwable $error) {
        return;
    }

    foreach ($entries as $entry) {
        if (is_object($entry) && method_exists($entry, 'isFile')) {
            $isFile = $entry->isFile();
            $name = $entry->name ?? '';
        } elseif (is_array($entry)) {
            $isFile = $entry['isFile'] ?? false;
            if (is_callable($isFile)) {
                $isFile = $isFile();
            }
            $name = $entry['name'] ?? '';
        } else {
            $isFile = $entry->isFile ?? false;
            if (is_callable($isFile)) {
                $isFile = $isFile();
            }
            $name = $entry->name ?? '';
        }

        if (!$isFile) {
            continue;
        }

        if (!preg_match('/^(?<base>.+\.(?:runtime|contract))-[A-Za-z0-9_-]+\.js$/u', $name, $match)) {
            continue;
        }

        $aliasPath = runtimePostBuildJoinPath($distDir, $match['base'] . '.js');
        writeTextFileIfChanged($aliasPath, 'export * from "./' . $name . '";' . "\n");
    }
}

function runRuntimePostBuild($params = []): void
{
    copyPluginSdkRootAlias($params);
    copyBundledPluginMetadata($params);
    writeOfficialChannelCatalog($params);
    stageBundledPluginRuntimeDeps($params);
    stageBundledPluginRuntime($params);
    writeStableRootRuntimeAliases($params);
    copyStaticExtensionAssets($params);
}

$runtimePostBuildScript = $_SERVER['SCRIPT_FILENAME'] ?? '';
if ($runtimePostBuildScript !== '' && realpath($runtimePostBuildScript) === realpath(__FILE__)) {
    runRuntimePostBuild();
}
