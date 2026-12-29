<?php
// abstraction-provenance: {"artifact_sha256": "b2be1f66b8098ba015d687e0d891db6bb33175f48c7d51d41bf669eccf8fe9fd", "source_sha256": "526ee1e4f01c81a8bcb90471528d37491988c1ac752503520218b10448af7551", "target_language": "php"}
// package-mac-dist.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/package-mac-dist.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// Build the mac app bundle, then create a zip (Sparkle) + styled DMG (humans).
//
// Output:
// - dist/OpenClaw.app
// - dist/OpenClaw-<version>.zip
// - dist/OpenClaw-<version>.dmg

function setEnvironment(string $name, string $value): void
{
    putenv($name . '=' . $value);
    $_ENV[$name] = $value;
}

function runCommand(array $command, ?string $cwd = null, bool $captureOutput = false, bool $discardStderr = false, ?array $environment = null): array
{
    $descriptors = $captureOutput
        ? [
            0 => ['file', '/dev/null', 'r'],
            1 => ['pipe', 'w'],
            2 => $discardStderr ? ['file', '/dev/null', 'w'] : ['pipe', 'w'],
        ]
        : [
            0 => STDIN,
            1 => STDOUT,
            2 => STDERR,
        ];

    $process = proc_open($command, $descriptors, $pipes, $cwd, $environment);
    if (!is_resource($process)) {
        return ['', 127];
    }

    if (!$captureOutput) {
        return ['', proc_close($process)];
    }

    $stdout = stream_get_contents($pipes[1]);
    fclose($pipes[1]);

    if (!$discardStderr) {
        stream_get_contents($pipes[2]);
        fclose($pipes[2]);
    }

    $status = proc_close($process);
    return [rtrim($stdout, "\n"), $status];
}

function runOrExit(array $command, ?string $cwd = null): void
{
    [, $status] = runCommand($command, $cwd);
    if ($status !== 0) {
        exit($status);
    }
}

function captureOrDefault(array $command, string $default, ?string $cwd = null): string
{
    [$output, $status] = runCommand($command, $cwd, true, true);
    return $status === 0 ? $output : $default;
}

function removePath(string $path): void
{
    if (is_link($path) || is_file($path)) {
        @unlink($path);
        return;
    }

    if (!is_dir($path)) {
        return;
    }

    $iterator = new FilesystemIterator($path, FilesystemIterator::SKIP_DOTS);
    foreach ($iterator as $entry) {
        removePath($entry->getPathname());
    }

    @rmdir($path);
}

function copyPath(string $source, string $destination): void
{
    if (is_link($source)) {
        symlink((string) readlink($source), $destination);
        return;
    }

    if (is_file($source)) {
        if (!copy($source, $destination)) {
            fwrite(STDERR, "Error: could not copy $source to $destination\n");
            exit(1);
        }
        return;
    }

    if (!is_dir($source)) {
        fwrite(STDERR, "Error: source path does not exist: $source\n");
        exit(1);
    }

    if (!mkdir($destination, fileperms($source) & 0777, true) && !is_dir($destination)) {
        fwrite(STDERR, "Error: could not create directory $destination\n");
        exit(1);
    }

    $iterator = new FilesystemIterator($source, FilesystemIterator::SKIP_DOTS);
    foreach ($iterator as $entry) {
        copyPath($entry->getPathname(), $destination . DIRECTORY_SEPARATOR . $entry->getFilename());
    }
}

function findDsym(string $root, string $buildConfig, string $product): string
{
    if (!is_dir($root)) {
        return '';
    }

    $suffix = DIRECTORY_SEPARATOR . $buildConfig . DIRECTORY_SEPARATOR . $product . '.dSYM';
    $iterator = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS),
        RecursiveIteratorIterator::SELF_FIRST
    );

    foreach ($iterator as $entry) {
        if ($entry->isDir() && str_ends_with($entry->getPathname(), $suffix)) {
            return $entry->getPathname();
        }
    }

    return '';
}

