<?php
// abstraction-provenance: {"artifact_sha256": "9852ff0d13bb5453fa5ef496bedb2f2f7f4297bc10170c105a539075ccb10bff", "source_sha256": "7c279836c2c2bf7bf1f0cd8868a320423a0e69387a65cec698db01e1d888a57a", "target_language": "php"}
// setup.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docker/setup.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

function envValue(string $name, string $default = ''): string
{
    $value = getenv($name);
    return $value === false ? $default : $value;
}

function setEnvValue(string $name, string $value): void
{
    putenv($name . '=' . $value);
    $_ENV[$name] = $value;
}

function executeCommand(array $args, bool $captureStdout = false, bool $quietStderr = false, array $envOverrides = []): array
{
    $descriptors = [
        0 => STDIN,
        1 => $captureStdout ? ['pipe', 'w'] : STDOUT,
        2 => $quietStderr ? ['file', '/dev/null', 'w'] : STDERR,
    ];

    $env = [];
    foreach (getenv() as $key => $value) {
        $env[$key] = $value;
    }
    foreach ($envOverrides as $key => $value) {
        $env[$key] = $value;
    }

    $process = proc_open($args, $descriptors, $pipes, null, $env);
    if (!is_resource($process)) {
        fwrite(STDERR, "ERROR: Unable to start command: " . ($args[0] ?? '') . PHP_EOL);
        exit(1);
    }

    $stdout = '';
    if ($captureStdout) {
        $stdout = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
    }

    return [proc_close($process), $stdout];
}

function runChecked(array $args, bool $quietStderr = false, array $envOverrides = []): void
{
    [$status] = executeCommand($args, false, $quietStderr, $envOverrides);
    if ($status !== 0) {
        exit($status);
    }
}

function fail(string $message): never
{
    fwrite(STDERR, "ERROR: " . $message . PHP_EOL);
    exit(1);
}

function requireCommand(string $command): void
{
    [$status] = executeCommand(['sh', '-c', 'command -v "$1" >/dev/null 2>&1', 'sh', $command], false, true);
    if ($status !== 0) {
        fwrite(STDERR, "Missing dependency: {$command}" . PHP_EOL);
        exit(1);
    }
}

function isTruthyValue(string $value): bool
{
    return in_array(strtolower($value), ['1', 'true', 'yes', 'on'], true);
}

function readConfigGatewayToken(string $configDir): string
{
    $configPath = $configDir . '/openclaw.json';
    if (!is_file($configPath)) {
        return '';
    }

    $contents = @file_get_contents($configPath);
    if ($contents === false) {
        return '';
    }

    $config = json_decode($contents, true);
    if (!is_array($config)
        || !isset($config['gateway'])
        || !is_array($config['gateway'])
        || !isset($config['gateway']['auth'])
        || !is_array($config['gateway']['auth'])
        || !isset($config['gateway']['auth']['token'])
        || !is_string($config['gateway']['auth']['token'])) {
        return '';
    }

    return trim($config['gateway']['auth']['token']);
}

function readEnvGatewayToken(string $envPath): string
{
    if (!is_file($envPath)) {
        return '';
    }

    $token = '';
    $lines = @file($envPath, FILE_IGNORE_NEW_LINES);
    if ($lines === false) {
        return '';
    }

    foreach ($lines as $line) {
        if (str_ends_with($line, "\r")) {
            $line = substr($line, 0, -1);
        }
        if (str_starts_with($line, 'OPENCLAW_GATEWAY_TOKEN=')) {
            $token = substr($line, strlen('OPENCLAW_GATEWAY_TOKEN='));
        }
    }

    return $token;
}

function runPrestartGateway(array $composeArgs, array $args): void
{
    runChecked(array_merge(['docker', 'compose'], $composeArgs, ['run', '--rm', '--no-deps'], $args));
}

