<?php
// abstraction-provenance: {"artifact_sha256": "3ebb678ed6180847cd864aea4e8b05c79ab760aed2ce074830e480e73abf88e2", "source_sha256": "481f90055fd746cf4af45da5765d09d2a9289bac2b7aa0b2fecc8558803339d5", "target_language": "php"}
// stage-bundled-plugin-runtime-deps.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/stage-bundled-plugin-runtime-deps.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function readJson(string $filePath): mixed
{
    $contents = file_get_contents($filePath);
    if ($contents === false) {
        throw new RuntimeException("Unable to read JSON file: {$filePath}");
    }

    return json_decode($contents, false, 512, JSON_THROW_ON_ERROR);
}

function writeJson(string $filePath, mixed $value): void
{
    $contents = json_encode(
        $value,
        JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR
    );

    if (file_put_contents($filePath, $contents . "\n") === false) {
        throw new RuntimeException("Unable to write JSON file: {$filePath}");
    }
}

function removePathIfExists(string $targetPath): void
{
    if (!file_exists($targetPath) && !is_link($targetPath)) {
        return;
    }

    if (is_link($targetPath) || !is_dir($targetPath)) {
        if (!@unlink($targetPath)) {
            throw new RuntimeException("Unable to remove path: {$targetPath}");
        }
        return;
    }

    $entries = scandir($targetPath);
    if ($entries === false) {
        throw new RuntimeException("Unable to read directory: {$targetPath}");
    }

    foreach ($entries as $entry) {
        if ($entry !== "." && $entry !== "..") {
            removePathIfExists($targetPath . DIRECTORY_SEPARATOR . $entry);
        }
    }

    if (!@rmdir($targetPath)) {
        throw new RuntimeException("Unable to remove directory: {$targetPath}");
    }
}

function makeTempDir(string $parentDir, string $prefix): string
{
    $parentDir = rtrim($parentDir, DIRECTORY_SEPARATOR);
    for ($attempt = 0; $attempt < 100; $attempt++) {
        $path = $parentDir . DIRECTORY_SEPARATOR . $prefix . bin2hex(random_bytes(6));
        if (@mkdir($path, 0700)) {
            return $path;
        }
    }

    throw new RuntimeException("Unable to create temporary directory in {$parentDir}");
}

function sanitizeTempPrefixSegment(string $value): string
{
    $normalized = preg_replace('/[^A-Za-z0-9._-]+/', '-', $value);
    $normalized = preg_replace('/-+/', '-', $normalized ?? '');

    return $normalized !== '' ? $normalized : 'plugin';
}

function copyTree(string $sourcePath, string $targetPath): void
{
    if (is_link($sourcePath)) {
        $resolved = realpath($sourcePath);
        if ($resolved === false) {
            throw new RuntimeException("Unable to resolve symbolic link: {$sourcePath}");
        }
        $sourcePath = $resolved;
    }

    if (is_dir($sourcePath)) {
        if (!is_dir($targetPath) && !@mkdir($targetPath, 0777, true) && !is_dir($targetPath)) {
            throw new RuntimeException("Unable to create directory: {$targetPath}");
        }

        $entries = scandir($sourcePath);
        if ($entries === false) {
            throw new RuntimeException("Unable to read directory: {$sourcePath}");
        }

        foreach ($entries as $entry) {
            if ($entry !== "." && $entry !== "..") {
                copyTree(
                    $sourcePath . DIRECTORY_SEPARATOR . $entry,
                    $targetPath . DIRECTORY_SEPARATOR . $entry
                );
            }
        }
        return;
    }

    $parent = dirname($targetPath);
    if (!is_dir($parent) && !@mkdir($parent, 0777, true) && !is_dir($parent)) {
        throw new RuntimeException("Unable to create directory: {$parent}");
    }

    if (!@copy($sourcePath, $targetPath)) {
        throw new RuntimeException("Unable to copy {$sourcePath} to {$targetPath}");
    }
}

function replaceDir(string $targetPath, string $sourcePath): void
{
    removePathIfExists($targetPath);

    if (@rename($sourcePath, $targetPath)) {
        return;
    }

    copyTree($sourcePath, $targetPath);
    removePathIfExists($sourcePath);
}

function dependencyNodeModulesPath(string $nodeModulesDir, string $depName): string
{
    $parts = explode('/', $depName);
    return $nodeModulesDir . DIRECTORY_SEPARATOR . implode(DIRECTORY_SEPARATOR, $parts);
}

