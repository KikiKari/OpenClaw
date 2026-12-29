<?php
// abstraction-provenance: {"artifact_sha256": "2e48e2ba66654f03bbbdaea25d349f0704ee10ba1b891d7cf13406e9ccc8ee8b", "source_sha256": "7d9c583822b7f56d89ce608cb8d469719c8a0d1dda7229ea2e4bbf717e511afe", "target_language": "php"}
// run.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/install-sh-e2e/run.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
$scriptDir = __DIR__;
$verifyHelperPath = '/usr/local/install-sh-common/version-parse.sh';
if (!is_file($verifyHelperPath)) {
    $verifyHelperPath = $scriptDir . '/../install-sh-common/version-parse.sh';
}

$installUrl = getenv('OPENCLAW_INSTALL_URL') ?: 'https://openclaw.bot/install.sh';
$modelsMode = getenv('OPENCLAW_E2E_MODELS') ?: 'both';
$installTag = getenv('OPENCLAW_INSTALL_TAG') ?: 'latest';
$previousVersionOverride = getenv('OPENCLAW_INSTALL_E2E_PREVIOUS') ?: '';
$skipPrevious = getenv('OPENCLAW_INSTALL_E2E_SKIP_PREVIOUS') ?: '0';
$openaiApiKey = getenv('OPENAI_API_KEY') ?: '';
$anthropicApiKey = getenv('ANTHROPIC_API_KEY') ?: '';
$anthropicApiToken = getenv('ANTHROPIC_API_TOKEN') ?: '';
$home = getenv('HOME') ?: '';

function failScript(string $message, int $status = 1): void
{
    fwrite(STDERR, $message . PHP_EOL);
    exit($status);
}

function runCommand(array $command, bool $quiet = false, ?string $outputFile = null, bool $mergeOutput = false): array
{
    $descriptors = [
        0 => ['file', '/dev/null', 'r'],
        1 => $outputFile !== null ? ['file', $outputFile, 'w'] : ['pipe', 'w'],
        2 => $outputFile !== null && $mergeOutput
            ? ['file', $outputFile, 'a']
            : ($quiet ? ['pipe', 'w'] : ['pipe', 'w']),
    ];

    $process = proc_open($command, $descriptors, $pipes);
    if (!is_resource($process)) {
        throw new RuntimeException('unable to start command');
    }

    $stdout = '';
    $stderr = '';

    if ($outputFile === null) {
        $stdout = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
    }

    if (!($outputFile !== null && $mergeOutput)) {
        $stderr = stream_get_contents($pipes[2]);
        fclose($pipes[2]);
    }

    $status = proc_close($process);

    if (!$quiet && $outputFile === null) {
        if ($stdout !== '') {
            fwrite(STDOUT, $stdout);
        }
        if ($stderr !== '') {
            fwrite(STDERR, $stderr);
        }
    }

    return [$status, $stdout, $stderr];
}

function checkedCommand(array $command, bool $quiet = false, ?string $outputFile = null, bool $mergeOutput = false): string
{
    [$status, $stdout, $stderr] = runCommand($command, $quiet, $outputFile, $mergeOutput);
    if ($status !== 0) {
        if ($quiet && $stderr !== '') {
            fwrite(STDERR, $stderr);
        }
        exit($status);
    }
    return $stdout;
}

function quietNpm(string $helperPath, array $args): string
{
    $command = array_merge(
        ['bash', '-c', 'source "$1"; shift; quiet_npm "$@"', '_', $helperPath],
        $args
    );
    [$status, $stdout, $stderr] = runCommand($command, true);
    if ($status !== 0) {
        if ($stderr !== '') {
            fwrite(STDERR, $stderr);
        }
        exit($status);
    }
    return trim($stdout);
}

function extractOpenclawSemver(string $helperPath, string $value): string
{
    $command = ['bash', '-c', 'source "$1"; extract_openclaw_semver "$2"', '_', $helperPath, $value];
    [$status, $stdout, $stderr] = runCommand($command, true);
    if ($status !== 0) {
        if ($stderr !== '') {
            fwrite(STDERR, $stderr);
        }
        exit($status);
    }
    return trim($stdout);
}

function openclawArgs(array $args): array
{
    return array_merge(['openclaw'], $args);
}

