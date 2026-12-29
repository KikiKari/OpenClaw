<?php
// abstraction-provenance: {"artifact_sha256": "694400897d3404586c5a7ff62d133f32b66e8248b4d6f2a34b0d4aef0813897c", "source_sha256": "c28e85cfc52b92ed64eb8e20b072fd218cfe0e1ab0787781c1a9abd3355c3514", "target_language": "php"}
// extension-test-plan.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/extension-test-plan.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

use function array_filter;
use function array_map;
use function array_merge;
use function array_unique;
use function array_values;
use function count;
use function file_exists;
use function implode;
use function is_int;
use function json_decode;
use function max;
use function min;
use function mkdir;
use function pathinfo;
use function preg_match;
use function realpath;
use function rsort;
use function sort;
use function sprintf;
use function str_replace;
use function strlen;
use function strpos;
use function substr;
use function usort;

// Simulated imports from other files (these would normally be in separate files)
// Since we cannot import actual files, we define stubs or inline logic where possible.

// Simulated channelTestRoots
const CHANNEL_TEST_ROOTS = [
    'plugins/channels',
    'plugins/channel',
];

// Helper functions to simulate the extension checkers
function isAcpxExtensionRoot(string $root): bool
{
    return strpos($root, 'acpx') !== false;
}

function isBlueBubblesExtensionRoot(string $root): bool
{
    return strpos($root, 'bluebubbles') !== false;
}

function isDiffsExtensionRoot(string $root): bool
{
    return strpos($root, 'diffs') !== false;
}

function isFeishuExtensionRoot(string $root): bool
{
    return strpos($root, 'feishu') !== false;
}

function isIrcExtensionRoot(string $root): bool
{
    return strpos($root, 'irc') !== false;
}

function isMatrixExtensionRoot(string $root): bool
{
    return strpos($root, 'matrix') !== false;
}

function isMattermostExtensionRoot(string $root): bool
{
    return strpos($root, 'mattermost') !== false;
}

function isMemoryExtensionRoot(string $root): bool
{
    return strpos($root, 'memory') !== false;
}

function isMessagingExtensionRoot(string $root): bool
{
    return strpos($root, 'messaging') !== false;
}

function isMsTeamsExtensionRoot(string $root): bool
{
    return strpos($root, 'msteams') !== false;
}

function isProviderExtensionRoot(string $root): bool
{
    return strpos($root, 'provider') !== false;
}

function isTelegramExtensionRoot(string $root): bool
{
    return strpos($root, 'telegram') !== false;
}

function isVoiceCallExtensionRoot(string $root): bool
{
    return strpos($root, 'voice-call') !== false;
}

function isWhatsAppExtensionRoot(string $root): bool
{
    return strpos($root, 'whatsapp') !== false;
}

function isZaloExtensionRoot(string $root): bool
{
    return strpos($root, 'zalo') !== false;
}

// Simulated bundled-plugin-paths
const BUNDLED_PLUGIN_PATH_PREFIX = 'plugins/';
const BUNDLED_PLUGIN_ROOT_DIR = 'plugins';

// Simulated changed-extensions
function listAvailableExtensionIds(): array
{
    // Placeholder: list of known extension directories
    $pluginsDir = __DIR__ . '/../../plugins';
    if (!is_dir($pluginsDir)) {
        return [];
    }

    $extensions = [];
    $dir = opendir($pluginsDir);
    while (($entry = readdir($dir)) !== false) {
        if ($entry === '.' || $entry === '..') {
            continue;
        }
        $path = $pluginsDir . '/' . $entry;
        if (is_dir($path) && file_exists($path . '/package.json')) {
            $extensions[] = $entry;
        }
    }
    closedir($dir);

    sort($extensions);
    return $extensions;
}

// Constants
const DEFAULT_EXTENSION_TEST_SHARD_COUNT = 6;

function normalizeRelative(string $inputPath): string
{
    return str_replace(DIRECTORY_SEPARATOR, '/', $inputPath);
}

function countTestFiles(string $rootPath): int
{
    $total = 0;
    $stack = [$rootPath];

    while (count($stack) > 0) {
        $current = array_pop($stack);
        if (!$current || !file_exists($current)) {
            continue;
        }

        $entries = scandir($current);
        if ($entries === false) {
            continue;
        }

        foreach ($entries as $entry) {
            if ($entry === '.' || $entry === '..') {
                continue;
            }

            $fullPath = $current . DIRECTORY_SEPARATOR . $entry;
            if (is_dir($fullPath)) {
                if ($entry === 'node_modules' || $entry === 'dist') {
                    continue;
                }
                $stack[] = $fullPath;
                continue;
            }

            if (is_file($fullPath) && (str_ends_with($entry, '.test.ts') || str_ends_with($entry, '.test.tsx'))) {
                $total += 1;
            }
        }
    }

    return $total;
}