function readInstalledDependencyVersion(string $nodeModulesDir, string $depName): ?string
{
    $packageJsonPath = dependencyNodeModulesPath($nodeModulesDir, $depName)
        . DIRECTORY_SEPARATOR . 'package.json';

    if (!file_exists($packageJsonPath)) {
        return null;
    }

    $packageJson = readJson($packageJsonPath);
    return isset($packageJson->version) && is_string($packageJson->version)
        ? $packageJson->version
        : null;
}

function parseSemverVersion(string $version): ?array
{
    $version = trim($version);
    if (!preg_match(
        '/^[v=]?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/',
        $version,
        $matches
    )) {
        return null;
    }

    $prerelease = [];
    if (isset($matches[4]) && $matches[4] !== '') {
        foreach (explode('.', $matches[4]) as $identifier) {
            if ($identifier === '' || (ctype_digit($identifier) && strlen($identifier) > 1 && $identifier[0] === '0')) {
                return null;
            }
            $prerelease[] = ctype_digit($identifier) ? (int)$identifier : $identifier;
        }
    }

    return [
        'major' => (int)$matches[1],
        'minor' => (int)$matches[2],
        'patch' => (int)$matches[3],
        'prerelease' => $prerelease,
    ];
}

function compareSemver(array $left, array $right): int
{
    foreach (['major', 'minor', 'patch'] as $part) {
        if ($left[$part] !== $right[$part]) {
            return $left[$part] <=> $right[$part];
        }
    }

    $a = $left['prerelease'];
    $b = $right['prerelease'];
    if ($a === [] && $b === []) {
        return 0;
    }
    if ($a === []) {
        return 1;
    }
    if ($b === []) {
        return -1;
    }

    $length = min(count($a), count($b));
    for ($i = 0; $i < $length; $i++) {
        if ($a[$i] === $b[$i]) {
            continue;
        }
        if (is_int($a[$i]) && is_int($b[$i])) {
            return $a[$i] <=> $b[$i];
        }
        if (is_int($a[$i])) {
            return -1;
        }
        if (is_int($b[$i])) {
            return 1;
        }
        return strcmp((string)$a[$i], (string)$b[$i]) <=> 0;
    }

    return count($a) <=> count($b);
}

function parsePartialVersion(string $version): ?array
{
    $version = preg_replace('/^[v=]/', '', trim($version));
    if ($version === null || $version === '') {
        return null;
    }

    if (!preg_match(
        '/^(x|X|\*|0|[1-9]\d*)(?:\.(x|X|\*|0|[1-9]\d*))?(?:\.(x|X|\*|0|[1-9]\d*))?(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/',
        $version,
        $matches
    )) {
        return null;
    }

    $parts = [];
    $wildcardIndex = 3;
    for ($i = 1; $i <= 3; $i++) {
        $part = $matches[$i] ?? '';
        if ($part === '' || in_array($part, ['x', 'X', '*'], true)) {
            $wildcardIndex = min($wildcardIndex, $i - 1);
            $parts[] = 0;
        } else {
            $parts[] = (int)$part;
        }
    }

    $prerelease = [];
    if (isset($matches[4]) && $matches[4] !== '') {
        foreach (explode('.', $matches[4]) as $identifier) {
            $prerelease[] = ctype_digit($identifier) ? (int)$identifier : $identifier;
        }
    }

    return [
        'major' => $parts[0],
        'minor' => $parts[1],
        'patch' => $parts[2],
        'prerelease' => $prerelease,
        'specified' => $wildcardIndex,
    ];
}

function semverComparatorMatches(array $version, string $operator, array $target): bool
{
    $comparison = compareSemver($version, $target);

    return match ($operator) {
        '>' => $comparison > 0,
        '>=' => $comparison >= 0,
        '<' => $comparison < 0,
        '<=' => $comparison <= 0,
        default => $comparison === 0,
    };
}