function runPrestartCli(array $composeArgs, array $args): void
{
    // During setup, avoid the shared-network openclaw-cli service because it
    // requires the gateway container's network namespace to already exist. That
    // creates a circular dependency for config writes that are needed before the
    // gateway can start cleanly.
    runPrestartGateway($composeArgs, array_merge(
        ['--entrypoint', 'node', 'openclaw-gateway', 'dist/index.js'],
        $args
    ));
}

function runRuntimeCli(array $composeArgs, array $baseComposeArgs, array $args): void
{
    $composeScope = array_shift($args) ?? 'current';
    $depsMode = array_shift($args) ?? 'with-deps';

    if ($composeScope === 'current') {
        $selectedComposeArgs = $composeArgs;
    } elseif ($composeScope === 'base') {
        $selectedComposeArgs = $baseComposeArgs;
    } else {
        fail("Unknown runtime CLI compose scope: {$composeScope}");
    }

    $runArgs = ['run', '--rm'];
    if ($depsMode === 'no-deps') {
        $runArgs[] = '--no-deps';
    } elseif ($depsMode !== 'with-deps') {
        fail("Unknown runtime CLI deps mode: {$depsMode}");
    }

    runChecked(array_merge(['docker', 'compose'], $selectedComposeArgs, $runArgs, ['openclaw-cli'], $args));
}

function containsDisallowedChars(string $value): bool
{
    return strpbrk($value, "\n\r\t") !== false;
}

function isValidTimezone(string $value): bool
{
    $path = '/usr/share/zoneinfo/' . $value;
    return file_exists($path) && !is_dir($path);
}

function validateMountPathValue(string $label, string $value): void
{
    if ($value === '') {
        fail("{$label} cannot be empty.");
    }
    if (containsDisallowedChars($value)) {
        fail("{$label} contains unsupported control characters.");
    }
    if (preg_match('/\s/', $value) === 1) {
        fail("{$label} cannot contain whitespace.");
    }
}

function validateNamedVolume(string $value): void
{
    if (preg_match('/^[A-Za-z0-9][A-Za-z0-9_.-]*$/', $value) !== 1) {
        fail('OPENCLAW_HOME_VOLUME must match [A-Za-z0-9][A-Za-z0-9_.-]* when using a named volume.');
    }
}

function validateMountSpec(string $mount): void
{
    if (containsDisallowedChars($mount)) {
        fail('OPENCLAW_EXTRA_MOUNTS entries cannot contain control characters.');
    }

    // Keep mount specs strict to avoid YAML structure injection.
    // Expected format: source:target[:options]
    if (preg_match('/^[^\\s,:]+:[^\\s,:]+(?::[^\\s,:]+)?$/', $mount) !== 1) {
        fail("Invalid mount format '{$mount}'. Expected source:target[:options] without spaces.");
    }
}

function writeExtraCompose(string $file, string $homeVolume, array $mounts, string $configDir, string $workspaceDir): void
{
    $content = "services:\n  openclaw-gateway:\n    volumes:\n";
    $gatewayHomeMount = '';
    $gatewayConfigMount = '';
    $gatewayWorkspaceMount = '';

    if ($homeVolume !== '') {
        $gatewayHomeMount = $homeVolume . ':/home/node';
        $gatewayConfigMount = $configDir . ':/home/node/.openclaw';
        $gatewayWorkspaceMount = $workspaceDir . ':/home/node/.openclaw/workspace';
        validateMountSpec($gatewayHomeMount);
        validateMountSpec($gatewayConfigMount);
        validateMountSpec($gatewayWorkspaceMount);

        $content .= "      - {$gatewayHomeMount}\n";
        $content .= "      - {$gatewayConfigMount}\n";
        $content .= "      - {$gatewayWorkspaceMount}\n";
    }

    foreach ($mounts as $mount) {
        validateMountSpec($mount);
        $content .= "      - {$mount}\n";
    }

    $content .= "  openclaw-cli:\n    volumes:\n";
    if ($homeVolume !== '') {
        $content .= "      - {$gatewayHomeMount}\n";
        $content .= "      - {$gatewayConfigMount}\n";
        $content .= "      - {$gatewayWorkspaceMount}\n";
    }

    foreach ($mounts as $mount) {
        validateMountSpec($mount);
        $content .= "      - {$mount}\n";
    }

    if ($homeVolume !== '' && !str_contains($homeVolume, '/')) {
        validateNamedVolume($homeVolume);
        $content .= "volumes:\n  {$homeVolume}:\n";
    }

    if (file_put_contents($file, $content) === false) {
        fail("Unable to write {$file}.");
    }
}

