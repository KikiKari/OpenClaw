<?php
// abstraction-provenance: {"artifact_sha256": "68ad23d540f52785898b182da0bb043ae7a63ebfe10d26d65c8848a948290474", "source_sha256": "e3a70dc12204181e113d6bd10329e4a0d699a4c3922e73906b5348e1fc3fd07a", "target_language": "php"}
// check-no-raw-channel-fetch.mjs — portiert nach php
// Quelle: javascript, Manager: check-no-raw-channel-fetch.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

$sourceRoots = ['src/channels', 'src/routing', 'src/line', 'extensions'];

$allowedRawFetchCallsites = [
    ['bluebubbles', 'src/test-harness.ts', 128],
    ['bluebubbles', 'src/types.ts', 181],
    ['browser', 'src/browser/cdp.helpers.ts', 268],
    ['browser', 'src/browser/client-fetch.ts', 192],
    ['browser', 'src/browser/test-fetch.ts', 24],
    ['browser', 'src/browser/test-fetch.ts', 27],
    ['chutes', 'models.ts', 535],
    ['chutes', 'models.ts', 542],
    ['discord', 'src/monitor/gateway-plugin.ts', 322],
    ['discord', 'src/monitor/gateway-plugin.ts', 360],
    ['discord', 'src/voice-message.ts', 298],
    ['discord', 'src/voice-message.ts', 333],
    ['elevenlabs', 'speech-provider.ts', 295],
    ['elevenlabs', 'tts.ts', 116],
    ['feishu', 'src/monitor.webhook.test-helpers.ts', 25],
    ['github-copilot', 'login.ts', 48],
    ['github-copilot', 'login.ts', 80],
    ['googlechat', 'src/auth.ts', 83],
    ['huggingface', 'models.ts', 142],
    ['kilocode', 'provider-models.ts', 130],
    ['matrix', 'src/matrix/sdk/transport.ts', 112],
    ['microsoft-foundry', 'onboard.ts', 479],
    ['microsoft', 'speech-provider.ts', 132],
    ['minimax', 'oauth.ts', 66],
    ['minimax', 'oauth.ts', 107],
    ['minimax', 'tts.ts', 52],
    ['msteams', 'src/graph.ts', 47],
    ['msteams', 'src/sdk.ts', 329],
    ['msteams', 'src/sdk.ts', 370],
    ['ollama', 'src/stream.ts', 649],
    ['openai', 'tts.ts', 133],
    ['qa-channel', 'src/bus-client.ts', 41],
    ['qa-channel', 'src/bus-client.ts', 221],
    ['qa-lab', 'src/docker-up.runtime.ts', 274],
    ['qa-lab', 'src/gateway-child.ts', 489],
    ['qa-lab', 'src/suite.ts', 330],
    ['qa-lab', 'src/suite.ts', 341],
    ['qa-lab', 'web/src/app.ts', 15],
    ['qa-lab', 'web/src/app.ts', 23],
    ['qa-lab', 'web/src/app.ts', 31],
    ['qqbot', 'src/api.ts', 102],
    ['qqbot', 'src/api.ts', 237],
    ['qqbot', 'src/stt.ts', 81],
    ['qqbot', 'src/tools/channel.ts', 180],
    ['qqbot', 'src/utils/audio-convert.ts', 377],
    ['signal', 'src/install-signal-cli.ts', 224],
    ['slack', 'src/monitor/media.ts', 96],
    ['slack', 'src/monitor/media.ts', 115],
    ['slack', 'src/monitor/media.ts', 120],
    ['tlon', 'src/tlon-api.ts', 185],
    ['tlon', 'src/tlon-api.ts', 235],
    ['tlon', 'src/tlon-api.ts', 289],
    ['venice', 'models.ts', 552],
    ['vercel-ai-gateway', 'models.ts', 181],
    ['voice-call', 'src/providers/twilio/api.ts', 23],
];

function bundledPluginCallsite(string $plugin, string $path, int $line): string
{
    return 'extensions/' . $plugin . '/' . ltrim(str_replace('\\', '/', $path), '/') . ':' . $line;
}

/**
 * Tokenizes enough JavaScript and TypeScript syntax to locate call expressions
 * while ignoring comments and quoted strings.
 *
 * @return array<int, array{value: string, line: int, type: string}>
 */
function tokenizeSource(string $content): array
{
    $tokens = [];
    $length = strlen($content);
    $line = 1;
    $i = 0;

    while ($i < $length) {
        $char = $content[$i];

        if ($char === "\n") {
            $line++;
            $i++;
            continue;
        }

        if (ctype_space($char)) {
            $i++;
            continue;
        }

        if ($char === '/' && $i + 1 < $length && $content[$i + 1] === '/') {
            $i += 2;
            while ($i < $length && $content[$i] !== "\n") {
                $i++;
            }
            continue;
        }

        if ($char === '/' && $i + 1 < $length && $content[$i + 1] === '*') {
            $i += 2;
            while ($i < $length) {
                if ($content[$i] === "\n") {
                    $line++;
                }
                if ($content[$i] === '*' && $i + 1 < $length && $content[$i + 1] === '/') {
                    $i += 2;
                    break;
                }
                $i++;
            }
            continue;
        }

        if ($char === '"' || $char === "'") {
            $quote = $char;
            $i++;
            while ($i < $length) {
                if ($content[$i] === "\\") {
                    if ($i + 1 < $length && $content[$i + 1] === "\n") {
                        $line++;
                    }
                    $i += 2;
                    continue;
                }
                if ($content[$i] === "\n") {
                    $line++;
                }
                if ($content[$i] === $quote) {
                    $i++;
                    break;
                }
                $i++;
            }
            continue;
        }

        if ($char === '`') {
            $i++;
            while ($i < $length) {
                if ($content[$i] === "\\") {
                    $i += 2;
                    continue;
                }
                if ($content[$i] === "\n") {
                    $line++;
                }
                if ($content[$i] === '`') {
                    $i++;
                    break;
                }
                $i++;
            }
            continue;
        }

        if (preg_match('/[A-Za-z_$]/', $char) === 1) {
            $start = $i++;
            while ($i < $length && preg_match('/[A-Za-z0-9_$]/', $content[$i]) === 1) {
                $i++;
            }
            $tokens[] = [
                'value' => substr($content, $start, $i - $start),
                'line' => $line,
                'type' => 'identifier',
            ];
            continue;
        }

        if ($char === '?' && $i + 1 < $length && $content[$i + 1] === '.') {
            $tokens[] = ['value' => '?.', 'line' => $line, 'type' => 'punctuation'];
            $i += 2;
            continue;
        }

        $tokens[] = ['value' => $char, 'line' => $line, 'type' => 'punctuation'];
        $i++;
    }

    return $tokens;
}