function semverTokenMatches(array $version, string $token): bool
{
    $token = trim($token);
    if ($token === '' || $token === '*' || strtolower($token) === 'x') {
        return true;
    }

    if (preg_match('/^(\^|~|>=|<=|>|<|=)?\s*(.+)$/', $token, $matches)) {
        $operator = $matches[1] ?? '';
        $versionText = trim($matches[2]);
    } else {
        return false;
    }

    $target = parsePartialVersion($versionText);
    if ($target === null) {
        return false;
    }

    $specified = $target['specified'];
    $targetVersion = [
        'major' => $target['major'],
        'minor' => $target['minor'],
        'patch' => $target['patch'],
        'prerelease' => $target['prerelease'],
    ];

    if ($operator === '^' || $operator === '~') {
        if ($specified < 0) {
            return true;
        }

        $lower = $targetVersion;
        if (compareSemver($version, $lower) < 0) {
            return false;
        }

        $upper = $targetVersion;
        $upper['prerelease'] = [];
        if ($operator === '~') {
            if ($specified <= 1) {
                $upper['major']++;
                $upper['minor'] = 0;
                $upper['patch'] = 0;
            } else {
                $upper['minor']++;
                $upper['patch'] = 0;
            }
        } elseif ($upper['major'] > 0) {
            $upper['major']++;
            $upper['minor'] = 0;
            $upper['patch'] = 0;
        } elseif ($upper['minor'] > 0) {
            $upper['minor']++;
            $upper['patch'] = 0;
        } else {
            $upper['patch']++;
        }

        return compareSemver($version, $upper) < 0;
    }

    if ($operator === '>=' || $operator === '<=' || $operator === '>' || $operator === '<') {
        if ($specified < 0) {
            return $operator === '>=' || $operator === '<=';
        }
        return semverComparatorMatches($version, $operator, $targetVersion);
    }

    if ($specified < 0) {
        return true;
    }

    if ($specified === 0) {
        return $version['major'] === $targetVersion['major'];
    }
    if ($specified === 1) {
        return $version['major'] === $targetVersion['major']
            && $version['minor'] === $targetVersion['minor'];
    }

    return compareSemver($version, $targetVersion) === 0;
}

function dependencyVersionSatisfied(string $spec, string $installedVersion): bool
{
    $version = parseSemverVersion($installedVersion);
    if ($version === null) {
        return false;
    }

    $spec = trim($spec);
    if ($spec === '') {
        return false;
    }

    foreach (preg_split('/\s*\|\|\s*/', $spec) ?: [] as $alternative) {
        $alternative = trim($alternative);
        if ($alternative === '') {
            continue;
        }

        if (preg_match('/^(\S+)\s+-\s+(\S+)$/', $alternative, $range)) {
            $matches = semverTokenMatches($version, '>=' . $range[1])
                && semverTokenMatches($version, '<=' . $range[2]);
        } else {
            $tokens = preg_split('/\s+/', str_replace(',', ' ', $alternative)) ?: [];
            $matches = true;
            foreach ($tokens as $token) {
                if ($token !== '' && !semverTokenMatches($version, $token)) {
                    $matches = false;
                    break;
                }
            }
        }

        if (!$matches) {
            continue;
        }

        if ($version['prerelease'] !== []) {
            $explicitPrerelease = false;
            foreach (preg_split('/\s*\|\|\s*/', $alternative) ?: [] as $token) {
                if (preg_match('/(?:^|[<>=~^ ])\d+\.\d+\.\d+-[0-9A-Za-z.-]+/', $token)) {
                    $explicitPrerelease = true;
                    break;
                }
            }
            if (!$explicitPrerelease) {
                continue;
            }
        }

        return true;
    }

    return false;
}

function collectInstalledRuntimeClosure(string $rootNodeModulesDir, array $dependencySpecs): ?array
{
    $packageCache = [];
    $closure = [];
    $seen = [];
    $queue = [];

    foreach ($dependencySpecs as $name => $spec) {
        $queue[] = [$name, $spec];
    }

    while ($queue !== []) {
        [$depName, $spec] = array_shift($queue);
        $installedVersion = readInstalledDependencyVersion($rootNodeModulesDir, (string)$depName);
        if ($installedVersion === null || !dependencyVersionSatisfied((string)$spec, $installedVersion)) {
            return null;
        }

        if (isset($seen[$depName])) {
            continue;
        }

        $packageJsonPath = dependencyNodeModulesPath($rootNodeModulesDir, (string)$depName)
            . DIRECTORY_SEPARATOR . 'package.json';
        $packageJson = $packageCache[$depName] ?? readJson($packageJsonPath);
        $packageCache[$depName] = $packageJson;
        $seen[$depName] = true;
        $closure[] = (string)$depName;

        foreach (['dependencies', 'optionalDependencies'] as $field) {
            $children = $packageJson->$field ?? null;
            if ($children instanceof stdClass) {
                foreach ($children as $childName => $childSpec) {
                    $queue[] = [$childName, $childSpec];
                }
            }
        }
    }

    return $closure;
}

