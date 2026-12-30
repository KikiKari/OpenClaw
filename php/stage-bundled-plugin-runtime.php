<?php
// abstraction-provenance: {"artifact_sha256": "e3442de5ff9c11faef7121f037718372f6d4f8c38aa4a9162c9de310311931fc", "source_sha256": "dc65d4759ce1efe8d0c6f037b64d65c1aa1f73b83a3cd928ceebdaf24ed53da6", "target_language": "php"}
// stage-bundled-plugin-runtime.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/stage-bundled-plugin-runtime.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
function runtimeIsWindows()
{
    return DIRECTORY_SEPARATOR === '\\';
}

function runtimePathJoin($base, $name)
{
    return rtrim($base, '/\\') . DIRECTORY_SEPARATOR . $name;
}

function runtimeNormalizeAbsolutePath($path)
{
    $path = str_replace('\\', '/', $path);

    if (preg_match('/^[A-Za-z]:\//', $path)) {
        $prefix = substr($path, 0, 2);
        $rest = substr($path, 3);
    } elseif (isset($path[0]) && $path[0] === '/') {
        $prefix = '';
        $rest = substr($path, 1);
    } else {
        $prefix = '';
        $rest = getcwd() . '/' . $path;
        $rest = ltrim(str_replace('\\', '/', $rest), '/');
        if (preg_match('/^[A-Za-z]:\//', $rest)) {
            $prefix = substr($rest, 0, 2);
            $rest = substr($rest, 3);
        }
    }

    $parts = [];
    foreach (explode('/', $rest) as $part) {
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

    $normalized = ($prefix !== '' ? $prefix . '/' : '/') . implode('/', $parts);
    return str_replace('/', DIRECTORY_SEPARATOR, $normalized);
}

function runtimeRelativeSymlinkTarget($sourcePath, $targetPath)
{
    $source = runtimeNormalizeAbsolutePath($sourcePath);
    $targetDirectory = runtimeNormalizeAbsolutePath(dirname($targetPath));
    $sourceParts = explode(DIRECTORY_SEPARATOR, rtrim($source, DIRECTORY_SEPARATOR));
    $targetParts = explode(DIRECTORY_SEPARATOR, rtrim($targetDirectory, DIRECTORY_SEPARATOR));

    if (runtimeIsWindows()) {
        if (isset($sourceParts[0], $targetParts[0]) && strcasecmp($sourceParts[0], $targetParts[0]) !== 0) {
            return $source;
        }
    }

    $common = 0;
    $limit = min(count($sourceParts), count($targetParts));
    while ($common < $limit) {
        $matches = runtimeIsWindows()
            ? strcasecmp($sourceParts[$common], $targetParts[$common]) === 0
            : $sourceParts[$common] === $targetParts[$common];
        if (!$matches) {
            break;
        }
        $common++;
    }

    $relativeParts = array_fill(0, count($targetParts) - $common, '..');
    $relativeParts = array_merge($relativeParts, array_slice($sourceParts, $common));
    $relative = implode(DIRECTORY_SEPARATOR, $relativeParts);

    return $relative !== '' ? $relative : '.';
}

function removePathIfExists($path)
{
    if (is_link($path) || is_file($path)) {
        if (!@unlink($path)) {
            throw new RuntimeException("Unable to remove path: " . $path);
        }
        return;
    }

    if (!is_dir($path)) {
        return;
    }

    $handle = @opendir($path);
    if ($handle === false) {
        throw new RuntimeException("Unable to open directory: " . $path);
    }

    try {
        while (($name = readdir($handle)) !== false) {
            if ($name === '.' || $name === '..') {
                continue;
            }
            removePathIfExists(runtimePathJoin($path, $name));
        }
    } finally {
        closedir($handle);
    }

    if (!@rmdir($path)) {
        throw new RuntimeException("Unable to remove directory: " . $path);
    }
}

function runtimeEnsureDirectory($path)
{
    if (is_dir($path)) {
        return;
    }
    if (!@mkdir($path, 0777, true) && !is_dir($path)) {
        throw new RuntimeException("Unable to create directory: " . $path);
    }
}

function runtimeCopyDereferenced($sourcePath, $targetPath)
{
    $stat = @stat($sourcePath);
    if ($stat === false) {
        throw new RuntimeException("Unable to stat path: " . $sourcePath);
    }

    runtimeEnsureDirectory(dirname($targetPath));

    if (($stat['mode'] & 0170000) === 0040000) {
        runtimeEnsureDirectory($targetPath);
        $handle = @opendir($sourcePath);
        if ($handle === false) {
            throw new RuntimeException("Unable to open directory: " . $sourcePath);
        }

        try {
            while (($name = readdir($handle)) !== false) {
                if ($name === '.' || $name === '..') {
                    continue;
                }
                runtimeCopyDereferenced(
                    runtimePathJoin($sourcePath, $name),
                    runtimePathJoin($targetPath, $name)
                );
            }
        } finally {
            closedir($handle);
        }
        return;
    }

    if (!@copy($sourcePath, $targetPath)) {
        throw new RuntimeException("Unable to copy file: " . $sourcePath);
    }
}

function runtimeCopyPathFallback($sourcePath, $targetPath)
{
    removePathIfExists($targetPath);
    runtimeCopyDereferenced($sourcePath, $targetPath);
}

function runtimeSymlinkFailureIsAlreadyExists($message)
{
    return stripos($message, 'file exists') !== false
        || stripos($message, 'already exists') !== false
        || stripos($message, 'cannot create a file when that file already exists') !== false;
}

function runtimeShouldFallbackToCopy($message)
{
    if (!runtimeIsWindows()) {
        return false;
    }

    return stripos($message, 'EPERM') !== false
        || stripos($message, 'EINVAL') !== false
        || stripos($message, 'UNKNOWN') !== false
        || stripos($message, 'operation not permitted') !== false
        || stripos($message, 'invalid argument') !== false
        || stripos($message, 'access is denied') !== false
        || stripos($message, 'privilege') !== false;
}

function runtimeTrySymlink($targetValue, $targetPath, $type)
{
    $result = @symlink($targetValue, $targetPath);
    if ($result) {
        return [true, ''];
    }

    $error = error_get_last();
    return [false, $error['message'] ?? 'Unable to create symbolic link'];
}

function ensureSymlink($targetValue, $targetPath, $type, $fallbackSourcePath = null)
{
    [$created, $message] = runtimeTrySymlink($targetValue, $targetPath, $type);
    if ($created) {
        return;
    }

    if (runtimeSymlinkFailureIsAlreadyExists($message)) {
        try {
            if (is_link($targetPath) && readlink($targetPath) === $targetValue) {
                return;
            }
        } catch (Throwable $ignored) {
            // Fall through and recreate the target when inspection fails.
        }
    } elseif ($fallbackSourcePath !== null && runtimeShouldFallbackToCopy($message)) {
        runtimeCopyPathFallback($fallbackSourcePath, $targetPath);
        return;
    } else {
        throw new RuntimeException($message);
    }

    removePathIfExists($targetPath);

    [$created, $message] = runtimeTrySymlink($targetValue, $targetPath, $type);
    if ($created) {
        return;
    }

    if ($fallbackSourcePath !== null && runtimeShouldFallbackToCopy($message)) {
        runtimeCopyPathFallback($fallbackSourcePath, $targetPath);
        return;
    }

    throw new RuntimeException($message);
}

function symlinkPath($sourcePath, $targetPath, $type)
{
    ensureSymlink(runtimeRelativeSymlinkTarget($sourcePath, $targetPath), $targetPath, $type, $sourcePath);
}

function shouldWrapRuntimeJsFile($sourcePath)
{
    $basename = basename($sourcePath);
    $dot = strrpos($basename, '.');
    if ($dot === false || $dot === 0) {
        return false;
    }
    return substr($basename, $dot) === '.js';
}

function shouldCopyRuntimeFile($sourcePath)
{
    $relativePath = str_replace('\\', '/', $sourcePath);

    foreach ([
        '/package.json',
        '/openclaw.plugin.json',
        '/.codex-plugin/plugin.json',
        '/.claude-plugin/plugin.json',
        '/.cursor-plugin/plugin.json',
        '/SKILL.md',
    ] as $suffix) {
        if (substr($relativePath, -strlen($suffix)) === $suffix) {
            return true;
        }
    }

    return false;
}

function writeRuntimeModuleWrapper($sourcePath, $targetPath)
{
    $specifier = str_replace('\\', '/', runtimeRelativeSymlinkTarget($sourcePath, $targetPath));
    $normalizedSpecifier = isset($specifier[0]) && $specifier[0] === '.'
        ? $specifier
        : './' . $specifier;

    $encodedSpecifier = json_encode($normalizedSpecifier, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    if ($encodedSpecifier === false) {
        throw new RuntimeException("Unable to encode module specifier");
    }

    $contents = "export * from " . $encodedSpecifier . ";\n"
        . "import * as module from " . $encodedSpecifier . ";\n"
        . "export default module.default;\n\n";

    if (@file_put_contents($targetPath, $contents) === false) {
        throw new RuntimeException("Unable to write runtime module wrapper: " . $targetPath);
    }
}

function stagePluginRuntimeOverlay($sourceDir, $targetDir)
{
    runtimeEnsureDirectory($targetDir);

    $handle = @opendir($sourceDir);
    if ($handle === false) {
        throw new RuntimeException("Unable to open directory: " . $sourceDir);
    }

    try {
        while (($name = readdir($handle)) !== false) {
            if ($name === '.' || $name === '..' || $name === 'node_modules') {
                continue;
            }

            $sourcePath = runtimePathJoin($sourceDir, $name);
            $targetPath = runtimePathJoin($targetDir, $name);
            $stat = @lstat($sourcePath);

            if ($stat === false) {
                throw new RuntimeException("Unable to inspect path: " . $sourcePath);
            }

            $mode = $stat['mode'] & 0170000;

            if ($mode === 0040000) {
                stagePluginRuntimeOverlay($sourcePath, $targetPath);
                continue;
            }

            if ($mode === 0120000) {
                $linkTarget = @readlink($sourcePath);
                if ($linkTarget === false) {
                    throw new RuntimeException("Unable to read symbolic link: " . $sourcePath);
                }
                ensureSymlink($linkTarget, $targetPath, null, $sourcePath);
                continue;
            }

            if ($mode !== 0100000) {
                continue;
            }

            if (shouldWrapRuntimeJsFile($sourcePath)) {
                writeRuntimeModuleWrapper($sourcePath, $targetPath);
                continue;
            }

            if (shouldCopyRuntimeFile($sourcePath)) {
                if (!@copy($sourcePath, $targetPath)) {
                    throw new RuntimeException("Unable to copy file: " . $sourcePath);
                }
                continue;
            }

            symlinkPath($sourcePath, $targetPath, runtimeIsWindows() ? 'junction' : 'dir');
        }
    } finally {
        closedir($handle);
    }
}

function linkPluginNodeModules($params)
{
    $runtimeNodeModulesDir = runtimePathJoin($params['runtimePluginDir'], 'node_modules');
    removePathIfExists($runtimeNodeModulesDir);

    if (!file_exists($params['sourcePluginNodeModulesDir']) && !is_link($params['sourcePluginNodeModulesDir'])) {
        return;
    }

    ensureSymlink(
        $params['sourcePluginNodeModulesDir'],
        $runtimeNodeModulesDir,
        runtimeIsWindows() ? 'junction' : 'dir',
        $params['sourcePluginNodeModulesDir']
    );
}

function stageBundledPluginRuntime($params = [])
{
    if (is_object($params)) {
        $params = get_object_vars($params);
    }

    $cwd = $params['cwd'] ?? $params['repoRoot'] ?? getcwd();
    $distRoot = runtimePathJoin($cwd, 'dist');
    $runtimeRoot = runtimePathJoin($cwd, 'dist-runtime');
    $distExtensionsRoot = runtimePathJoin($distRoot, 'extensions');
    $runtimeExtensionsRoot = runtimePathJoin($runtimeRoot, 'extensions');

    if (!file_exists($distExtensionsRoot)) {
        removePathIfExists($runtimeRoot);
        return;
    }

    removePathIfExists($runtimeRoot);
    runtimeEnsureDirectory($runtimeExtensionsRoot);

    $handle = @opendir($distExtensionsRoot);
    if ($handle === false) {
        throw new RuntimeException("Unable to open directory: " . $distExtensionsRoot);
    }

    try {
        while (($name = readdir($handle)) !== false) {
            if ($name === '.' || $name === '..') {
                continue;
            }

            $distPluginDir = runtimePathJoin($distExtensionsRoot, $name);
            $stat = @lstat($distPluginDir);
            if ($stat === false || ($stat['mode'] & 0170000) !== 0040000) {
                continue;
            }

            $runtimePluginDir = runtimePathJoin($runtimeExtensionsRoot, $name);
            $distPluginNodeModulesDir = runtimePathJoin($distPluginDir, 'node_modules');

            stagePluginRuntimeOverlay($distPluginDir, $runtimePluginDir);
            linkPluginNodeModules([
                'runtimePluginDir' => $runtimePluginDir,
                'sourcePluginNodeModulesDir' => $distPluginNodeModulesDir,
            ]);
        }
    } finally {
        closedir($handle);
    }
}

if (isset($_SERVER['SCRIPT_FILENAME']) && realpath($_SERVER['SCRIPT_FILENAME']) === realpath(__FILE__)) {
    stageBundledPluginRuntime();
}