function resolveExtensionDirectory(?string $targetArg, string $cwd = __DIR__): string
{
    $repoRoot = realpath($cwd . '/../../');

    if ($targetArg !== null) {
        $asGiven = realpath($cwd . DIRECTORY_SEPARATOR . $targetArg);
        if ($asGiven !== false && file_exists($asGiven . '/package.json')) {
            return $asGiven;
        }

        $byName = $repoRoot . DIRECTORY_SEPARATOR . BUNDLED_PLUGIN_ROOT_DIR . DIRECTORY_SEPARATOR . $targetArg;
        if (file_exists($byName . '/package.json')) {
            return $byName;
        }

        throw new \Exception(
            sprintf(
                'Unknown extension target "%s". Use a plugin name like "slack" or a path inside the bundled plugin workspace tree.',
                $targetArg
            )
        );
    }

    $current = $cwd;
    while (true) {
        $rel = normalizeRelative(substr($current, strlen($repoRoot) + 1));
        if (strpos($rel, BUNDLED_PLUGIN_PATH_PREFIX) === 0 && file_exists($current . '/package.json')) {
            return $current;
        }

        $parent = dirname($current);
        if ($parent === $current) {
            break;
        }
        $current = $parent;
    }

    throw new \Exception(
        'No extension target provided, and current working directory is not inside the bundled plugin workspace tree.'
    );
}

function resolveExtensionTestPlan(array $params = []): array
{
    $cwd = $params['cwd'] ?? __DIR__;
    $targetArg = $params['targetArg'] ?? null;
    $extensionDir = resolveExtensionDirectory($targetArg, $cwd);
    $extensionId = basename($extensionDir);
    $relativeExtensionDir = normalizeRelative(substr($extensionDir, strlen(realpath($cwd . '/../../')) + 1));

    $roots = [$relativeExtensionDir];

    $usesChannelConfig = in_array($relativeExtensionDir, CHANNEL_TEST_ROOTS, true);
    $usesAcpxConfig = $usesChannelConfig ? false : isAcpxExtensionRoot($relativeExtensionDir);
    $usesDiffsConfig = $usesAcpxConfig ? false : isDiffsExtensionRoot($relativeExtensionDir);
    $usesBlueBubblesConfig = $usesDiffsConfig ? false : isBlueBubblesExtensionRoot($relativeExtensionDir);
    $usesFeishuConfig = $usesBlueBubblesConfig ? false : isFeishuExtensionRoot($relativeExtensionDir);
    $usesIrcConfig = $usesFeishuConfig ? false : isIrcExtensionRoot($relativeExtensionDir);
    $usesMattermostConfig = $usesIrcConfig ? false : isMattermostExtensionRoot($relativeExtensionDir);
    $usesTelegramConfig = $usesMattermostConfig ? false : isTelegramExtensionRoot($relativeExtensionDir);
    $usesVoiceCallConfig = $usesTelegramConfig ? false : isVoiceCallExtensionRoot($relativeExtensionDir);
    $usesWhatsAppConfig = $usesVoiceCallConfig ? false : isWhatsAppExtensionRoot($relativeExtensionDir);
    $usesZaloConfig = $usesWhatsAppConfig ? false : isZaloExtensionRoot($relativeExtensionDir);
    $usesMatrixConfig = $usesZaloConfig ? false : isMatrixExtensionRoot($relativeExtensionDir);
    $usesMemoryConfig = $usesMatrixConfig ? false : isMemoryExtensionRoot($relativeExtensionDir);
    $usesMsTeamsConfig = $usesMemoryConfig ? false : isMsTeamsExtensionRoot($relativeExtensionDir);
    $usesMessagingConfig = $usesMsTeamsConfig ? false : isMessagingExtensionRoot($relativeExtensionDir);
    $usesProviderConfig = $usesMessagingConfig ? false : isProviderExtensionRoot($relativeExtensionDir);

    $config = $usesChannelConfig
        ? 'test/vitest/vitest.extension-channels.config.ts'
        : $usesAcpxConfig
            ? 'test/vitest/vitest.extension-acpx.config.ts'
            : $usesDiffsConfig
                ? 'test/vitest/vitest.extension-diffs.config.ts'
                : $usesBlueBubblesConfig
                    ? 'test/vitest/vitest.extension-bluebubbles.config.ts'
                    : $usesFeishuConfig
                        ? 'test/vitest/vitest.extension-feishu.config.ts'
                        : $usesIrcConfig
                            ? 'test/vitest/vitest.extension-irc.config.ts'
                            : $usesMattermostConfig
                                ? 'test/vitest/vitest.extension-mattermost.config.ts'
                                : $usesMatrixConfig
                                    ? 'test/vitest/vitest.extension-matrix.config.ts'
                                    : $usesTelegramConfig
                                        ? 'test/vitest/vitest.extension-telegram.config.ts'
                                        : $usesVoiceCallConfig
                                            ? 'test/vitest/vitest.extension-voice-call.config.ts'
                                            : $usesWhatsAppConfig
                                                ? 'test/vitest/vitest.extension-whatsapp.config.ts'
                                                : $usesZaloConfig
                                                    ? 'test/vitest/vitest.extension-zalo.config.ts'
                                                    : $usesMemoryConfig
                                                        ? 'test/vitest/vitest.extension-memory.config.ts'
                                                        : $usesMsTeamsConfig
                                                            ? 'test/vitest/vitest.extension-msteams.config.ts'
                                                            : $usesMessagingConfig
                                                                ? 'test/vitest/vitest.extension-messaging.config.ts'
                                                                : $usesProviderConfig
                                                                    ? 'test/vitest/vitest.extension-providers.config.ts'
                                                                    : 'test/vitest/vitest.extensions.config.ts';

    $repoRoot = realpath($cwd . '/../../');
    $testFileCount = array_sum(array_map(
        fn($root) => countTestFiles($repoRoot . DIRECTORY_SEPARATOR . $root),
        $roots
    ));

    return [
        'config' => $config,
        'extensionDir' => $relativeExtensionDir,
        'extensionId' => $extensionId,
        'hasTests' => $testFileCount > 0,
        'roots' => $roots,
        'testFileCount' => $testFileCount,
    ];
}