function stagedRuntimeDepPruneRules(): array
{
    // Nur Typdeklarationen; die Laufzeitauflösung verwendet die Einstiegspunkte in lib/es.
    return [
        '@larksuiteoapi/node-sdk' => ['types'],
    ];
}

function pruneStagedInstalledDependencyCargo(string $nodeModulesDir, string $depName): void
{
    $rules = stagedRuntimeDepPruneRules();
    if (!isset($rules[$depName])) {
        return;
    }

    $depRoot = dependencyNodeModulesPath($nodeModulesDir, $depName);
    foreach ($rules[$depName] as $relativePath) {
        removePathIfExists($depRoot . DIRECTORY_SEPARATOR . $relativePath);
    }
}

function pruneStagedRuntimeDependencyCargo(string $nodeModulesDir): void
{
    foreach (array_keys(stagedRuntimeDepPruneRules()) as $depName) {
        pruneStagedInstalledDependencyCargo($nodeModulesDir, $depName);
    }
}

function listBundledPluginRuntimeDirs(string $repoRoot): array
{
    $extensionsRoot = $repoRoot . DIRECTORY_SEPARATOR . 'dist'
        . DIRECTORY_SEPARATOR . 'extensions';

    if (!is_dir($extensionsRoot)) {
        return [];
    }

    $result = [];
    $entries = scandir($extensionsRoot);
    if ($entries === false) {
        return [];
    }

    foreach ($entries as $entry) {
        if ($entry === '.' || $entry === '..') {
            continue;
        }

        $pluginDir = $extensionsRoot . DIRECTORY_SEPARATOR . $entry;
        if (is_dir($pluginDir) && file_exists($pluginDir . DIRECTORY_SEPARATOR . 'package.json')) {
            $result[] = $pluginDir;
        }
    }

    return $result;
}

function hasRuntimeDeps(mixed $packageJson): bool
{
    foreach (['dependencies', 'optionalDependencies'] as $field) {
        $dependencies = $packageJson->$field ?? null;
        if ($dependencies instanceof stdClass && count(get_object_vars($dependencies)) > 0) {
            return true;
        }
    }

    return false;
}

function shouldStageRuntimeDeps(mixed $packageJson): bool
{
    return isset($packageJson->openclaw->bundle->stageRuntimeDependencies)
        && $packageJson->openclaw->bundle->stageRuntimeDependencies === true;
}

function sanitizeBundledManifestForRuntimeInstall(string $pluginDir): mixed
{
    $manifestPath = $pluginDir . DIRECTORY_SEPARATOR . 'package.json';
    $packageJson = readJson($manifestPath);
    $changed = false;

    foreach (['peerDependencies', 'peerDependenciesMeta', 'devDependencies'] as $field) {
        if (property_exists($packageJson, $field)) {
            unset($packageJson->$field);
            $changed = true;
        }
    }

    if ($changed) {
        writeJson($manifestPath, $packageJson);
    }

    return $packageJson;
}

function resolveRuntimeDepsStampPath(string $pluginDir): string
{
    return $pluginDir . DIRECTORY_SEPARATOR . '.openclaw-runtime-deps-stamp.json';
}

function createRuntimeDepsFingerprint(mixed $packageJson): string
{
    $payload = (object)[
        'packageJson' => $packageJson,
        'pruneRules' => array_map(
            static fn($name, $paths) => [$name, $paths],
            array_keys(stagedRuntimeDepPruneRules()),
            array_values(stagedRuntimeDepPruneRules())
        ),
        'version' => 2,
    ];

    $json = json_encode(
        $payload,
        JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR
    );

    return hash('sha256', $json);
}

function readRuntimeDepsStamp(string $stampPath): mixed
{
    if (!file_exists($stampPath)) {
        return null;
    }

    try {
        return readJson($stampPath);
    } catch (Throwable) {
        return null;
    }
}