function upsertEnv(string $file, array $keys): void
{
    $tmp = tempnam(dirname($file), '.env.');
    if ($tmp === false) {
        fail('Unable to create temporary environment file.');
    }

    $lines = is_file($file) ? @file($file, FILE_IGNORE_NEW_LINES) : [];
    if ($lines === false) {
        $lines = [];
    }

    $output = '';
    $seen = [];

    foreach ($lines as $line) {
        $separator = strpos($line, '=');
        $key = $separator === false ? $line : substr($line, 0, $separator);
        if (in_array($key, $keys, true)) {
            $value = getenv($key);
            $output .= $key . '=' . ($value === false ? '' : $value) . "\n";
            $seen[$key] = true;
        } else {
            $output .= $line . "\n";
        }
    }

    foreach ($keys as $key) {
        if (!isset($seen[$key])) {
            $value = getenv($key);
            $output .= $key . '=' . ($value === false ? '' : $value) . "\n";
        }
    }

    if (file_put_contents($tmp, $output) === false || !@rename($tmp, $file)) {
        @unlink($tmp);
        fail("Unable to update {$file}.");
    }
}

$rootDir = realpath(__DIR__ . '/../..');
if ($rootDir === false) {
    fail('Unable to determine project root.');
}

$composeFile = $rootDir . '/docker-compose.yml';
$extraComposeFile = $rootDir . '/docker-compose.extra.yml';
$imageName = envValue('OPENCLAW_IMAGE', 'openclaw:local');
$extraMounts = envValue('OPENCLAW_EXTRA_MOUNTS');
$homeVolumeName = envValue('OPENCLAW_HOME_VOLUME');
$rawSandboxSetting = envValue('OPENCLAW_SANDBOX');
$sandboxEnabled = '';
$dockerSocketPath = envValue('OPENCLAW_DOCKER_SOCKET');
$timezone = envValue('OPENCLAW_TZ');

requireCommand('docker');
[$composeStatus] = executeCommand(['docker', 'compose', 'version'], false, true);
if ($composeStatus !== 0) {
    fwrite(STDERR, "Docker Compose not available (try: docker compose version)" . PHP_EOL);
    exit(1);
}

if ($dockerSocketPath === '' && str_starts_with(envValue('DOCKER_HOST'), 'unix://')) {
    $dockerSocketPath = substr(envValue('DOCKER_HOST'), strlen('unix://'));
}
if ($dockerSocketPath === '') {
    $dockerSocketPath = '/var/run/docker.sock';
}
if (isTruthyValue($rawSandboxSetting)) {
    $sandboxEnabled = '1';
}

$home = envValue('HOME');
$configDir = envValue('OPENCLAW_CONFIG_DIR', $home . '/.openclaw');
$workspaceDir = envValue('OPENCLAW_WORKSPACE_DIR', $home . '/.openclaw/workspace');

validateMountPathValue('OPENCLAW_CONFIG_DIR', $configDir);
validateMountPathValue('OPENCLAW_WORKSPACE_DIR', $workspaceDir);

