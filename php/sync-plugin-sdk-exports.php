<?php
// abstraction-provenance: {"artifact_sha256": "bc775764645f46cca0f4475a71835697ddaba4013ee905d89e3957ea3862fb82", "source_sha256": "44c9196ec2dbaf8ef45323397e44f66d128313ddae44f9dfc8bba7439fe6e844", "target_language": "php"}
// sync-plugin-sdk-exports.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sync-plugin-sdk-exports.mjs
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
function jsonFlags(): int
{
    return JSON_UNESCAPED_UNICODE
        | JSON_UNESCAPED_SLASHES
        | JSON_UNESCAPED_LINE_TERMINATORS
        | JSON_THROW_ON_ERROR;
}

function stringifyJson($value): string
{
    return json_encode($value, jsonFlags());
}

function buildPluginSdkPackageExports()
{
    $modulePath = __DIR__ . DIRECTORY_SEPARATOR . 'lib' . DIRECTORY_SEPARATOR . 'plugin-sdk-entries.mjs';
    $encodedPath = json_encode($modulePath, JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
    $script = 'import { pathToFileURL } from "node:url";'
        . 'const module = await import(pathToFileURL(' . $encodedPath . ').href);'
        . 'process.stdout.write(JSON.stringify(module.buildPluginSdkPackageExports()));';

    $process = proc_open(
        ['node', '--input-type=module', '-e', $script],
        [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ],
        $pipes
    );

    if (!is_resource($process)) {
        throw new RuntimeException('Unable to start Node.js.');
    }

    fclose($pipes[0]);
    $stdout = stream_get_contents($pipes[1]);
    $stderr = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);

    $status = proc_close($process);
    if ($status !== 0) {
        throw new RuntimeException(trim($stderr) !== '' ? trim($stderr) : 'Unable to build plugin SDK exports.');
    }

    return json_decode($stdout, false, 512, JSON_THROW_ON_ERROR);
}

function objectEntries($value): array
{
    if ($value instanceof stdClass) {
        return get_object_vars($value);
    }

    if (is_array($value)) {
        return $value;
    }

    if (is_string($value)) {
        $characters = preg_split('//u', $value, -1, PREG_SPLIT_NO_EMPTY);
        if ($characters === false) {
            $characters = str_split($value);
        }
        return $characters;
    }

    return [];
}

function assignEntries(stdClass $target, $source): void
{
    foreach (objectEntries($source) as $key => $value) {
        $target->{(string) $key} = $value;
    }
}

$checkOnly = in_array('--check', $argv, true);
$packageJsonPath = getcwd() . DIRECTORY_SEPARATOR . 'package.json';
$packageJson = json_decode(
    file_get_contents($packageJsonPath),
    false,
    512,
    JSON_THROW_ON_ERROR
);

$currentExports = ($packageJson->exports ?? null) ?? new stdClass();
$syncedPluginSdkExports = buildPluginSdkPackageExports();

$nextExports = new stdClass();
$insertedPluginSdkExports = false;

foreach (objectEntries($currentExports) as $key => $value) {
    $key = (string) $key;

    if (strncmp($key, './plugin-sdk', 12) === 0) {
        if (!$insertedPluginSdkExports) {
            assignEntries($nextExports, $syncedPluginSdkExports);
            $insertedPluginSdkExports = true;
        }
        continue;
    }

    $nextExports->{$key} = $value;

    if ($key === '.' && !$insertedPluginSdkExports) {
        assignEntries($nextExports, $syncedPluginSdkExports);
        $insertedPluginSdkExports = true;
    }
}

if (!$insertedPluginSdkExports) {
    assignEntries($nextExports, $syncedPluginSdkExports);
}

$nextExportsJson = stringifyJson($nextExports);
$currentExportsJson = stringifyJson($currentExports);

if ($checkOnly) {
    if ($currentExportsJson !== $nextExportsJson) {
        fwrite(STDERR, "plugin-sdk exports out of sync. Run `pnpm plugin-sdk:sync-exports`.\n");
        exit(1);
    }

    fwrite(STDOUT, "plugin-sdk exports synced.\n");
    exit(0);
}

$packageJson->exports = $nextExports;
$prettyJson = json_encode($packageJson, jsonFlags() | JSON_PRETTY_PRINT);
$prettyJson = preg_replace_callback(
    '/^( +)/m',
    static fn(array $matches): string => str_repeat(' ', intdiv(strlen($matches[1]), 2)),
    $prettyJson
);

file_put_contents($packageJsonPath, $prettyJson . "\n");