function stageInstalledRootRuntimeDeps(array $params): bool
{
    $fingerprint = $params['fingerprint'];
    $packageJson = $params['packageJson'];
    $pluginDir = $params['pluginDir'];
    $repoRoot = $params['repoRoot'];

    $dependencySpecs = [];
    foreach (['dependencies', 'optionalDependencies'] as $field) {
        $dependencies = $packageJson->$field ?? null;
        if ($dependencies instanceof stdClass) {
            foreach ($dependencies as $name => $spec) {
                $dependencySpecs[$name] = $spec;
            }
        }
    }

    $rootNodeModulesDir = $repoRoot . DIRECTORY_SEPARATOR . 'node_modules';
    if ($dependencySpecs === [] || !is_dir($rootNodeModulesDir)) {
        return false;
    }

    $dependencyNames = collectInstalledRuntimeClosure($rootNodeModulesDir, $dependencySpecs);
    if ($dependencyNames === null) {
        return false;
    }

    $nodeModulesDir = $pluginDir . DIRECTORY_SEPARATOR . 'node_modules';
    $stampPath = resolveRuntimeDepsStampPath($pluginDir);
    $tempRoot = makeTempDir(
        sys_get_temp_dir(),
        'openclaw-runtime-deps-' . sanitizeTempPrefixSegment(basename($pluginDir)) . '-'
    );
    $stagedNodeModulesDir = $tempRoot . DIRECTORY_SEPARATOR . 'node_modules';

    try {
        foreach ($dependencyNames as $depName) {
            $sourcePath = dependencyNodeModulesPath($rootNodeModulesDir, $depName);
            $targetPath = dependencyNodeModulesPath($stagedNodeModulesDir, $depName);
            $parent = dirname($targetPath);
            if (!is_dir($parent) && !@mkdir($parent, 0777, true) && !is_dir($parent)) {
                throw new RuntimeException("Unable to create directory: {$parent}");
            }
            copyTree($sourcePath, $targetPath);
        }

        pruneStagedRuntimeDependencyCargo($stagedNodeModulesDir);
        replaceDir($nodeModulesDir, $stagedNodeModulesDir);
        writeJson($stampPath, (object)[
            'fingerprint' => $fingerprint,
            'generatedAt' => gmdate('Y-m-d\TH:i:s\Z'),
        ]);

        return true;
    } finally {
        removePathIfExists($tempRoot);
    }
}

function resolveNpmRunner(array $npmArgs): array
{
    $npmCommand = getenv('NPM') ?: 'npm';

    return [
        'command' => $npmCommand,
        'args' => $npmArgs,
    ];
}

function runNpmCommand(array $runner, string $cwd): array
{
    $command = array_merge([$runner['command']], $runner['args']);
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes, $cwd, null);
    if (!is_resource($process)) {
        throw new RuntimeException('Unable to start npm install');
    }

    fclose($pipes[0]);
    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    $stdout = '';
    $stderr = '';
    while (true) {
        $read = [];
        if (!feof($pipes[1])) {
            $read[] = $pipes[1];
        }
        if (!feof($pipes[2])) {
            $read[] = $pipes[2];
        }
        if ($read === []) {
            break;
        }

        $write = null;
        $except = null;
        $selected = @stream_select($read, $write, $except, 1);
        if ($selected === false) {
            $stdout .= stream_get_contents($pipes[1]) ?: '';
            $stderr .= stream_get_contents($pipes[2]) ?: '';
            break;
        }

        foreach ($read as $stream) {
            $data = fread($stream, 8192);
            if ($data !== false) {
                if ($stream === $pipes[1]) {
                    $stdout .= $data;
                } else {
                    $stderr .= $data;
                }
            }
        }
    }

    $stdout .= stream_get_contents($pipes[1]) ?: '';
    $stderr .= stream_get_contents($pipes[2]) ?: '';
    fclose($pipes[1]);
    fclose($pipes[2]);

    return [
        'status' => proc_close($process),
        'stdout' => $stdout,
        'stderr' => $stderr,
    ];
}