function compareUnsignedIntegers(string $left, string $right): int
{
    $left = ltrim($left, '0');
    $right = ltrim($right, '0');
    $left = $left === '' ? '0' : $left;
    $right = $right === '' ? '0' : $right;

    if (strlen($left) !== strlen($right)) {
        return strlen($left) <=> strlen($right);
    }

    return strcmp($left, $right) <=> 0;
}

$scriptDirectory = dirname(__FILE__);
$rootDirectory = realpath($scriptDirectory . '/..');
if ($rootDirectory === false) {
    fwrite(STDERR, "Error: could not resolve repository root\n");
    exit(1);
}

$buildRoot = $rootDirectory . '/apps/macos/.build';
$product = 'OpenClaw';

$buildConfig = getenv('BUILD_CONFIG');
if ($buildConfig === false || $buildConfig === '') {
    $buildConfig = 'release';
}

$appVersionInput = getenv('APP_VERSION');
if ($appVersionInput === false || $appVersionInput === '') {
    $appVersionInput = captureOrDefault(
        ['node', '-p', "require('./package.json').version"],
        '0.0.0',
        $rootDirectory
    );
}

$buildArchs = getenv('BUILD_ARCHS');
if ($buildArchs === false || $buildArchs === '') {
    $buildArchs = 'all';
}
setEnvironment('BUILD_ARCHS', $buildArchs);
setEnvironment('BUILD_CONFIG', $buildConfig);

$bundleId = getenv('BUNDLE_ID');
if ($bundleId === false || $bundleId === '') {
    $bundleId = 'ai.openclaw.mac';
}
setEnvironment('BUNDLE_ID', $bundleId);

$canonicalSparkleBuild = static function (string $version) use ($rootDirectory): array {
    return runCommand(
        ['node', '--import', 'tsx', $rootDirectory . '/scripts/sparkle-build.ts', 'canonical-build', $version],
        null,
        true,
        true
    );
};

$appBuild = getenv('APP_BUILD');
if (($appBuild === false || $appBuild === '') && $buildConfig === 'release') {
    [$canonicalAppBuild, $status] = $canonicalSparkleBuild($appVersionInput);
    if ($status === 0 && preg_match('/^[0-9]+$/', $canonicalAppBuild) === 1) {
        setEnvironment('APP_BUILD', $canonicalAppBuild);
    }
}

runOrExit([$rootDirectory . '/scripts/package-mac-app.sh']);

$app = $rootDirectory . '/dist/OpenClaw.app';
if (!is_dir($app)) {
    fwrite(STDERR, "Error: missing app bundle at $app\n");
    exit(1);
}

$infoPlist = $app . '/Contents/Info.plist';
$version = captureOrDefault(
    ['/usr/libexec/PlistBuddy', '-c', 'Print CFBundleShortVersionString', $infoPlist],
    '0.0.0'
);
$bundleVersion = captureOrDefault(
    ['/usr/libexec/PlistBuddy', '-c', 'Print CFBundleVersion', $infoPlist],
    ''
);
$actualBundleId = captureOrDefault(
    ['/usr/libexec/PlistBuddy', '-c', 'Print CFBundleIdentifier', $infoPlist],
    ''
);
$actualFeedUrl = captureOrDefault(
    ['/usr/libexec/PlistBuddy', '-c', 'Print SUFeedURL', $infoPlist],
    ''
);

$zip = $rootDirectory . '/dist/OpenClaw-' . $version . '.zip';
$dmg = $rootDirectory . '/dist/OpenClaw-' . $version . '.dmg';
$notaryZip = $rootDirectory . '/dist/OpenClaw-' . $version . '.notary.zip';
$dsymZip = $rootDirectory . '/dist/OpenClaw-' . $version . '.dSYM.zip';

$skipNotarize = getenv('SKIP_NOTARIZE') ?: '0';
$notarize = $skipNotarize !== '1';
$skipDsym = getenv('SKIP_DSYM') ?: '0';
$skipDmg = getenv('SKIP_DMG') ?: '0';