function mergeTestPlans(array $plans): array
{
    $groupsByConfig = [];

    foreach ($plans as $plan) {
        $config = $plan['config'];
        if (!isset($groupsByConfig[$config])) {
            $groupsByConfig[$config] = [
                'config' => $config,
                'extensionIds' => [],
                'roots' => [],
                'testFileCount' => 0,
            ];
        }

        $current = &$groupsByConfig[$config];
        $current['extensionIds'][] = $plan['extensionId'];
        $current['roots'] = array_merge($current['roots'], $plan['roots']);
        $current['testFileCount'] += $plan['testFileCount'];
    }

    $planGroups = array_values($groupsByConfig);
    usort($planGroups, function ($left, $right) {
        return strcmp($left['config'], $right['config']);
    });

    foreach ($planGroups as &$group) {
        sort($group['extensionIds']);
        $group['roots'] = array_values(array_unique($group['roots']));
    }

    $extensionIds = array_column($plans, 'extensionId');
    sort($extensionIds);

    return [
        'extensionCount' => count($plans),
        'extensionIds' => $extensionIds,
        'hasTests' => count($plans) > 0,
        'planGroups' => $planGroups,
        'testFileCount' => array_sum(array_column($plans, 'testFileCount')),
    ];
}

function resolveExtensionBatchPlan(array $params = []): array
{
    $cwd = $params['cwd'] ?? __DIR__;
    $extensionIds = $params['extensionIds'] ?? listAvailableExtensionIds();
    $plans = array_filter(
        array_map(
            fn($extensionId) => resolveExtensionTestPlan(['cwd' => $cwd, 'targetArg' => $extensionId]),
            $extensionIds
        ),
        fn($plan) => $plan['hasTests']
    );

    return mergeTestPlans($plans);
}

function pickLeastLoadedShard(array $shards): int
{
    $bestIndex = -1;

    foreach ($shards as $index => $shard) {
        if ($bestIndex === -1) {
            $bestIndex = $index;
            continue;
        }

        $best = $shards[$bestIndex];
        if ($shard['testFileCount'] !== $best['testFileCount']) {
            if ($shard['testFileCount'] < $best['testFileCount']) {
                $bestIndex = $index;
            }
            continue;
        }

        if ($shard['plans'] !== $best['plans']) {
            if (count($shard['plans']) < count($best['plans'])) {
                $bestIndex = $index;
            }
            continue;
        }

        if ($index < $bestIndex) {
            $bestIndex = $index;
        }
    }

    return $bestIndex;
}

function createExtensionTestShards(array $params = []): array
{
    $cwd = $params['cwd'] ?? __DIR__;
    $extensionIds = $params['extensionIds'] ?? listAvailableExtensionIds();
    $shardCount = $params['shardCount'] ?? DEFAULT_EXTENSION_TEST_SHARD_COUNT;
    $shardCount = max(1, (int)$shardCount);

    $plans = array_filter(
        array_map(
            fn($extensionId) => resolveExtensionTestPlan(['cwd' => $cwd, 'targetArg' => $extensionId]),
            $extensionIds
        ),
        fn($plan) => $plan['hasTests']
    );

    usort($plans, function ($left, $right) {
        if ($left['testFileCount'] !== $right['testFileCount']) {
            return $right['testFileCount'] - $left['testFileCount'];
        }
        return strcmp($left['extensionId'], $right['extensionId']);
    });

    $effectiveShardCount = min($shardCount, max(1, count($plans)));
    $shards = array_fill(0, $effectiveShardCount, [
        'plans' => [],
        'testFileCount' => 0,
    ]);

    foreach ($plans as $plan) {
        $targetIndex = pickLeastLoadedShard($shards);
        $shards[$targetIndex]['plans'][] = $plan;
        $shards[$targetIndex]['testFileCount'] += $plan['testFileCount'];
    }

    $result = array_filter(
        array_map(
            function ($shard, $index) {
                $merged = mergeTestPlans($shard['plans']);
                return [
                    'index' => $index,
                    'checkName' => 'checks-node-extensions-shard-' . ($index + 1),
                    ...$merged,
                ];
            },
            $shards,
            array_keys($shards)
        ),
        fn($shard) => $shard['hasTests']
    );

    return array_values($result);
}