if ($homeVolumeName !== '') {
    if (str_contains($homeVolumeName, '/')) {
        validateMountPathValue('OPENCLAW_HOME_VOLUME', $homeVolumeName);
    } else {
        validateNamedVolume($homeVolumeName);
    }
}
if (containsDisallowedChars($extraMounts)) {
    fail('OPENCLAW_EXTRA_MOUNTS cannot contain control characters.');
}
if ($sandboxEnabled !== '') {
    validateMountPathValue('OPENCLAW_DOCKER_SOCKET', $dockerSocketPath);
}
if ($timezone !== '') {
    if (containsDisallowedChars($timezone)) {
        fail('OPENCLAW_TZ contains unsupported control characters.');
    }
    if (preg_match('/^[A-Za-z0-9\/_+\-]+$/', $timezone) !== 1) {
        fail('OPENCLAW_TZ must be a valid IANA timezone string (e.g. Asia/Shanghai).');
    }
    if (!isValidTimezone($timezone)) {
        fail('OPENCLAW_TZ must match a timezone in /usr/share/zoneinfo (e.g. Asia/Shanghai).');
    }
}

$directories = [
    $configDir,
    $workspaceDir,
    $configDir . '/identity',
    $configDir . '/agents/main/agent',
    $configDir . '/agents/main/sessions',
];
foreach ($directories as $directory) {
    if (!is_dir($directory) && !@mkdir($directory, 0777, true) && !is_dir($directory)) {
        fail("Unable to create directory {$directory}.");
    }
}

setEnvValue('OPENCLAW_CONFIG_DIR', $configDir);
setEnvValue('OPENCLAW_WORKSPACE_DIR', $workspaceDir);
setEnvValue('OPENCLAW_GATEWAY_PORT', envValue('OPENCLAW_GATEWAY_PORT', '18789'));
setEnvValue('OPENCLAW_BRIDGE_PORT', envValue('OPENCLAW_BRIDGE_PORT', '18790'));
setEnvValue('OPENCLAW_GATEWAY_BIND', envValue('OPENCLAW_GATEWAY_BIND', 'lan'));
setEnvValue('OPENCLAW_IMAGE', $imageName);
setEnvValue('OPENCLAW_DOCKER_APT_PACKAGES', envValue('OPENCLAW_DOCKER_APT_PACKAGES'));
setEnvValue('OPENCLAW_EXTENSIONS', envValue('OPENCLAW_EXTENSIONS'));
setEnvValue('OPENCLAW_EXTRA_MOUNTS', $extraMounts);
setEnvValue('OPENCLAW_HOME_VOLUME', $homeVolumeName);
setEnvValue('OPENCLAW_ALLOW_INSECURE_PRIVATE_WS', envValue('OPENCLAW_ALLOW_INSECURE_PRIVATE_WS'));
setEnvValue('OPENCLAW_SANDBOX', $sandboxEnabled);
setEnvValue('OPENCLAW_DOCKER_SOCKET', $dockerSocketPath);
setEnvValue('OPENCLAW_TZ', $timezone);

$dockerGid = '';
if ($sandboxEnabled !== '' && is_socket($dockerSocketPath)) {
    [$statStatus, $statOutput] = executeCommand(['stat', '-c', '%g', $dockerSocketPath], true, true);
    if ($statStatus !== 0) {
        [$statStatus, $statOutput] = executeCommand(['stat', '-f', '%g', $dockerSocketPath], true, true);
    }
    if ($statStatus === 0) {
        $dockerGid = trim($statOutput);
    }
}
setEnvValue('DOCKER_GID', $dockerGid);

