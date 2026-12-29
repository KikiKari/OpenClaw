<?php
// abstraction-provenance: {"artifact_sha256": "08d3fa1e6e251657462e9796103ed8fa115b96b9c36cb857b27431042f251db5", "source_sha256": "38da5924a9f9749591170b68af59fb04f152712cfd3d7dea2f58232345850b44", "target_language": "php"}
// openclaw-npm-publish.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/openclaw-npm-publish.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/**
 * Portiert von scripts/openclaw-npm-publish.sh.
 */

const EXIT_USAGE = 2;

/**
 * Quoting im Stil von bashs printf %q, damit die ausgegebene
 * Publish-Zeile wieder als Shell-Eingabe verwendbar ist.
 */
function shellQuote(string $value): string
{
    if ($value === '') {
        return "''";
    }

    if (preg_match('/^[A-Za-z0-9_@%+=:,.\/-]+$/', $value) === 1) {
        return $value;
    }

    return "'" . str_replace("'", "'\\''", $value) . "'";
}

/**
 * Fuehrt ein Kommando aus und gibt dessen STDOUT zurueck.
 * STDERR wird durchgereicht; schlaegt das Kommando fehl, wird das
 * Skript mit dem Exit-Code des Kommandos beendet (set -e).
 */
function runCapture(array $command, array $env = [], string $stdin = ''): string
{
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes, null, $env);
    if (!is_resource($process)) {
        fwrite(STDERR, "Failed to start subprocess\n");
        exit(1);
    }

    if ($stdin !== '') {
        fwrite($pipes[0], $stdin);
    }
    fclose($pipes[0]);

    $stdout = stream_get_contents($pipes[1]);
    $stderr = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);

    if (is_string($stderr) && $stderr !== '') {
        fwrite(STDERR, $stderr);
    }

    $exitCode = proc_close($process);
    if ($exitCode !== 0) {
        exit($exitCode);
    }

    return is_string($stdout) ? $stdout : '';
}

/**
 * Fuehrt ein Kommando aus, dessen STDOUT/STDERR direkt an die
 * Konsole des Skripts durchgereicht wird, und liefert den Exit-Code.
 */
function runPassthrough(array $command): int
{
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes);
    if (!is_resource($process)) {
        fwrite(STDERR, "Failed to start subprocess\n");
        exit(1);
    }

    fclose($pipes[0]);

    while ($pipes !== []) {
        $read = $pipes;
        $write = null;
        $except = null;
        if (stream_select($read, $write, $except, null) === false) {
            break;
        }
        foreach ($read as $fd => $stream) {
            $chunk = fread($stream, 64 * 1024);
            if ($chunk === false || $chunk === '') {
                fclose($stream);
                unset($pipes[$fd]);
                continue;
            }
            if ($fd === 2) {
                fwrite(STDERR, $chunk);
            } else {
                fwrite(STDOUT, $chunk);
            }
        }
    }

    foreach ($pipes as $stream) {
        fclose($stream);
    }

    return proc_close($process);
}

$mode = $argv[1] ?? '';
$publishTarget = $argv[2] ?? '';

if ($mode !== '--publish') {
    fwrite(STDERR, "usage: php scripts/openclaw-npm-publish.php --publish [package.tgz]\n");
    exit(EXIT_USAGE);
}

if ($publishTarget !== '' && is_file($publishTarget)) {
    if (preg_match('/^(?:\/|\./|\.\.\/)/', $publishTarget) !== 1) {
        $publishTarget = './' . $publishTarget;
    }
}

$packageVersion = trim(runCapture(
    ['node', '-p', "require('./package.json').version"]
));

$nodeScript = <<<'EOF'
import { resolveNpmPublishPlan } from "./scripts/openclaw-npm-release-check.ts";

const requestedPublishTag =
  process.env.REQUESTED_PUBLISH_TAG === "latest" ? "latest" : "beta";
const plan = resolveNpmPublishPlan(process.env.PACKAGE_VERSION ?? "", undefined, requestedPublishTag);
console.log(plan.channel);
console.log(plan.publishTag);
EOF;

$requestedPublishTag = getenv('OPENCLAW_NPM_PUBLISH_TAG');
$env = getenv();
if ($env === false) {
    $env = [];
}
$env['PACKAGE_VERSION'] = $packageVersion;
$env['REQUESTED_PUBLISH_TAG'] = $requestedPublishTag === false ? '' : $requestedPublishTag;

$publishPlanOutput = runCapture(
    ['node', '--import', 'tsx', '--input-type=module'],
    $env,
    $nodeScript
);

$publishPlan = array_values(
    array_filter(
        preg_split('/\r\n|\r|\n/', $publishPlanOutput),
        static fn (string $line): bool => $line !== ''
    )
);

$releaseChannel = $publishPlan[0] ?? '';
$publishTag = $publishPlan[1] ?? '';

$publishCmd = ['npm', 'publish'];
if ($publishTarget !== '') {
    $publishCmd[] = $publishTarget;
}
array_push(
    $publishCmd,
    '--access',
    'public',
    '--tag',
    $publishTag,
    '--provenance'
);

echo "Resolved package version: {$packageVersion}\n";
echo "Resolved release channel: {$releaseChannel}\n";
echo "Resolved publish tag: {$publishTag}\n";
echo "Publish auth: GitHub OIDC trusted publishing\n";
if ($publishTarget !== '') {
    echo "Resolved publish target: {$publishTarget}\n";
}

printf('Publish command:');
foreach ($publishCmd as $part) {
    printf(' %s', shellQuote($part));
}
printf("\n");

exit(runPassthrough($publishCmd));