/**
 * @return array<int, int> Unique source line numbers containing raw fetch calls.
 */
function findRawFetchCallLines(string $content, string $fileName = 'source.ts'): array
{
    $tokens = tokenizeSource($content);
    $count = count($tokens);
    $lines = [];

    for ($i = 0; $i < $count; $i++) {
        if ($tokens[$i]['value'] !== 'fetch' || $tokens[$i]['type'] !== 'identifier') {
            continue;
        }

        $previous = $i > 0 ? $tokens[$i - 1]['value'] : null;
        $isGlobalThisFetch = $i >= 2
            && $tokens[$i - 1]['value'] === '.'
            && $tokens[$i - 2]['value'] === 'globalThis';

        if (!$isGlobalThisFetch && ($previous === '.' || $previous === '?.')) {
            continue;
        }

        $end = $i + 1;
        while ($end < $count && $tokens[$end]['value'] === '!') {
            $end++;
        }

        if ($isGlobalThisFetch) {
            $end = $i + 1;
        }

        if ($end < $count && $tokens[$end]['value'] === '(') {
            $lines[$tokens[$i]['line']] = true;
            continue;
        }

        // Support parenthesized callees such as (fetch)() and (globalThis.fetch)().
        $close = $end;
        if ($close < $count && $tokens[$close]['value'] === ')') {
            $open = $i - 1;
            if ($open >= 0 && $tokens[$open]['value'] === '(') {
                $after = $close + 1;
                while ($after < $count && $tokens[$after]['value'] === '!') {
                    $after++;
                }
                if ($after < $count && $tokens[$after]['value'] === '(') {
                    $lines[$tokens[$i]['line']] = true;
                }
            }
        }
    }

    $result = array_keys($lines);
    sort($result, SORT_NUMERIC);
    return $result;
}

/**
 * @return array<int, string>
 */
function sourceFiles(string $root): array
{
    if (!is_dir($root)) {
        return [];
    }

    $extensions = ['ts', 'tsx', 'js', 'jsx', 'mts', 'cts', 'mjs', 'cjs'];
    $files = [];
    $iterator = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS)
    );

    foreach ($iterator as $file) {
        if (!$file->isFile()) {
            continue;
        }

        $path = $file->getPathname();
        if (preg_match('~(?:^|[/\\\\])(?:node_modules|\.git|dist|build)(?:[/\\\\]|$)~', $path) === 1) {
            continue;
        }

        if (in_array(strtolower($file->getExtension()), $extensions, true)) {
            $files[] = $path;
        }
    }

    sort($files, SORT_STRING);
    return $files;
}

function main(): int
{
    global $sourceRoots, $allowedRawFetchCallsites;

    $root = getcwd();
    if ($root === false) {
        fwrite(STDERR, "Unable to determine the current working directory.\n");
        return 1;
    }

    $allowlist = [];
    foreach ($allowedRawFetchCallsites as [$plugin, $path, $line]) {
        $allowlist[bundledPluginCallsite($plugin, $path, $line)] = true;
    }

    $violations = [];
    foreach ($sourceRoots as $sourceRoot) {
        foreach (sourceFiles($root . DIRECTORY_SEPARATOR . $sourceRoot) as $file) {
            $content = file_get_contents($file);
            if ($content === false) {
                continue;
            }

            $relativePath = ltrim(substr($file, strlen($root)), DIRECTORY_SEPARATOR);
            $relativePath = str_replace('\\', '/', $relativePath);

            foreach (findRawFetchCallLines($content, $relativePath) as $line) {
                $callsite = $relativePath . ':' . $line;
                if (!isset($allowlist[$callsite])) {
                    $violations[] = $callsite;
                }
            }
        }
    }

    if ($violations === []) {
        return 0;
    }

    fwrite(STDERR, "Found raw fetch() usage in channel/plugin runtime sources outside allowlist:\n");
    foreach ($violations as $violation) {
        fwrite(STDERR, "  {$violation}\n");
    }
    fwrite(STDERR, "Use fetchWithSsrFGuard() or existing channel/plugin SDK wrappers for network calls.\n");
    return 1;
}

$scriptPath = isset($_SERVER['SCRIPT_FILENAME']) ? realpath($_SERVER['SCRIPT_FILENAME']) : false;
$currentPath = realpath(__FILE__);
if (PHP_SAPI === 'cli' && $scriptPath !== false && $currentPath !== false && $scriptPath === $currentPath) {
    exit(main());
}