if (envValue('OPENCLAW_GATEWAY_TOKEN') === '') {
    $existingConfigToken = readConfigGatewayToken($configDir);
    if ($existingConfigToken !== '') {
        setEnvValue('OPENCLAW_GATEWAY_TOKEN', $existingConfigToken);
        echo "Reusing gateway token from {$configDir}/openclaw.json" . PHP_EOL;
    } else {
        $dotenvGatewayToken = readEnvGatewayToken($rootDir . '/.env');
        if ($dotenvGatewayToken !== '') {
            setEnvValue('OPENCLAW_GATEWAY_TOKEN', $dotenvGatewayToken);
            echo "Reusing gateway token from {$rootDir}/.env" . PHP_EOL;
        } else {
            requireCommand('openssl');
            [$opensslStatus, $opensslOutput] = executeCommand(['openssl', 'rand', '-hex', '32'], true, true);
            if ($opensslStatus === 0) {
                setEnvValue('OPENCLAW_GATEWAY_TOKEN', trim($opensslOutput));
            } else {
                setEnvValue('OPENCLAW_GATEWAY_TOKEN', bin2hex(random_bytes(32)));
            }
        }
    }
}

$composeFiles = [$composeFile];
$composeArgs = [];

$validMounts = [];
if ($extraMounts !== '') {
    foreach (explode(',', $extraMounts) as $mount) {
        $mount = trim($mount);
        if ($mount !== '') {
            $validMounts[] = $mount;
        }
    }
}

if ($homeVolumeName !== '' || count($validMounts) > 0) {
    writeExtraCompose($extraComposeFile, $homeVolumeName, $validMounts, $configDir, $workspaceDir);
    $composeFiles[] = $extraComposeFile;
}

foreach ($composeFiles as $composePath) {
    $composeArgs[] = '-f';
    $composeArgs[] = $composePath;
}
$baseComposeArgs = $composeArgs;
$composeHint = 'docker compose';
foreach ($composeFiles as $composePath) {
    $composeHint .= ' -f ' . $composePath;
}

$envFile = $rootDir . '/.env';
if ($sandboxEnabled !== '' && envValue('OPENCLAW_INSTALL_DOCKER_CLI') === '') {
    setEnvValue('OPENCLAW_INSTALL_DOCKER_CLI', '1');
}

upsertEnv($envFile, [
    'OPENCLAW_CONFIG_DIR',
    'OPENCLAW_WORKSPACE_DIR',
    'OPENCLAW_GATEWAY_PORT',
    'OPENCLAW_BRIDGE_PORT',
    'OPENCLAW_GATEWAY_BIND',
    'OPENCLAW_GATEWAY_TOKEN',
    'OPENCLAW_IMAGE',
    'OPENCLAW_EXTRA_MOUNTS',
    'OPENCLAW_HOME_VOLUME',
    'OPENCLAW_DOCKER_APT_PACKAGES',
    'OPENCLAW_EXTENSIONS',
    'OPENCLAW_SANDBOX',
    'OPENCLAW_DOCKER_SOCKET',
    'DOCKER_GID',
    'OPENCLAW_INSTALL_DOCKER_CLI',
    'OPENCLAW_ALLOW_INSECURE_PRIVATE_WS',
    'OPENCLAW_TZ',
]);

if ($imageName === 'openclaw:local') {
    echo "==> Building Docker image: {$imageName}" . PHP_EOL;
    runChecked([
        'docker', 'build',
        '--build-arg', 'OPENCLAW_DOCKER_APT_PACKAGES=' . envValue('OPENCLAW_DOCKER_APT_PACKAGES'),
        '--build-arg', 'OPENCLAW_EXTENSIONS=' . envValue('OPENCLAW_EXTENSIONS'),
        '--build-arg', 'OPENCLAW_INSTALL_DOCKER_CLI=' . envValue('OPENCLAW_INSTALL_DOCKER_CLI'),
        '-t', $imageName,
        '-f', $rootDir . '/Dockerfile',
        $rootDir,
    ], false, ['DOCKER_BUILDKIT' => '1']);
} else {
    echo "==> Pulling Docker image: {$imageName}" . PHP_EOL;
    [$pullStatus] = executeCommand(['docker', 'pull', $imageName]);
    if ($pullStatus !== 0) {
        fwrite(STDERR, "ERROR: Failed to pull image {$imageName}. Please check the image name and your access permissions." . PHP_EOL);
        exit(1);
    }
}

