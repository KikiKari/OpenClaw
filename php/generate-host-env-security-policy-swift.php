<?php
// abstraction-provenance: {"artifact_sha256": "08c5ae07c21cca45ea9e6feaa4b1c29808e6e6aa754e565ce24a26431dce82af", "source_sha256": "f6c7bd2581ab63fdb19f7caaff8e9c362e279303a47e4efe1873b2e652a7fbc8", "target_language": "php"}
// generate-host-env-security-policy-swift.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/generate-host-env-security-policy-swift.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
$args = array_slice($argv, 1);
$checkOnly = in_array('--check', $args, true);
$writeMode = in_array('--write', $args, true) || !$checkOnly;

if ($checkOnly && in_array('--write', $args, true)) {
    fwrite(STDERR, "Use either --check or --write, not both.\n");
    exit(1);
}

$here = __DIR__;
$repoRoot = dirname($here);
$policyPath = $repoRoot . DIRECTORY_SEPARATOR . 'src' . DIRECTORY_SEPARATOR . 'infra' . DIRECTORY_SEPARATOR . 'host-env-security-policy.json';
$outputPath = $repoRoot . DIRECTORY_SEPARATOR . 'apps' . DIRECTORY_SEPARATOR . 'macos' . DIRECTORY_SEPARATOR . 'Sources' . DIRECTORY_SEPARATOR . 'OpenClaw' . DIRECTORY_SEPARATOR . 'HostEnvSecurityPolicy.generated.swift';

$rawPolicy = json_decode(file_get_contents($policyPath), true, 512, JSON_THROW_ON_ERROR);

$policy = [
    'blockedInheritedKeys' => $rawPolicy['blockedInheritedKeys'],
    'blockedInheritedPrefixes' => $rawPolicy['blockedInheritedPrefixes'],
    'blockedKeys' => $rawPolicy['blockedKeys'],
    'blockedOverrideKeys' => $rawPolicy['blockedOverrideKeys'] ?? [],
    'blockedOverridePrefixes' => $rawPolicy['blockedOverridePrefixes'] ?? [],
    'blockedPrefixes' => $rawPolicy['blockedPrefixes'],
];

$renderSwiftStringArray = static function (array $items): string {
    return implode(",\n", array_map(
        static fn ($item): string => '        "' . $item . '"',
        $items
    ));
};

$generated = "// Generated file. Do not edit directly.
// Source: src/infra/host-env-security-policy.json
// Regenerate: node scripts/generate-host-env-security-policy-swift.mjs --write

import Foundation

enum HostEnvSecurityPolicy {
    static let blockedInheritedKeys: Set<String> = [
" . $renderSwiftStringArray($policy['blockedInheritedKeys']) . "
    ]

    static let blockedInheritedPrefixes: [String] = [
" . $renderSwiftStringArray($policy['blockedInheritedPrefixes']) . "
    ]

    static let blockedKeys: Set<String> = [
" . $renderSwiftStringArray($policy['blockedKeys']) . "
    ]

    static let blockedOverrideKeys: Set<String> = [
" . $renderSwiftStringArray($policy['blockedOverrideKeys']) . "
    ]

    static let blockedOverridePrefixes: [String] = [
" . $renderSwiftStringArray($policy['blockedOverridePrefixes']) . "
    ]

    static let blockedPrefixes: [String] = [
" . $renderSwiftStringArray($policy['blockedPrefixes']) . "
    ]
}
";

$current = file_exists($outputPath) ? file_get_contents($outputPath) : null;
$relativeOutputPath = substr($outputPath, strlen($repoRoot) + 1);

if ($checkOnly) {
    if ($current === $generated) {
        echo "OK {$relativeOutputPath}\n";
        exit(0);
    }

    fwrite(
        STDERR,
        "Out of date {$relativeOutputPath}.\nRun: node scripts/generate-host-env-security-policy-swift.mjs --write\n"
    );
    exit(1);
}

if ($writeMode) {
    if ($current !== $generated) {
        file_put_contents($outputPath, $generated);
    }
    echo "Wrote {$relativeOutputPath}\n";
}