function writePngLeftRedRightGreen(string $path): void
{
    $width = 96;
    $height = 64;
    $ihdr = pack('N2C5', $width, $height, 8, 2, 0, 0, 0);

    $raw = '';
    for ($y = 0; $y < $height; $y++) {
        $raw .= "\0";
        for ($x = 0; $x < $width; $x++) {
            $raw .= $x < $width / 2 ? "\xff\0\0" : "\0\xff\0";
        }
    }

    $chunk = static function (string $type, string $data): string {
        $body = $type . $data;
        return pack('N', strlen($data)) . $body . pack('N', crc32($body));
    };

    $png = "\x89PNG\r\n\x1a\n"
        . $chunk('IHDR', $ihdr)
        . $chunk('IDAT', gzcompress($raw, 9))
        . $chunk('IEND', '');

    if (file_put_contents($path, $png) === false) {
        throw new RuntimeException("could not write $path");
    }
}

function extractTrailingJsonObject(string $raw): array
{
    $trimmed = trim($raw);
    if ($trimmed === '') {
        throw new RuntimeException('agent output was empty');
    }

    $decoded = json_decode($trimmed, true);
    if (json_last_error() === JSON_ERROR_NONE && is_array($decoded)) {
        return $decoded;
    }

    for ($index = strrpos($trimmed, '{'); $index !== false; $index = strrpos(substr($trimmed, 0, $index), '{')) {
        $candidate = substr($trimmed, $index);
        $decoded = json_decode($candidate, true);
        if (json_last_error() === JSON_ERROR_NONE && is_array($decoded)) {
            return $decoded;
        }
    }

    throw new RuntimeException("could not extract JSON payload from agent output:\n$trimmed");
}

function runAgentTurn(string $profile, string $sessionId, string $prompt, string $outJson): void
{
    checkedCommand(
        openclawArgs([
            '--profile', $profile,
            'agent',
            '--local',
            '--session-id', $sessionId,
            '--message', $prompt,
            '--thinking', 'off',
            '--json',
        ]),
        true,
        $outJson,
        true
    );

    $raw = file_get_contents($outJson);
    if ($raw === false) {
        throw new RuntimeException("could not read $outJson");
    }
    $parsed = extractTrailingJsonObject($raw);
    file_put_contents($outJson, json_encode($parsed, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE) . PHP_EOL);
}

function payloadsFromJson(array $data): array
{
    if (isset($data['result']['payloads']) && is_array($data['result']['payloads'])) {
        return $data['result']['payloads'];
    }
    if (isset($data['payloads']) && is_array($data['payloads'])) {
        return $data['payloads'];
    }
    return [];
}

function readJsonFile(string $path): array
{
    $data = json_decode((string) file_get_contents($path), true);
    if (!is_array($data)) {
        throw new RuntimeException("invalid JSON in $path");
    }
    return $data;
}

function assertAgentJsonHasText(string $path): void
{
    $payloads = payloadsFromJson(readJsonFile($path));
    foreach ($payloads as $payload) {
        $text = trim((string) ($payload['text'] ?? ''));
        if ($text !== '') {
            return;
        }
    }
    exit(1);
}

function assertAgentJsonOk(string $jsonPath, string $expectedProvider): void
{
    $data = readJsonFile($jsonPath);
    if (isset($data['status']) && is_string($data['status']) && $data['status'] !== 'ok' && $data['status'] !== 'accepted') {
        failScript("ERROR: gateway status={$data['status']}");
    }

    $result = isset($data['result']) && is_array($data['result']) ? $data['result'] : $data;
    $payloads = isset($result['payloads']) && is_array($result['payloads']) ? $result['payloads'] : [];
    $anyError = false;
    $texts = [];

    foreach ($payloads as $payload) {
        if (is_array($payload) && ($payload['isError'] ?? false) === true) {
            $anyError = true;
        }
        $text = is_array($payload) ? (string) ($payload['text'] ?? '') : '';
        if ($text !== '') {
            $texts[] = $text;
        }
    }

    $combinedText = trim(implode("\n", $texts));
    if ($anyError) {
        failScript("ERROR: agent returned error payload: $combinedText");
    }
    if (preg_match('/rate_limit_error/i', $combinedText) || preg_match('/^429\b/', $combinedText)) {
        failScript("ERROR: agent rate limited: $combinedText");
    }

    $meta = isset($result['meta']) && is_array($result['meta']) ? $result['meta'] : [];
    $agentMeta = isset($meta['agentMeta']) && is_array($meta['agentMeta']) ? $meta['agentMeta'] : [];
    $provider = '';
    if (isset($agentMeta['provider']) && is_string($agentMeta['provider']) && trim($agentMeta['provider']) !== '') {
        $provider = trim($agentMeta['provider']);
    } elseif (isset($meta['provider']) && is_string($meta['provider']) && trim($meta['provider']) !== '') {
        $provider = trim($meta['provider']);
    }

    if ($expectedProvider !== '' && $provider !== '' && $provider !== $expectedProvider) {
        failScript("ERROR: expected provider=$expectedProvider, got provider=$provider");
    }
}