echo PHP_EOL;
echo "==> Fixing data-directory permissions" . PHP_EOL;
runPrestartGateway($composeArgs, [
    '--user', 'root', '--entrypoint', 'sh', 'openclaw-gateway', '-c',
    'find /home/node/.openclaw -xdev -exec chown node:node {} +; ' .
    '[ -d /home/node/.openclaw/workspace/.openclaw ] && chown -R node:node /home/node/.openclaw/workspace/.openclaw || true',
]);

echo PHP_EOL;
echo "==> Onboarding (interactive)" . PHP_EOL;
echo "Docker setup pins Gateway mode to local." . PHP_EOL;
echo "Gateway runtime bind comes from OPENCLAW_GATEWAY_BIND (default: lan)." . PHP_EOL;
echo "Current runtime bind: " . envValue('OPENCLAW_GATEWAY_BIND') . PHP_EOL;
echo "Gateway token: " . envValue('OPENCLAW_GATEWAY_TOKEN') . PHP_EOL;
echo "Tailscale exposure: Off (use host-level tailnet/Tailscale setup separately)." . PHP_EOL;
echo "Install Gateway daemon: No (managed by Docker Compose)" . PHP_EOL;
echo PHP_EOL;
runPrestartCli($composeArgs, ['onboard', '--mode', 'local', '--no-install-daemon']);

echo PHP_EOL;
echo "==> Docker gateway defaults" . PHP_EOL;

$gatewayBind = envValue('OPENCLAW_GATEWAY_BIND');
$gatewayPort = envValue('OPENCLAW_GATEWAY_PORT');
$allowedOriginJson = '';
$currentAllowedOrigins = '';

if ($gatewayBind !== 'loopback') {
    $allowedOriginJson = json_encode([
        'http://localhost:' . $gatewayPort,
        'http://127.0.0.1:' . $gatewayPort,
    ], JSON_UNESCAPED_SLASHES);
    [$configStatus, $configOutput] = executeCommand(
        array_merge(
            ['docker', 'compose'],
            $composeArgs,
            ['run', '--rm', '--no-deps', '--entrypoint', 'node', 'openclaw-gateway', 'dist/index.js', 'config', 'get', 'gateway.controlUi.allowedOrigins']
        ),
        true,
        true
    );
    $currentAllowedOrigins = $configStatus === 0 ? str_replace("\r", '', $configOutput) : '';
}

$batchJson = '[{"path":"gateway.mode","value":"local"},{"path":"gateway.bind","value":' .
    json_encode($gatewayBind, JSON_UNESCAPED_SLASHES) . '}';
if ($allowedOriginJson !== '') {
    if ($currentAllowedOrigins !== '' && $currentAllowedOrigins !== 'null' && $currentAllowedOrigins !== '[]') {
        echo "Control UI allowlist already configured; leaving gateway.controlUi.allowedOrigins unchanged." . PHP_EOL;
    } else {
        $batchJson .= ',{"path":"gateway.controlUi.allowedOrigins","value":' . $allowedOriginJson . '}';
    }
}
$batchJson .= ']';

runPrestartCli($composeArgs, ['config', 'set', '--batch-json', $batchJson]);
echo "Pinned gateway.mode=local and gateway.bind={$gatewayBind} for Docker setup." . PHP_EOL;
if ($allowedOriginJson !== ''
    && ($currentAllowedOrigins === '' || $currentAllowedOrigins === 'null' || $currentAllowedOrigins === '[]')) {
    echo "Set gateway.controlUi.allowedOrigins to {$allowedOriginJson} for non-loopback bind." . PHP_EOL;
}

