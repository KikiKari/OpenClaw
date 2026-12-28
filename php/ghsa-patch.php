<?php
// abstraction-provenance: {"artifact_sha256": "01fc432fe66074267e6ed43c3df9b8c50eadd9492b1ee2b69710e549e09f7933", "source_sha256": "f198925e5c21dc828628def1707ba79512014dafa5a425580bbf80881a4b0ed7", "target_language": "php"}
// ghsa-patch.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/ghsa-patch.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

use function cli\exit as cli_exit;
use function cli\err;
use function cli\line;

function usage(): void
{
    err(
        implode("\n", [
            "Usage:",
            "  php scripts/ghsa-patch.php --ghsa <GHSA-id-or-url> [--repo owner/name]",
            "    --summary <text> --severity <low|medium|high|critical>",
            "    --description-file <path>",
            "    --vulnerable-version-range <range>",
            "    --patched-versions <range-or-null>",
            "    [--package openclaw] [--ecosystem npm] [--cvss <vector>]",
        ])
    );
}

function fail(string $message): void
{
    err($message);
    cli_exit(1);
}

function parseArgs(array $argv): array
{
    $out = [];
    for ($i = 0; $i < count($argv); $i += 1) {
        $arg = $argv[$i];
        if (strpos($arg, '--') !== 0) {
            fail("Unexpected argument: {$arg}");
        }
        $key = substr($arg, 2);
        $value = $argv[$i + 1] ?? null;
        if ($value === null || strpos($value, '--') === 0) {
            fail("Missing value for --{$key}");
        }
        $out[$key] = $value;
        $i += 1;
    }
    return $out;
}

function runGh(array $args): string
{
    $proc = proc_open('gh ' . implode(' ', array_map('escapeshellarg', $args)), [
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ], $pipes);
    if ($proc === false) {
        fail("Failed to execute 'gh' command");
    }

    $stdout = stream_get_contents($pipes[1]);
    $stderr = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);

    $status = proc_close($proc);
    if ($status !== 0) {
        fail(trim($stderr) ?: trim($stdout) ?: "gh " . implode(' ', $args) . " failed");
    }
    return $stdout;
}

function deriveRepoFromOrigin(): string
{
    $remote = trim(exec('git remote get-url origin'));
    $httpsMatch = [];
    if (!preg_match('/github\.com[\/:]([^\/]+)\/([^\/.]+)(?:\.git)?$/', $remote, $httpsMatch)) {
        fail("Could not parse origin remote: {$remote}");
    }
    return "{$httpsMatch[1]}/{$httpsMatch[2]}";
}

function parseGhsaId(string $value): string
{
    if (!preg_match('/GHSA-[a-z0-9]{4}-[a-z0-9]{4}-[a-z0-9]{4}/i', $value, $match)) {
        fail("Could not parse GHSA id from: {$value}");
    }
    return $match[0];
}

function writeTempJson(array $data): string
{
    $file = sys_get_temp_dir() . '/ghsa-patch-' . bin2hex(random_bytes(16)) . '.json';
    file_put_contents($file, json_encode($data, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n");
    return $file;
}

// Parse command line arguments
$args = parseArgs(array_slice($argv, 1));

if (empty($args['ghsa']) || empty($args['summary']) || empty($args['severity']) || empty($args['description-file'])) {
    usage();
    cli_exit(1);
}

$repo = $args['repo'] ?? deriveRepoFromOrigin();
$ghsaId = parseGhsaId($args['ghsa']);
$advisoryPath = "/repos/{$repo}/security-advisories/{$ghsaId}";
$descriptionPath = realpath($args['description-file']);

if ($descriptionPath === false || !file_exists($descriptionPath)) {
    fail("Description file does not exist: {$args['description-file']}");
}

$current = json_decode(runGh([
    'api',
    '-H',
    'X-GitHub-Api-Version: 2022-11-28',
    $advisoryPath,
]), true);

$restoredCvss = $args['cvss'] ?? ($current['cvss']['vector_string'] ?? null) ?: null;

$ecosystem = $args['ecosystem'] ?? 'npm';
$packageName = $args['package'] ?? 'openclaw';
$vulnerableRange = $args['vulnerable-version-range'] ?? null;
$patchedVersionsRaw = $args['patched-versions'] ?? null;

if ($vulnerableRange === null) {
    fail("Missing --vulnerable-version-range");
}
if ($patchedVersionsRaw === null) {
    fail("Missing --patched-versions");
}

$patchedVersions = $patchedVersionsRaw === 'null' ? null : $patchedVersionsRaw;
$description = file_get_contents($descriptionPath);

$payload = [
    'summary' => $args['summary'],
    'severity' => $args['severity'],
    'description' => $description,
    'vulnerabilities' => [
        [
            'package' => [
                'ecosystem' => $ecosystem,
                'name' => $packageName,
            ],
            'vulnerable_version_range' => $vulnerableRange,
            'patched_versions' => $patchedVersions,
            'vulnerable_functions' => [],
        ],
    ],
];

$patchFile = writeTempJson($payload);
runGh([
    'api',
    '-H',
    'X-GitHub-Api-Version: 2022-11-28',
    '-X',
    'PATCH',
    $advisoryPath,
    '--input',
    $patchFile,
]);

if ($restoredCvss) {
    runGh([
        'api',
        '-H',
        'X-GitHub-Api-Version: 2022-11-28',
        '-X',
        'PATCH',
        $advisoryPath,
        '-f',
        "cvss_vector_string=" . $restoredCvss,
    ]);
}

$refreshed = json_decode(runGh([
    'api',
    '-H',
    'X-GitHub-Api-Version: 2022-11-28',
    $advisoryPath,
]), true);

echo json_encode([
    'html_url' => $refreshed['html_url'] ?? null,
    'state' => $refreshed['state'] ?? null,
    'severity' => $refreshed['severity'] ?? null,
    'summary' => $refreshed['summary'] ?? null,
    'vulnerabilities' => $refreshed['vulnerabilities'] ?? [],
    'cvss' => $refreshed['cvss'] ?? null,
    'updated_at' => $refreshed['updated_at'] ?? null,
], JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n";