function extractMatchingText(string $path, string $expected): string
{
    $texts = [];
    foreach (payloadsFromJson(readJsonFile($path)) as $payload) {
        $text = trim((string) ($payload['text'] ?? ''));
        if ($text !== '') {
            $texts[] = $text;
        }
    }
    foreach ($texts as $text) {
        if ($text === $expected) {
            return $text;
        }
    }
    return $texts[0] ?? '';
}

function walkTools($node, array &$seen): void
{
    if (!is_array($node)) {
        return;
    }

    $isList = array_is_list($node);
    if ($isList) {
        foreach ($node as $item) {
            walkTools($item, $seen);
        }
        return;
    }

    $type = isset($node['type']) && is_string($node['type']) ? $node['type'] : null;
    if ($type !== null && (
        in_array($type, ['tool_use', 'tool_result', 'tool', 'tool-call', 'tool_call', 'tooluse', 'tool-use', 'toolresult', 'tool-result'], true)
        || preg_match('/tool/i', $type)
    )) {
        $name = $node['name'] ?? $node['toolName'] ?? $node['tool_name'] ?? null;
        if ($name === null && isset($node['tool']['name']) && is_string($node['tool']['name'])) {
            $name = $node['tool']['name'];
        }
        if (is_string($name)) {
            $seen[$name] = true;
        }
    }

    if (isset($node['name']) && is_string($node['name']) && isset($node['input']) && is_array($node['input'])) {
        $seen[$node['name']] = true;
    }

    if (isset($node['tool_calls']) && is_array($node['tool_calls'])) {
        foreach ($node['tool_calls'] as $call) {
            if (isset($call['function']['name']) && is_string($call['function']['name'])) {
                $seen[$call['function']['name']] = true;
            }
        }
    }

    if (isset($node['function']['name']) && is_string($node['function']['name'])) {
        $seen[$node['function']['name']] = true;
    }

    foreach ($node as $value) {
        walkTools($value, $seen);
    }
}

function assertSessionUsedTools(string $jsonl, array $required): void
{
    $raw = file_get_contents($jsonl);
    if ($raw === false) {
        throw new RuntimeException("could not read $jsonl");
    }
    $lines = array_values(array_filter(array_map('trim', explode("\n", $raw)), static fn($line) => $line !== ''));
    $seen = [];

    foreach ($lines as $line) {
        $entry = json_decode($line, true);
        if (json_last_error() === JSON_ERROR_NONE) {
            walkTools($entry, $seen);
        }
    }

    $missing = array_values(array_filter($required, static fn($tool) => !isset($seen[$tool])));
    if ($missing !== []) {
        fwrite(STDERR, 'Missing tools in transcript: ' . implode(', ', $missing) . PHP_EOL);
        $seenTools = array_keys($seen);
        sort($seenTools);
        fwrite(STDERR, 'Seen tools: ' . implode(', ', $seenTools) . PHP_EOL);
        fwrite(STDERR, "Transcript head:\n" . implode("\n", array_slice($lines, 0, 5)) . PHP_EOL);
        exit(1);
    }
}

function setModel(string $profile, string $command, array $candidates): string
{
    foreach ($candidates as $candidate) {
        [$status] = runCommand(openclawArgs(['--profile', $profile, 'models', $command, $candidate]), true);
        if ($status === 0) {
            return $candidate;
        }
    }

    $kind = $command === 'set-image' ? 'image model' : 'agent model';
    failScript('ERROR: could not set ' . $kind . ' (tried: ' . implode(' ', $candidates) . ')');
}

