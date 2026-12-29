<?php
// abstraction-provenance: {"artifact_sha256": "7f04a6bfaa82e08914af4fee6790b585dad03622fa0f4db52d8f8a262e974698", "source_sha256": "fa300518691fe435e5af3c7132475aafa3ea6ccee9a15846e86acb72ab3fecb8", "target_language": "php"}
// plugin-npm-publish.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/plugin-npm-publish.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function writeLine(string $message): void
{
    fwrite(STDOUT, $message . PHP_EOL);
}

function failWithStatus(string $message, int $status): void
{
    fwrite(STDERR, $message . PHP_EOL);
    exit($status);
}

function runCommand(array $command, ?string $cwd = null, bool $capture = false): array
{
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes, $cwd);

    if (!is_resource($process)) {
        return ['', '', 1];
    }

    fclose($pipes[0]);

    if ($capture) {
        $stdout = stream_get_contents($pipes[1]);
        $stderr = stream_get_contents($pipes[2]);
        fclose($pipes[1]);
        fclose($pipes[2]);
        $status = proc_close($process);

        return [$stdout === false ? '' : $stdout, $stderr === false ? '' : $stderr, $status];
    }

    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);
    $open = [1 => true, 2 => true];

    while ($open[1] || $open[2]) {
        $read = [];
        if ($open[1]) {
            $read[] = $pipes[1];
        }
        if ($open[2]) {
            $read[] = $pipes[2];
        }

        if ($read === []) {
            break;
        }

        $write = null;
        $except = null;
        $selected = @stream_select($read, $write, $except, null);

        if ($selected === false) {
            foreach ([1, 2] as $index) {
                if ($open[$index]) {
                    $content = stream_get_contents($pipes[$index]);
                    if ($content !== false && $content !== '') {
                        fwrite($index === 1 ? STDOUT : STDERR, $content);
                    }
                    fclose($pipes[$index]);
                    $open[$index] = false;
                }
            }
            break;
        }

        foreach ($read as $stream) {
            $index = ($stream === $pipes[1]) ? 1 : 2;
            $content = fread($stream, 8192);

            if ($content !== false && $content !== '') {
                fwrite($index === 1 ? STDOUT : STDERR, $content);
            }

            if (feof($stream)) {
                fclose($stream);
                $open[$index] = false;
            }
        }
    }

    return ['', '', proc_close($process)];
}

function runWithEnvironment(array $command, array $variables, ?string $cwd = null, bool $capture = false): array
{
    $previous = [];

    foreach ($variables as $name => $value) {
        $current = getenv($name);
        $previous[$name] = $current === false ? null : $current;
        putenv($name . '=' . $value);
    }

    try {
        return runCommand($command, $cwd, $capture);
    } finally {
        foreach ($previous as $name => $value) {
            if ($value === null) {
                putenv($name);
            } else {
                putenv($name . '=' . $value);
            }
        }
    }
}

function stripCommandSubstitutionNewlines(string $value): string
{
    return rtrim($value, "\n");
}

function shellEscapeForPrintfQ(string $value): string
{
    if ($value === '') {
        return "''";
    }

    if (preg_match('/^[a-zA-Z0-9_@%+=:,\.\/-]+$/D', $value) === 1) {
        return $value;
    }

    return preg_replace_callback(
        '/[^a-zA-Z0-9_@%+=:,\.\/-]/',
        static fn(array $match): string => '\\' . $match[0],
        $value
    ) ?? $value;
}

$mode = $argv[1] ?? '';
$packageDir = $argv[2] ?? '';

if ($mode !== '--dry-run' && $mode !== '--publish') {
    failWithStatus('usage: bash scripts/plugin-npm-publish.sh [--dry-run|--publish] <package-dir>', 2);
}

if ($packageDir === '') {
    failWithStatus('missing package dir', 2);
}

$packageNameCommand = [
    'node',
    '-e',
    'const pkg = require(require("node:path").resolve(process.argv[1], "package.json")); console.log(pkg.name)',
    $packageDir,
];
[$packageNameOutput, $packageNameError, $packageNameStatus] = runCommand($packageNameCommand, null, true);
if ($packageNameError !== '') {
    fwrite(STDERR, $packageNameError);
}
if ($packageNameStatus !== 0) {
    exit($packageNameStatus);
}
$packageName = stripCommandSubstitutionNewlines($packageNameOutput);

$packageVersionCommand = [
    'node',
    '-e',
    'const pkg = require(require("node:path").resolve(process.argv[1], "package.json")); console.log(pkg.version)',
    $packageDir,
];
[$packageVersionOutput, $packageVersionError, $packageVersionStatus] = runCommand($packageVersionCommand, null, true);
if ($packageVersionError !== '') {
    fwrite(STDERR, $packageVersionError);
}
if ($packageVersionStatus !== 0) {
    exit($packageVersionStatus);
}
$packageVersion = stripCommandSubstitutionNewlines($packageVersionOutput);

[$currentBetaOutput] = runCommand(['npm', 'view', $packageName, 'dist-tags.beta'], null, true);
$currentBetaVersion = stripCommandSubstitutionNewlines($currentBetaOutput);

$planScript = <<<'JS'
import {
  resolveNpmDistTagMirrorAuth,
  resolveNpmPublishPlan,
  shouldRequireNpmDistTagMirrorAuth,
} from "./scripts/lib/npm-publish-plan.mjs";

