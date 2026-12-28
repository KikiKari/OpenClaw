<?php
// abstraction-provenance: {"artifact_sha256": "9f146dd1270ab666308d8bae7a08392e8ea40371ef2b1292a7e9268ddf793826", "source_sha256": "74168ccc75bdca2481fb7bf1298fad30cea4e5fdd917205e7f1815e86948ca0c", "target_language": "php"}
// ios-beta-release.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-beta-release.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function usage(): void {
    echo "Usage:\n";
    echo "  scripts/ios-beta-release.sh [--build-number 7]\n";
    echo "\n";
    echo "Archives and uploads a beta-release IPA to TestFlight locally.\n";
}

$buildNumber = getenv('IOS_BETA_BUILD_NUMBER');
if ($buildNumber === false) {
    $buildNumber = '';
}

$rootDir = dirname(__DIR__);

$i = 1;
$argc = count($argv);
while ($i < $argc) {
    $arg = $argv[$i];
    switch ($arg) {
        case '--':
            $i++;
            break;
        case '--build-number':
            if ($i + 1 < $argc) {
                $buildNumber = $argv[$i + 1];
                $i += 2;
            } else {
                $buildNumber = '';
                exit(1);
            }
            break;
        case '-h':
        case '--help':
            usage();
            exit(0);
        default:
            fwrite(STDERR, "Unknown argument: {$arg}\n");
            usage();
            exit(1);
    }
}

$cwd = $rootDir . '/apps/ios';
if (!is_dir($cwd)) {
    fwrite(STDERR, "cd: {$cwd}: No such file or directory\n");
    exit(1);
}

$env = getenv();
if (!is_array($env)) {
    $env = [];
}
$env['IOS_BETA_BUILD_NUMBER'] = $buildNumber;

$descriptors = [
    0 => STDIN,
    1 => STDOUT,
    2 => STDERR,
];

$process = proc_open('fastlane ios beta', $descriptors, $pipes, $cwd, $env);
if (!is_resource($process)) {
    exit(1);
}

$exitCode = proc_close($process);
if ($exitCode !== 0) {
    exit($exitCode);
}