function runProfile(
    string $profile,
    string $port,
    string $workspace,
    string $agentModelProvider,
    string $openaiApiKey,
    string $anthropicApiKey,
    string $anthropicApiToken,
    string $home
): void {
    echo "==> Onboard ($profile)\n";

    $onboard = [
        '--profile', $profile,
        'onboard',
        '--non-interactive',
        '--accept-risk',
        '--flow', 'quickstart',
    ];

    if ($agentModelProvider === 'openai') {
        $onboard = array_merge($onboard, [
            '--auth-choice', 'openai-api-key',
            '--openai-api-key', $openaiApiKey,
        ]);
    } elseif ($anthropicApiKey !== '') {
        $onboard = array_merge($onboard, [
            '--auth-choice', 'apiKey',
            '--anthropic-api-key', $anthropicApiKey,
        ]);
    } elseif ($anthropicApiToken !== '') {
        $onboard = array_merge($onboard, [
            '--auth-choice', 'token',
            '--token-provider', 'anthropic',
            '--token', $anthropicApiToken,
        ]);
    } else {
        $onboard = array_merge($onboard, [
            '--auth-choice', 'apiKey',
            '--anthropic-api-key', $anthropicApiKey,
        ]);
    }

    $onboard = array_merge($onboard, [
        '--gateway-port', $port,
        '--gateway-bind', 'loopback',
        '--gateway-auth', 'token',
        '--workspace', $workspace,
        '--skip-health',
    ]);
    checkedCommand(openclawArgs($onboard));

    echo "==> Verify workspace identity files ($profile)\n";
    foreach (['AGENTS.md', 'IDENTITY.md', 'USER.md', 'SOUL.md', 'TOOLS.md'] as $file) {
        if (!is_file($workspace . '/' . $file)) {
            exit(1);
        }
    }

    echo "==> Configure models ($profile)\n";
    if ($agentModelProvider === 'openai') {
        $agentModel = setModel($profile, 'set', ['openai/gpt-5.4', 'openai/gpt-4o-mini', 'openai/gpt-4o']);
        $imageModel = setModel($profile, 'set-image', ['openai/gpt-4o-mini', 'openai/gpt-4o']);
    } else {
        $agentModel = setModel($profile, 'set', ['anthropic/claude-opus-4-6', 'claude-opus-4-6']);
        $imageModel = setModel($profile, 'set-image', ['anthropic/claude-opus-4-6', 'claude-opus-4-6']);
    }
    echo "model=$agentModel\n";
    echo "imageModel=$imageModel\n";

    echo "==> Prepare tool fixtures ($profile)\n";
    $proofTxt = "$workspace/proof.txt";
    $proofCopy = "$workspace/copy.txt";
    $hostnameTxt = "$workspace/hostname.txt";
    $imagePng = "$workspace/proof.png";
    $imageTxt = "$workspace/image.txt";
    $sessionId = "e2e-tools-$profile";
    $sessionJsonl = "$home/.openclaw-$profile/agents/main/sessions/$sessionId.jsonl";

    $proofValue = bin2hex(random_bytes(16));
    file_put_contents($proofTxt, $proofValue);
    writePngLeftRedRightGreen($imagePng);
    $expectedHostname = trim((string) gethostname());

    echo "==> Start gateway ($profile)\n";
    $gatewayLog = "$workspace/gateway.log";
    $gatewayProcess = proc_open(
        openclawArgs(['--profile', $profile, 'gateway', '--port', $port, '--bind', 'loopback']),
        [
            0 => ['file', '/dev/null', 'r'],
            1 => ['file', $gatewayLog, 'w'],
            2 => ['file', $gatewayLog, 'a'],
        ],
        $gatewayPipes
    );

    if (!is_resource($gatewayProcess)) {
        throw new RuntimeException('could not start gateway');
    }

    try {
        echo "==> Wait for health ($profile)\n";
        for ($i = 0; $i < 240; $i++) {
            [$status] = runCommand(openclawArgs(['--profile', $profile, 'health', '--timeout', '5000', '--json']), true);
            if ($status === 0) {
                break;
            }
            usleep(250000);
        }
        checkedCommand(openclawArgs(['--profile', $profile, 'health', '--timeout', '60000', '--json']), true);

        echo "==> Agent turns ($profile)\n";
        $turn1Json = "/tmp/agent-$profile-1.json";
        $turn2Json = "/tmp/agent-$profile-2.json";
        $turn2bJson = "/tmp/agent-$profile-2b.json";
        $turn3Json = "/tmp/agent-$profile-3.json";
        $turn3bJson = "/tmp/agent-$profile-3b.json";
        $turn4Json = "/tmp/agent-$profile-4.json";

        runAgentTurn($profile, $sessionId, "Use the read tool (not exec) to read $proofTxt. Reply with the exact contents only (no extra whitespace).", $turn1Json);
        assertAgentJsonHasText($turn1Json);
        assertAgentJsonOk($turn1Json, $agentModelProvider);
        $reply1 = str_replace(["\r", "\n"], '', extractMatchingText($turn1Json, $proofValue));
        if ($reply1 !== $proofValue) {
            failScript("ERROR: agent did not read proof.txt correctly ($profile): $reply1");
        }

        $prompt2 = "Use the write tool (not exec) to write exactly this string into $proofCopy:\n$reply1\nReply with exactly: WROTE";
        runAgentTurn($profile, $sessionId, $prompt2, $turn2Json);
        assertAgentJsonHasText($turn2Json);
        assertAgentJsonOk($turn2Json, $agentModelProvider);
        $copyValue = @file_get_contents($proofCopy);
        $copyValue = str_replace(["\r", "\n"], '', $copyValue === false ? '' : $copyValue);
        if ($copyValue !== $proofValue) {
            failScript("ERROR: copy.txt did not match proof.txt ($profile)");
        }

        runAgentTurn($profile, $sessionId, "Use the read tool (not exec) to read $proofCopy. Reply with the exact contents only (no extra whitespace).", $turn2bJson);
        assertAgentJsonHasText($turn2bJson);
        assertAgentJsonOk($turn2bJson, $agentModelProvider);
        $reply2 = str_replace(["\r", "\n"], '', extractMatchingText($turn2bJson, $proofValue));
        if ($reply2 !== $proofValue) {
            failScript("ERROR: agent did not read copy.txt correctly ($profile): $reply2");
        }

        runAgentTurn($profile, $sessionId, 'Use the exec tool to run this command: hostname. Reply with the exact stdout only (trim trailing newline).', $turn3Json);
        assertAgentJsonHasText($turn3Json);
        assertAgentJsonOk($turn3Json, $agentModelProvider);
        $reply3 = str_replace(["\r", "\n"], '', extractMatchingText($turn3Json, $expectedHostname));
        if ($reply3 !== $expectedHostname) {
            failScript("ERROR: agent did not run hostname correctly ($profile): $reply3");
        }

        $prompt3b = "Use the write tool to write exactly this string into $hostnameTxt:\n$reply3\nReply with exactly: WROTE";
        runAgentTurn($profile, $sessionId, $prompt3b, $turn3bJson);
        assertAgentJsonHasText($turn3bJson);
        assertAgentJsonOk($turn3bJson, $agentModelProvider);
        $hostnameValue = @file_get_contents($hostnameTxt);
        $hostnameValue = str_replace(["\r", "\n"], '', $hostnameValue === false ? '' : $hostnameValue);
        if ($hostnameValue !== $expectedHostname) {
            failScript("ERROR: hostname.txt did not match hostname output ($profile)");
        }

        runAgentTurn(
            $profile,
            $sessionId,
            "Use the image tool on $imagePng. Determine which color is on the left half and which is on the right half. Then use the write tool to write exactly: LEFT=RED RIGHT=GREEN into $imageTxt. Reply with exactly: LEFT=RED RIGHT=GREEN",
            $turn4Json
        );
        assertAgentJsonHasText($turn4Json);
        assertAgentJsonOk($turn4Json, $agentModelProvider);
        $imageValue = @file_get_contents($imageTxt);
        $imageValue = str_replace(["\r", "\n"], '', $imageValue === false ? '' : $imageValue);
        if ($imageValue !== 'LEFT=RED RIGHT=GREEN') {
            failScript("ERROR: image.txt did not contain expected marker ($profile)");
        }
        $reply4 = extractMatchingText($turn4Json, 'LEFT=RED RIGHT=GREEN');
        if ($reply4 !== 'LEFT=RED RIGHT=GREEN') {
            failScript("ERROR: agent reply did not contain expected marker ($profile): $reply4");
        }

        echo "==> Verify tool usage via session transcript ($profile)\n";
        sleep(1);
        if (!is_file($sessionJsonl)) {
            fwrite(STDERR, "ERROR: missing session transcript ($profile): $sessionJsonl\n");
            runCommand(['ls', '-la', "$home/.openclaw-$profile/agents/main/sessions"], false);
            exit(1);
        }
        assertSessionUsedTools($sessionJsonl, ['read', 'write', 'exec', 'image']);
    } finally {
        $status = proc_get_status($gatewayProcess);
        if ($status['running']) {
            proc_terminate($gatewayProcess);
        }
        proc_close($gatewayProcess);
    }
}