echo PHP_EOL;
echo "==> Provider setup (optional)" . PHP_EOL;
echo "WhatsApp (QR):" . PHP_EOL;
echo "  {$composeHint} run --rm openclaw-cli channels login" . PHP_EOL;
echo "Telegram (bot token):" . PHP_EOL;
echo "  {$composeHint} run --rm openclaw-cli channels add --channel telegram --token <token>" . PHP_EOL;
echo "Discord (bot token):" . PHP_EOL;
echo "  {$composeHint} run --rm openclaw-cli channels add --channel discord --token <token>" . PHP_EOL;
echo "Docs: https://docs.openclaw.ai/channels" . PHP_EOL;

echo PHP_EOL;
echo "==> Starting gateway" . PHP_EOL;
runChecked(array_merge(['docker', 'compose'], $composeArgs, ['up', '-d', 'openclaw-gateway']));

$sandboxComposeFile = '';
if ($sandboxEnabled !== '') {
    echo PHP_EOL;
    echo "==> Sandbox setup" . PHP_EOL;

    if (is_file($rootDir . '/Dockerfile.sandbox')) {
        echo "Building sandbox image: openclaw-sandbox:bookworm-slim" . PHP_EOL;
        runChecked([
            'docker', 'build',
            '-t', 'openclaw-sandbox:bookworm-slim',
            '-f', $rootDir . '/Dockerfile.sandbox',
            $rootDir,
        ], false, ['DOCKER_BUILDKIT' => '1']);
    } else {
        fwrite(STDERR, "WARNING: Dockerfile.sandbox not found in {$rootDir}" . PHP_EOL);
        fwrite(STDERR, "  Sandbox config will be applied but no sandbox image will be built." . PHP_EOL);
        fwrite(STDERR, "  Agent exec may fail if the configured sandbox image does not exist." . PHP_EOL);
    }

    [$dockerCliStatus] = executeCommand(
        array_merge(
            ['docker', 'compose'],
            $composeArgs,
            ['run', '--rm', '--entrypoint', 'docker', 'openclaw-gateway', '--version']
        ),
        false,
        true
    );
    if ($dockerCliStatus !== 0) {
        fwrite(STDERR, "WARNING: Docker CLI not found inside the container image." . PHP_EOL);
        fwrite(STDERR, "  Sandbox requires Docker CLI. Rebuild with --build-arg OPENCLAW_INSTALL_DOCKER_CLI=1" . PHP_EOL);
        fwrite(STDERR, "  or use a local build (OPENCLAW_IMAGE=openclaw:local). Skipping sandbox setup." . PHP_EOL);
        $sandboxEnabled = '';
    }
}

if ($sandboxEnabled !== '') {
    if (is_socket($dockerSocketPath)) {
        $sandboxComposeFile = $rootDir . '/docker-compose.sandbox.yml';
        $sandboxContent = "services:\n  openclaw-gateway:\n    volumes:\n      - {$dockerSocketPath}:/var/run/docker.sock\n";
        if ($dockerGid !== '') {
            $sandboxContent .= "    group_add:\n      - \"{$dockerGid}\"\n";
        }
        if (file_put_contents($sandboxComposeFile, $sandboxContent) === false) {
            fail("Unable to write {$sandboxComposeFile}.");
        }
        $composeArgs[] = '-f';
        $composeArgs[] = $sandboxComposeFile;
        echo "==> Sandbox: added Docker socket mount" . PHP_EOL;
    } else {
        fwrite(STDERR, "WARNING: OPENCLAW_SANDBOX enabled but Docker socket not found at {$dockerSocketPath}." . PHP_EOL);
        fwrite(STDERR, "  Sandbox requires Docker socket access. Skipping sandbox setup." . PHP_EOL);
        $sandboxEnabled = '';
    }
}