const plan = resolveNpmPublishPlan(
  process.env.PACKAGE_VERSION ?? "",
  process.env.CURRENT_BETA_VERSION,
);
const auth = resolveNpmDistTagMirrorAuth({
  nodeAuthToken: process.env.NODE_AUTH_TOKEN,
  npmToken: process.env.NPM_TOKEN,
});
const shouldRequireMirrorAuth = shouldRequireNpmDistTagMirrorAuth({
  mode: process.env.PUBLISH_MODE === "--publish" ? "--publish" : "--dry-run",
  mirrorDistTags: plan.mirrorDistTags,
  hasAuth: auth.hasAuth,
});
console.log(plan.channel);
console.log(plan.publishTag);
console.log(plan.mirrorDistTags.join(","));
console.log(auth.source);
console.log(shouldRequireMirrorAuth ? "required" : "optional");
JS;

[$planOutput, $planError, $planStatus] = runWithEnvironment(
    ['node', '--input-type=module', '-e', $planScript],
    [
        'PACKAGE_VERSION' => $packageVersion,
        'CURRENT_BETA_VERSION' => $currentBetaVersion,
        'PUBLISH_MODE' => $mode,
    ],
    null,
    true
);

if ($planError !== '') {
    fwrite(STDERR, $planError);
}
if ($planStatus !== 0) {
    exit($planStatus);
}

$planLines = explode("\n", stripCommandSubstitutionNewlines($planOutput));
$releaseChannel = $planLines[0] ?? '';
$publishTag = $planLines[1] ?? '';
$mirrorDistTagsCsv = $planLines[2] ?? '';
$mirrorAuthSource = $planLines[3] ?? '';
$mirrorAuthRequirement = $planLines[4] ?? '';

if ($mirrorAuthSource === '') {
    $mirrorAuthSource = 'none';
}
if ($mirrorAuthRequirement === '') {
    $mirrorAuthRequirement = 'optional';
}

$publishCommand = ['npm', 'publish', '--access', 'public', '--tag', $publishTag, '--provenance'];

writeLine("Resolved package dir: {$packageDir}");
writeLine("Resolved package name: {$packageName}");
writeLine("Resolved package version: {$packageVersion}");
writeLine('Current beta dist-tag: ' . ($currentBetaVersion !== '' ? $currentBetaVersion : '<missing>'));
writeLine("Resolved release channel: {$releaseChannel}");
writeLine("Resolved publish tag: {$publishTag}");
writeLine('Resolved mirror dist-tags: ' . ($mirrorDistTagsCsv !== '' ? $mirrorDistTagsCsv : '<none>'));
writeLine('Publish auth: GitHub OIDC trusted publishing');
writeLine("Mirror dist-tag auth source: {$mirrorAuthSource}");
writeLine("Mirror dist-tag auth requirement: {$mirrorAuthRequirement}");

$mirrorAuthToken = '';
if ($mirrorAuthSource === 'node-auth-token') {
    $token = getenv('NODE_AUTH_TOKEN');
    $mirrorAuthToken = $token === false ? '' : $token;
} elseif ($mirrorAuthSource === 'npm-token') {
    $token = getenv('NPM_TOKEN');
    $mirrorAuthToken = $token === false ? '' : $token;
}

if ($mirrorAuthRequirement === 'required' && $mirrorAuthToken === '') {
    failWithStatus(
        'npm dist-tag mirroring requires explicit npm auth via NODE_AUTH_TOKEN or NPM_TOKEN.' . PHP_EOL .
        'Refusing publish before npm latest/beta promotion can diverge.',
        1
    );
}

fwrite(STDOUT, 'Publish command:');
foreach (array_slice($publishCommand, 1) as $argument) {
    fwrite(STDOUT, ' ' . shellEscapeForPrintfQ($argument));
}
fwrite(STDOUT, PHP_EOL);

if ($mode === '--dry-run') {
    exit(0);
}

[$publishOutput, $publishError, $publishStatus] = runCommand($publishCommand, $packageDir, false);
if ($publishStatus !== 0) {
    exit($publishStatus);
}

if ($mirrorDistTagsCsv !== '') {
    $mirrorUserConfig = tempnam(sys_get_temp_dir(), 'tmp.');
    if ($mirrorUserConfig === false) {
        failWithStatus('Failed to create temporary npm user config.', 1);
    }

    try {
        if (!chmod($mirrorUserConfig, 0600)) {
            failWithStatus('Failed to set permissions on temporary npm user config.', 1);
        }

        $configContents = "//registry.npmjs.org/:_authToken={$mirrorAuthToken}" . PHP_EOL;
        if (file_put_contents($mirrorUserConfig, $configContents) === false) {
            failWithStatus('Failed to write temporary npm user config.', 1);
        }

        foreach (explode(',', $mirrorDistTagsCsv) as $distTag) {
            if ($distTag === '') {
                continue;
            }

            writeLine("Mirroring {$packageName}@{$packageVersion} onto dist-tag {$distTag}");
            [, $mirrorError, $mirrorStatus] = runWithEnvironment(
                [
                    'npm',
                    'dist-tag',
                    'add',
                    $packageName . '@' . $packageVersion,
                    $distTag,
                ],
                ['NPM_CONFIG_USERCONFIG' => $mirrorUserConfig],
                $packageDir,
                false
            );

            if ($mirrorStatus !== 0) {
                exit($mirrorStatus);
            }
        }
    } finally {
        if (is_file($mirrorUserConfig)) {
            unlink($mirrorUserConfig);
        }
    }
}