if (!is_file($verifyHelperPath)) {
    failScript("ERROR: version helper not found: $verifyHelperPath", 1);
}

$npmPrefix = getenv('NPM_CONFIG_PREFIX');
if ($npmPrefix === false || $npmPrefix === '') {
    $npmPrefix = $home . '/.npm-global';
}
putenv('NPM_CONFIG_PREFIX=' . $npmPrefix);
if (!is_dir($npmPrefix) && !mkdir($npmPrefix, 0777, true) && !is_dir($npmPrefix)) {
    failScript("ERROR: could not create npm prefix: $npmPrefix");
}
$path = getenv('PATH') ?: '';
putenv('PATH=' . $npmPrefix . '/bin:' . $path);

if (!in_array($modelsMode, ['both', 'openai', 'anthropic'], true)) {
    failScript('ERROR: OPENCLAW_E2E_MODELS must be one of: both|openai|anthropic', 2);
}

if ($modelsMode === 'both') {
    if ($openaiApiKey === '') {
        failScript('ERROR: OPENCLAW_E2E_MODELS=both requires OPENAI_API_KEY.', 2);
    }
    if ($anthropicApiToken === '' && $anthropicApiKey === '') {
        failScript('ERROR: OPENCLAW_E2E_MODELS=both requires ANTHROPIC_API_TOKEN or ANTHROPIC_API_KEY.', 2);
    }
} elseif ($modelsMode === 'openai' && $openaiApiKey === '') {
    failScript('ERROR: OPENCLAW_E2E_MODELS=openai requires OPENAI_API_KEY.', 2);
} elseif ($modelsMode === 'anthropic' && $anthropicApiToken === '' && $anthropicApiKey === '') {
    failScript('ERROR: OPENCLAW_E2E_MODELS=anthropic requires ANTHROPIC_API_TOKEN or ANTHROPIC_API_KEY.', 2);
}

