<?php
// abstraction-provenance: {"artifact_sha256": "5cb31d129f8a9c0e52aace8d348ea0374cd4dd62f2384e2d749dc5a207acbb10", "source_sha256": "63c67fe67e3a8a388e8b1605188c46f1f4fb3e8a1bde117bf6482c31e7ab2200", "target_language": "php"}
// plugin-clawhub-publish.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/plugin-clawhub-publish.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function commandExists(string $cmd): bool
{
    $path = getenv('PATH');
    if ($path === false) {
        return false;
    }
    foreach (explode(PATH_SEPARATOR, $path) as $dir) {
        if ($dir === '') {
            continue;
        }
        $file = $dir . DIRECTORY_SEPARATOR . $cmd;
        if (is_file($file) && is_executable($file)) {
            return true;
        }
    }
    return false;
}

function shellQuote(string $arg): string
{
    if ($arg === '') {
        return "''";
    }
    if (preg_match('/^[A-Za-z0-9_@%+=:,.\/-]+$/', $arg)) {
        return $arg;
    }
    return "'" . str_replace("'", "'\\''", $arg) . "'";
}

function runCommand(array $cmd, array $env): int
{
    $cmdString = implode(' ', array_map('escapeshellarg', $cmd));
    $descriptors = [
        0 => STDIN,
        1 => STDOUT,
        2 => STDERR,
    ];
    $process = proc_open($cmdString, $descriptors, $pipes, null, $env);
    if (!is_resource($process)) {
        fwrite(STDERR, "Failed to execute command\n");
        return 1;
    }
    return proc_close($process);
}

$mode = $argv[1] ?? '';
$package_dir = $argv[2] ?? '';

if ($mode !== '--dry-run' && $mode !== '--publish') {
    fwrite(STDERR, "usage: bash scripts/plugin-clawhub-publish.sh [--dry-run|--publish] <package-dir>\n");
    exit(2);
}

if ($package_dir === '') {
    fwrite(STDERR, "missing package dir\n");
    exit(2);
}

if (!preg_match('#^extensions/[a-z0-9][a-z0-9._-]*\z#', $package_dir)) {
    fwrite(STDERR, "invalid package dir: {$package_dir}\n");
    exit(2);
}

if (!is_file($package_dir . '/package.json')) {
    fwrite(STDERR, "package.json not found under {$package_dir}\n");
    exit(2);
}

if (!commandExists('clawhub')) {
    fwrite(STDERR, "clawhub CLI is required on PATH\n");
    exit(1);
}

$pkgPath = $package_dir . '/package.json';
$pkgJson = file_get_contents($pkgPath);
if ($pkgJson === false) {
    fwrite(STDERR, "Failed to read {$pkgPath}\n");
    exit(1);
}
$pkg = json_decode($pkgJson, true);
if ($pkg === null && json_last_error() !== JSON_ERROR_NONE) {
    fwrite(STDERR, "Failed to parse {$pkgPath}\n");
    exit(1);
}
$package_name = array_key_exists('name', $pkg) ? (string)$pkg['name'] : 'undefined';
$package_version = array_key_exists('version', $pkg) ? (string)$pkg['version'] : 'undefined';

$publish_tag = getenv('PACKAGE_TAG');
if ($publish_tag === false || $publish_tag === '') {
    $publish_tag = 'latest';
}

$source_repo = getenv('SOURCE_REPO');
if ($source_repo === false || $source_repo === '') {
    $source_repo = getenv('GITHUB_REPOSITORY');
    if ($source_repo === false || $source_repo === '') {
        $source_repo = 'openclaw/openclaw';
    }
}

$source_commit = getenv('SOURCE_COMMIT');
if ($source_commit === false || $source_commit === '') {
    exec('git rev-parse HEAD', $output, $status);
    if ($status !== 0) {
        exit($status);
    }
    $source_commit = trim(implode("\n", $output));
}

$source_ref = getenv('SOURCE_REF');
if ($source_ref === false || $source_ref === '') {
    exec('git symbolic-ref -q HEAD', $output, $status);
    if ($status === 0) {
        $source_ref = trim(implode("\n", $output));
    } else {
        $source_ref = '';
    }
}

$clawhub_workdir = getenv('CLAWDHUB_WORKDIR');
if ($clawhub_workdir === false || $clawhub_workdir === '') {
    $clawhub_workdir = getenv('CLAWHUB_WORKDIR');
    if ($clawhub_workdir === false || $clawhub_workdir === '') {
        $clawhub_workdir = getcwd();
    }
}

$publish_source = $package_dir;
if ($publish_source[0] !== '/' && substr($publish_source, 0, 2) !== './') {
    $publish_source = './' . $publish_source;
}

$publish_cmd = [
    'clawhub',
    'package',
    'publish',
    $publish_source,
    '--tags',
    $publish_tag,
    '--source-repo',
    $source_repo,
    '--source-commit',
    $source_commit,
    '--source-path',
    $package_dir,
];

if ($source_ref !== '') {
    $publish_cmd[] = '--source-ref';
    $publish_cmd[] = $source_ref;
}

echo "Resolved package dir: {$package_dir}\n";
echo "Resolved publish source: {$publish_source}\n";
echo "Resolved package name: {$package_name}\n";
echo "Resolved package version: {$package_version}\n";
echo "Resolved publish tag: {$publish_tag}\n";
echo "Resolved source repo: {$source_repo}\n";
echo "Resolved source commit: {$source_commit}\n";
echo "Resolved source ref: " . ($source_ref !== '' ? $source_ref : '<missing>') . "\n";
echo "Resolved ClawHub workdir: {$clawhub_workdir}\n";
echo "Publish auth: GitHub Actions OIDC via ClawHub short-lived token\n";

fwrite(STDOUT, 'Publish command:');
foreach ($publish_cmd as $arg) {
    fwrite(STDOUT, ' ' . shellQuote($arg));
}
fwrite(STDOUT, "\n");

$env = getenv();
if (!is_array($env)) {
    $env = [];
}
$env['CLAWHUB_WORKDIR'] = $clawhub_workdir;

if ($mode === '--dry-run') {
    $cmd = $publish_cmd;
    $cmd[] = '--dry-run';
    $exitCode = runCommand($cmd, $env);
    exit($exitCode);
}

$exitCode = runCommand($publish_cmd, $env);
exit($exitCode);