function installPluginRuntimeDeps(array $params): void
{
    $fingerprint = $params['fingerprint'];
    $packageJson = $params['packageJson'];
    $pluginDir = $params['pluginDir'];
    $pluginId = $params['pluginId'];
    $repoRoot = $params['repoRoot'] ?? null;

    if ($repoRoot && stageInstalledRootRuntimeDeps([
        'fingerprint' => $fingerprint,
        'packageJson' => $packageJson,
        'pluginDir' => $pluginDir,
        'repoRoot' => $repoRoot,
    ])) {
        return;
    }

    $nodeModulesDir = $pluginDir . DIRECTORY_SEPARATOR . 'node_modules';
    $stampPath = resolveRuntimeDepsStampPath($pluginDir);
    $tempInstallDir = makeTempDir(
        sys_get_temp_dir(),
        'openclaw-runtime-deps-' . sanitizeTempPrefixSegment($pluginId) . '-'
    );

    $npmRunner = resolveNpmRunner([
        'install',
        '--omit=dev',
        '--silent',
        '--ignore-scripts',
        '--legacy-peer-deps',
        '--package-lock=false',
    ]);

    try {
        writeJson($tempInstallDir . DIRECTORY_SEPARATOR . 'package.json', $packageJson);

        $result = runNpmCommand($npmRunner, $tempInstallDir);
        if ($result['status'] !== 0) {
            $output = trim(implode("\n", array_filter(
                [$result['stderr'], $result['stdout']],
                static fn($value) => $value !== ''
            )));
            throw new RuntimeException(
                "failed to stage bundled runtime deps for {$pluginId}: "
                . ($output !== '' ? $output : 'npm install failed')
            );
        }

        $stagedNodeModulesDir = $tempInstallDir . DIRECTORY_SEPARATOR . 'node_modules';
        if (!is_dir($stagedNodeModulesDir)) {
            throw new RuntimeException(
                "failed to stage bundled runtime deps for {$pluginId}: npm install produced no node_modules directory"
            );
        }

        pruneStagedRuntimeDependencyCargo($stagedNodeModulesDir);
        replaceDir($nodeModulesDir, $stagedNodeModulesDir);
        writeJson($stampPath, (object)[
            'fingerprint' => $fingerprint,
            'generatedAt' => gmdate('Y-m-d\TH:i:s\Z'),
        ]);
    } finally {
        removePathIfExists($tempInstallDir);
    }
}

function installPluginRuntimeDepsWithRetries(array $params): void
{
    $attempts = $params['attempts'] ?? 3;
    $lastError = null;

    for ($attempt = 1; $attempt <= $attempts; $attempt++) {
        try {
            $installParams = $params['installParams'];
            $installParams['attempt'] = $attempt;
            ($params['install'])($installParams);
            return;
        } catch (Throwable $error) {
            $lastError = $error;
            if ($attempt === $attempts) {
                break;
            }
        }
    }

    if ($lastError !== null) {
        throw $lastError;
    }
}

function stageBundledPluginRuntimeDeps(array $params = []): void
{
    $repoRoot = $params['cwd'] ?? $params['repoRoot'] ?? getcwd();
    $installPluginRuntimeDepsImpl = $params['installPluginRuntimeDepsImpl']
        ?? 'installPluginRuntimeDeps';
    $installAttempts = $params['installAttempts'] ?? 3;

    foreach (listBundledPluginRuntimeDirs($repoRoot) as $pluginDir) {
        $pluginId = basename($pluginDir);
        $packageJson = sanitizeBundledManifestForRuntimeInstall($pluginDir);
        $nodeModulesDir = $pluginDir . DIRECTORY_SEPARATOR . 'node_modules';
        $stampPath = resolveRuntimeDepsStampPath($pluginDir);

        if (!hasRuntimeDeps($packageJson) || !shouldStageRuntimeDeps($packageJson)) {
            removePathIfExists($nodeModulesDir);
            removePathIfExists($stampPath);
            continue;
        }

        $fingerprint = createRuntimeDepsFingerprint($packageJson);
        $stamp = readRuntimeDepsStamp($stampPath);
        if (is_dir($nodeModulesDir)
            && isset($stamp->fingerprint)
            && $stamp->fingerprint === $fingerprint
        ) {
            continue;
        }

        installPluginRuntimeDepsWithRetries([
            'attempts' => $installAttempts,
            'install' => $installPluginRuntimeDepsImpl,
            'installParams' => [
                'fingerprint' => $fingerprint,
                'packageJson' => $packageJson,
                'pluginDir' => $pluginDir,
                'pluginId' => $pluginId,
                'repoRoot' => $repoRoot,
            ],
        ]);
    }
}

if (
    PHP_SAPI === 'cli'
    && isset($_SERVER['SCRIPT_FILENAME'])
    && realpath($_SERVER['SCRIPT_FILENAME']) === realpath(__FILE__)
) {
    stageBundledPluginRuntimeDeps();
}