if ($buildConfig === 'release') {
    if (str_ends_with($actualBundleId, '.debug')) {
        fwrite(STDERR, "Error: release packaging produced debug bundle id '$actualBundleId'.\n");
        exit(1);
    }

    if ($actualFeedUrl === '') {
        fwrite(STDERR, "Error: release packaging produced an empty SUFeedURL.\n");
        exit(1);
    }

    [$canonicalAppBuild, $status] = $canonicalSparkleBuild($version);
    if ($status === 0 && preg_match('/^[0-9]+$/', $canonicalAppBuild) === 1) {
        if (preg_match('/^[0-9]+$/', $bundleVersion) !== 1) {
            fwrite(STDERR, "Error: release packaging produced non-numeric CFBundleVersion '$bundleVersion'.\n");
            exit(1);
        }

        if (compareUnsignedIntegers($bundleVersion, $canonicalAppBuild) < 0) {
            fwrite(
                STDERR,
                "Error: CFBundleVersion '$bundleVersion' is below the canonical Sparkle floor '$canonicalAppBuild' for '$version'.\n"
            );
            fwrite(STDERR, "Set APP_BUILD explicitly only when you need a higher correction build.\n");
            exit(1);
        }
    }
}

if ($notarize) {
    echo "📦 Notary zip: $notaryZip\n";
    removePath($notaryZip);
    runOrExit(['ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', $app, $notaryZip]);

    $previousStaplePath = getenv('STAPLE_APP_PATH');
    setEnvironment('STAPLE_APP_PATH', $app);
    runOrExit([$rootDirectory . '/scripts/notarize-mac-artifact.sh', $notaryZip]);

    if ($previousStaplePath === false) {
        putenv('STAPLE_APP_PATH');
        unset($_ENV['STAPLE_APP_PATH']);
    } else {
        setEnvironment('STAPLE_APP_PATH', $previousStaplePath);
    }

    removePath($notaryZip);
}

echo "📦 Zip: $zip\n";
removePath($zip);
runOrExit(['ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', $app, $zip]);

if ($skipDmg !== '1') {
    echo "💿 DMG: $dmg\n";
    runOrExit([$rootDirectory . '/scripts/create-dmg.sh', $app, $dmg]);

    if ($notarize) {
        $signIdentity = getenv('SIGN_IDENTITY');
        if ($signIdentity !== false && $signIdentity !== '') {
            echo "🔏 Signing DMG: $dmg\n";
            runOrExit(['/usr/bin/codesign', '--force', '--sign', $signIdentity, '--timestamp', $dmg]);
        }

        runOrExit([$rootDirectory . '/scripts/notarize-mac-artifact.sh', $dmg]);
    }
} else {
    echo "💿 Skipping DMG (SKIP_DMG=1)\n";
}

if ($skipDsym !== '1') {
    $dsymArm64 = findDsym($buildRoot . '/arm64', $buildConfig, $product);
    $dsymX86 = findDsym($buildRoot . '/x86_64', $buildConfig, $product);

    if ($dsymArm64 !== '' || $dsymX86 !== '') {
        $tmpDsym = $rootDirectory . '/dist/' . $product . '.dSYM';
        removePath($tmpDsym);

        if ($dsymArm64 !== '' && $dsymX86 !== '') {
            copyPath($dsymArm64, $tmpDsym);

            $dwarfOut = $tmpDsym . '/Contents/Resources/DWARF/' . $product;
            $dwarfArm = $dsymArm64 . '/Contents/Resources/DWARF/' . $product;
            $dwarfX86 = $dsymX86 . '/Contents/Resources/DWARF/' . $product;

            if (is_file($dwarfArm) && is_file($dwarfX86)) {
                runOrExit(['/usr/bin/lipo', '-create', $dwarfArm, $dwarfX86, '-output', $dwarfOut]);
            } else {
                fwrite(STDERR, "WARN: Missing DWARF binaries for dSYM merge (continuing)\n");
            }
        } else {
            copyPath($dsymArm64 !== '' ? $dsymArm64 : $dsymX86, $tmpDsym);
        }

        echo "🧩 dSYM: $dsymZip\n";
        removePath($dsymZip);
        runOrExit(['ditto', '-c', '-k', '--keepParent', $tmpDsym, $dsymZip]);
        removePath($tmpDsym);
    } else {
        fwrite(STDERR, "WARN: dSYM not found; skipping zip (set SKIP_DSYM=1 to silence)\n");
    }
}