if ($sandboxEnabled !== '') {
    $sandboxConfigOk = true;

    [$status] = executeCommand(
        array_merge(['docker', 'compose'], $composeArgs, ['run', '--rm', '--no-deps', 'openclaw-cli', 'config', 'set', 'agents.defaults.sandbox.mode', 'non-main']),
        false,
        true
    );
    if ($status !== 0) {
        fwrite(STDERR, "WARNING: Failed to set agents.defaults.sandbox.mode" . PHP_EOL);
        $sandboxConfigOk = false;
    }

    [$status] = executeCommand(
        array_merge(['docker', 'compose'], $composeArgs, ['run', '--rm', '--no-deps', 'openclaw-cli', 'config', 'set', 'agents.defaults.sandbox.scope', 'agent']),
        false,
        true
    );
    if ($status !== 0) {
        fwrite(STDERR, "WARNING: Failed to set agents.defaults.sandbox.scope" . PHP_EOL);
        $sandboxConfigOk = false;
    }

    [$status] = executeCommand(
        array_merge(['docker', 'compose'], $composeArgs, ['run', '--rm', '--no-deps', 'openclaw-cli', 'config', 'set', 'agents.defaults.sandbox.workspaceAccess', 'none']),
        false,
        true
    );
    if ($status !== 0) {
        fwrite(STDERR, "WARNING: Failed to set agents.defaults.sandbox.workspaceAccess" . PHP_EOL);
        $sandboxConfigOk = false;
    }

    if ($sandboxConfigOk) {
        echo "Sandbox enabled: mode=non-main, scope=agent, workspaceAccess=none" . PHP_EOL;
        echo "Docs: https://docs.openclaw.ai/gateway/sandboxing" . PHP_EOL;
        runChecked(array_merge(['docker', 'compose'], $composeArgs, ['up', '-d', 'openclaw-gateway']));
    } else {
        fwrite(STDERR, "WARNING: Sandbox config was partially applied. Check errors above." . PHP_EOL);
        fwrite(STDERR, "  Skipping gateway restart to avoid exposing Docker socket without a full sandbox policy." . PHP_EOL);

        [$rollbackStatus] = executeCommand(
            array_merge(['docker', 'compose'], $baseComposeArgs, ['run', '--rm', '--no-deps', 'openclaw-cli', 'config', 'set', 'agents.defaults.sandbox.mode', 'off']),
            false,
            true
        );
        if ($rollbackStatus !== 0) {
            fwrite(STDERR, "WARNING: Failed to roll back agents.defaults.sandbox.mode to off" . PHP_EOL);
        } else {
            echo "Sandbox mode rolled back to off due to partial sandbox config failure." . PHP_EOL;
        }

        if ($sandboxComposeFile !== '') {
            @unlink($sandboxComposeFile);
        }
        runChecked(array_merge(['docker', 'compose'], $baseComposeArgs, ['up', '-d', '--force-recreate', 'openclaw-gateway']));
    }
} else {
    [$status] = executeCommand(
        array_merge(['docker', 'compose'], $composeArgs, ['run', '--rm', 'openclaw-cli', 'config', 'set', 'agents.defaults.sandbox.mode', 'off']),
        false,
        true
    );
    if ($status !== 0) {
        fwrite(STDERR, "WARNING: Failed to reset agents.defaults.sandbox.mode to off" . PHP_EOL);
    }

    if (is_file($rootDir . '/docker-compose.sandbox.yml')) {
        @unlink($rootDir . '/docker-compose.sandbox.yml');
    }
}

echo PHP_EOL;
echo "Gateway running with host port mapping." . PHP_EOL;
echo "Access from tailnet devices via the host's tailnet IP." . PHP_EOL;
echo "Config: {$configDir}" . PHP_EOL;
echo "Workspace: {$workspaceDir}" . PHP_EOL;
echo "Token: " . envValue('OPENCLAW_GATEWAY_TOKEN') . PHP_EOL;
echo PHP_EOL;
echo "Commands:" . PHP_EOL;
echo "  {$composeHint} logs -f openclaw-gateway" . PHP_EOL;
echo '  ' . $composeHint . ' exec openclaw-gateway node dist/index.js health --token "' . envValue('OPENCLAW_GATEWAY_TOKEN') . '"' . PHP_EOL;