echo "==> Resolve npm versions\n";
$expectedVersion = quietNpm($verifyHelperPath, ['view', "openclaw@$installTag", 'version']);
if ($expectedVersion === '' || $expectedVersion === 'undefined' || $expectedVersion === 'null') {
    failScript("ERROR: unable to resolve openclaw@$installTag version", 2);
}

if ($previousVersionOverride !== '') {
    $previousVersion = $previousVersionOverride;
} else {
    $versionsJson = quietNpm($verifyHelperPath, ['view', 'openclaw', 'versions', '--json']);
    $versions = json_decode($versionsJson, true);
    if (!is_array($versions) || count($versions) === 0) {
        exit(1);
    }
    $previousVersion = count($versions) >= 2 ? $versions[count($versions) - 2] : $versions[0];
}
echo "expected=$expectedVersion previous=$previousVersion\n";

if ($skipPrevious === '1') {
    echo "==> Skip preinstall previous (OPENCLAW_INSTALL_E2E_SKIP_PREVIOUS=1)\n";
} else {
    echo "==> Preinstall previous (forces installer upgrade path; avoids read() prompt)\n";
    quietNpm($verifyHelperPath, ['install', '-g', "openclaw@$previousVersion"]);
}

echo "==> Run official installer one-liner\n";
if ($installTag === 'beta') {
    putenv('OPENCLAW_BETA=1');
} elseif ($installTag !== 'latest') {
    putenv('OPENCLAW_VERSION=' . $installTag);
}
checkedCommand(['bash', '-c', 'curl -fsSL "$1" | bash', '_', $installUrl]);

echo "==> Verify installed version\n";
[$versionStatus, $versionOutput] = runCommand(openclawArgs(['--version']), true);
if ($versionStatus !== 0) {
    exit($versionStatus);
}
$installedVersionLine = strtok(str_replace("\r", '', $versionOutput), "\n");
$installedVersion = extractOpenclawSemver($verifyHelperPath, $installedVersionLine === false ? '' : $installedVersionLine);
echo "installed=$installedVersion expected=$expectedVersion\n";
if ($installedVersion !== $expectedVersion) {
    failScript("ERROR: expected openclaw@$expectedVersion, got openclaw@$installedVersion");
}

if ($modelsMode === 'openai' || $modelsMode === 'both') {
    runProfile('e2e-openai', '18789', '/tmp/openclaw-e2e-openai', 'openai', $openaiApiKey, $anthropicApiKey, $anthropicApiToken, $home);
}

if ($modelsMode === 'anthropic' || $modelsMode === 'both') {
    runProfile('e2e-anthropic', '18799', '/tmp/openclaw-e2e-anthropic', 'anthropic', $openaiApiKey, $anthropicApiKey, $anthropicApiToken, $home);
}

echo "OK\n";
