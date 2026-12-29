<?php
// abstraction-provenance: {"artifact_sha256": "a4475d19ad0e445aa01c15b1bf18118f859a24e25b599f2c7226bca64b55cc64", "source_sha256": "9b573d1d5f5751c3fe5bb1eb243725ffb174987da9e458632a295c541458b2a0", "target_language": "php"}
// run-openclaw-podman.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/run-openclaw-podman.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function fail(string $message, int $status = 1): void
{
    fwrite(STDERR, $message . PHP_EOL);
    exit($status);
}

function envValue(string $key, ?string $default = null): ?string
{
    $value = getenv($key);
    return $value === false ? $default : $value;
}

function commandExists(string $command): bool
{
    $path = envValue('PATH', '');
    foreach (explode(PATH_SEPARATOR, $path) as $directory) {
        $candidate = rtrim($directory, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . $command;
        if (is_file($candidate) && is_executable($candidate)) {
            return true;
        }
    }
    return false;
}

function runCommand(array $arguments, ?array $environment = null, bool $capture = false, bool $discardStdout = false): array
{
    $descriptors = [
        0 => ['file', 'php://stdin', 'r'],
        1 => $discardStdout
            ? ['file', '/dev/null', 'w']
            : ($capture ? ['pipe', 'w'] : ['file', 'php://stdout', 'w']),
        2 => $capture ? ['pipe', 'w'] : ['file', 'php://stderr', 'w'],
    ];

    $mergedEnvironment = getenv();
    if (!is_array($mergedEnvironment)) {
        $mergedEnvironment = [];
    }
    if ($environment !== null) {
        $mergedEnvironment = array_merge($mergedEnvironment, $environment);
    }

    $process = proc_open($arguments, $descriptors, $pipes, null, $mergedEnvironment);
    if (!is_resource($process)) {
        return [1, '', ''];
    }

    $stdout = '';
    $stderr = '';

    if ($capture) {
        stream_set_blocking($pipes[1], false);
        stream_set_blocking($pipes[2], false);
        while (!feof($pipes[1]) || !feof($pipes[2])) {
            $read = [];
            if (!feof($pipes[1])) {
                $read[] = $pipes[1];
            }
            if (!feof($pipes[2])) {
                $read[] = $pipes[2];
            }
            if ($read === []) {
                break;
            }

            $write = null;
            $except = null;
            @stream_select($read, $write, $except, 1);
            foreach ($read as $stream) {
                $chunk = fread($stream, 8192);
                if ($chunk === false || $chunk === '') {
                    continue;
                }
                if ($stream === $pipes[1]) {
                    $stdout .= $chunk;
                } else {
                    $stderr .= $chunk;
                }
            }
        }
        fclose($pipes[1]);
        fclose($pipes[2]);
    }

    $status = proc_close($process);
    return [$status, $stdout, $stderr];
}

function resolveUserHome(string $user): string
{
    if (commandExists('getent')) {
        [$status, $output] = runCommand(['getent', 'passwd', $user], null, true);
        if ($status === 0 && $output !== '') {
            $fields = explode(':', rtrim($output, "\r\n"));
            if (isset($fields[5]) && $fields[5] !== '') {
                return $fields[5];
            }
        }
    }

    if (is_file('/etc/passwd')) {
        $lines = @file('/etc/passwd', FILE_IGNORE_NEW_LINES);
        if (is_array($lines)) {
            foreach ($lines as $line) {
                $fields = explode(':', $line);
                if (($fields[0] ?? null) === $user && isset($fields[5]) && $fields[5] !== '') {
                    return $fields[5];
                }
            }
        }
    }

    return '/home/' . $user;
}

function validateSingleLineValue(string $label, string $value): void
{
    if (str_contains($value, "\n") || str_contains($value, "\r")) {
        fail("Invalid $label: control characters are not allowed.");
    }
}

function validateAbsolutePath(string $label, string $value): void
{
    validateSingleLineValue($label, $value);
    if (!str_starts_with($value, '/')) {
        fail("Invalid $label: expected an absolute path.");
    }
    if (str_contains($value, '//')) {
        fail("Invalid $label: repeated slashes are not allowed.");
    }
    if (preg_match('~(?:^|/)\.(?:/|$)|(?:^|/)\.\.(?:/|$)~', $value)) {
        fail("Invalid $label: dot path segments are not allowed.");
    }
}

function validateMountSourcePath(string $label, string $value): void
{
    validateAbsolutePath($label, $value);
    if (str_contains($value, ':')) {
        fail("Invalid $label: ':' is not allowed in Podman bind-mount source paths.");
    }
}

function ensureSafeExistingRegularFile(string $label, string $file): void
{
    validateAbsolutePath($label, $file);
    if (!file_exists($file) && !is_link($file)) {
        fail("Missing $label: $file");
    }
    if (is_link($file)) {
        fail("Unsafe $label: symlinks are not allowed ($file)");
    }
    if (!is_file($file)) {
        fail("Unsafe $label: expected a regular file ($file)");
    }
}

function ensureSafeExistingDir(string $label, string $directory): void
{
    validateAbsolutePath($label, $directory);
    if (!file_exists($directory) && !is_link($directory)) {
        fail("Missing $label: $directory");
    }
    if (is_link($directory)) {
        fail("Unsafe $label: symlinks are not allowed ($directory)");
    }
    if (!is_dir($directory)) {
        fail("Missing $label: $directory");
    }
}

function currentUid(): int
{
    return function_exists('posix_geteuid') ? posix_geteuid() : (int) runCommand(['id', '-u'], null, true)[1];
}

function ensurePrivateExistingDirOwnedByUser(string $label, string $directory): void
{
    ensureSafeExistingDir($label, $directory);
    $owner = @fileowner($directory);
    if ($owner === false || (string) $owner !== (string) currentUid()) {
        fail("Unsafe $label: not owned by current user ($directory)");
    }
    $permissions = @fileperms($directory);
    if ($permissions === false || (($permissions & 0022) !== 0)) {
        fail("Unsafe $label: group/other writable ($directory)");
    }
}

function ensurePrivateExistingRegularFileOwnedByUser(string $label, string $file): void
{
    ensureSafeExistingRegularFile($label, $file);
    $owner = @fileowner($file);
    if ($owner === false || (string) $owner !== (string) currentUid()) {
        fail("Unsafe $label: not owned by current user ($file)");
    }
    $permissions = @fileperms($file);
    if ($permissions === false || (($permissions & 0077) !== 0)) {
        fail("Unsafe $label: expected owner-only permissions ($file)");
    }
}

function ensureSafeWriteFilePath(string $label, string $file): void
{
    validateAbsolutePath($label, $file);
    if (file_exists($file) || is_link($file)) {
        if (is_link($file)) {
            fail("Unsafe $label: symlinks are not allowed ($file)");
        }
        if (!is_file($file)) {
            fail("Unsafe $label: expected a regular file ($file)");
        }
    }
    ensureSafeExistingDir($label . ' parent directory', dirname($file));
}

function writeFileAtomically(string $file, int $mode, string $contents): void
{
    ensureSafeWriteFilePath('output file', $file);
    $directory = dirname($file);
    $temporary = @tempnam($directory, '.tmp.');
    if ($temporary === false) {
        fail("Unable to create temporary file in $directory");
    }
    if (@file_put_contents($temporary, $contents) === false || !@chmod($temporary, $mode)) {
        @unlink($temporary);
        fail("Unable to write output file: $file");
    }
    if (!@rename($temporary, $file)) {
        @unlink($temporary);
        fail("Unable to replace output file: $file");
    }
}

function loadPodmanEnvFile(string $file): void
{
    ensurePrivateExistingRegularFileOwnedByUser('Podman env file', $file);
    $directory = dirname($file);
    ensurePrivateExistingDirOwnedByUser('Podman env directory', $directory);

    $allowed = [
        'OPENCLAW_GATEWAY_TOKEN',
        'OPENCLAW_PODMAN_CONTAINER',
        'OPENCLAW_PODMAN_IMAGE',
        'OPENCLAW_IMAGE',
        'OPENCLAW_PODMAN_PULL',
        'OPENCLAW_PODMAN_GATEWAY_HOST_PORT',
        'OPENCLAW_GATEWAY_PORT',
        'OPENCLAW_PODMAN_BRIDGE_HOST_PORT',
        'OPENCLAW_BRIDGE_PORT',
        'OPENCLAW_GATEWAY_BIND',
        'OPENCLAW_PODMAN_USERNS',
        'OPENCLAW_BIND_MOUNT_OPTIONS',
        'OPENCLAW_PODMAN_PUBLISH_HOST',
    ];

    $handle = @fopen($file, 'rb');
    if ($handle === false) {
        fail("Unable to open Podman env file: $file");
    }

    while (($line = fgets($handle)) !== false) {
        $line = rtrim($line, "\n");
        $trimmed = ltrim($line);
        if ($trimmed === '' || str_starts_with($trimmed, '#') || !str_contains($line, '=')) {
            continue;
        }
        [$key, $value] = explode('=', $line, 2);
        $key = trim($key);
        if (!preg_match('/^[A-Za-z_][A-Za-z0-9_]*$/', $key) || !in_array($key, $allowed, true)) {
            continue;
        }
        if (strlen($value) >= 2) {
            $first = $value[0];
            if (($first === '"' && str_ends_with($value, '"')) || ($first === "'" && str_ends_with($value, "'"))) {
                $value = substr($value, 1, -1);
            }
        }
        putenv($key . '=' . $value);
        $_ENV[$key] = $value;
    }
    fclose($handle);
}

function validatePort(string $label, string $value): void
{
    if (!preg_match('/^[0-9]{1,5}$/', $value)) {
        fail("Invalid $label: must be numeric.");
    }
    $numeric = (int) $value;
    if ($numeric < 1 || $numeric > 65535) {
        fail("Invalid $label: out of range.");
    }
}

function resolveConfigGatewayBind(string $configDirectory): string
{
    if (!commandExists('openclaw')) {
        return '';
    }
    [, $output] = runCommand(
        ['openclaw', 'config', 'get', 'gateway.bind'],
        ['OPENCLAW_CONTAINER' => '', 'OPENCLAW_CONFIG_DIR' => $configDirectory],
        true
    );
    return rtrim($output, "\r\n");
}

function upsertEnvVar(string $file, string $key, string $value): void
{
    ensureSafeWriteFilePath('env file', $file);
    $directory = dirname($file);
    $temporary = @tempnam($directory, '.env.tmp.');
    if ($temporary === false) {
        fail("Unable to create temporary env file in $directory");
    }

    $contents = '';
    if (is_file($file)) {
        $lines = @file($file, FILE_IGNORE_NEW_LINES);
        $found = false;
        foreach (($lines === false ? [] : $lines) as $line) {
            if (preg_match('/^' . preg_quote($key, '/') . '=/', $line)) {
                $contents .= $key . '=' . $value . PHP_EOL;
                $found = true;
            } else {
                $contents .= $line . PHP_EOL;
            }
        }
        if (!$found) {
            $contents .= $key . '=' . $value . PHP_EOL;
        }
    } else {
        $contents = $key . '=' . $value . PHP_EOL;
    }

    if (@file_put_contents($temporary, $contents) === false || !@rename($temporary, $file)) {
        @unlink($temporary);
        fail("Unable to update env file: $file");
    }
    @chmod($file, 0600);
}

function createTokenEnvFile(string $file, string $token): string
{
    $directory = dirname($file);
    ensurePrivateExistingDirOwnedByUser('token env directory', $directory);
    $temporary = @tempnam($directory, '.token.env.');
    if ($temporary === false) {
        fail("Unable to create token env file in $directory");
    }
    @chmod($temporary, 0600);
    if (@file_put_contents($temporary, 'OPENCLAW_GATEWAY_TOKEN=' . $token . PHP_EOL) === false) {
        @unlink($temporary);
        fail("Unable to write token env file: $temporary");
    }
    return $temporary;
}

function desiredOrigins(string $port): array
{
    return ['http://127.0.0.1:' . $port, 'http://localhost:' . $port];
}

function syncLocalControlUiOriginsViaCli(string $file, string $port): void
{
    $configDirectory = dirname($file);
    if (!commandExists('openclaw')) {
        fwrite(STDERR, "Warning: openclaw not found; unable to sync gateway.controlUi.allowedOrigins in $file." . PHP_EOL);
        return;
    }

    $desired = desiredOrigins($port);
    if (!commandExists('python3')) {
        $json = json_encode($desired, JSON_UNESCAPED_SLASHES);
        runCommand(
            ['openclaw', 'config', 'set', 'gateway.controlUi.allowedOrigins', $json, '--strict-json'],
            ['OPENCLAW_CONTAINER' => '', 'OPENCLAW_CONFIG_DIR' => $configDirectory]
        );
        return;
    }

    [, $raw] = runCommand(
        ['openclaw', 'config', 'get', 'gateway.controlUi.allowedOrigins', '--json'],
        ['OPENCLAW_CONTAINER' => '', 'OPENCLAW_CONFIG_DIR' => $configDirectory],
        true
    );

    $allowed = [];
    if (trim($raw) !== '') {
        $parsed = json_decode($raw, true);
        if (is_array($parsed) && array_is_list($parsed)) {
            $allowed = $parsed;
        }
    }

    $cleaned = [];
    $seen = [];
    foreach (array_merge($allowed, $desired) as $origin) {
        if (!is_string($origin)) {
            continue;
        }
        $normalized = trim($origin);
        if ($normalized === '' || isset($seen[$normalized])) {
            continue;
        }
        $cleaned[] = $normalized;
        $seen[$normalized] = true;
    }

    $mergedJson = json_encode($cleaned, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    runCommand(
        ['openclaw', 'config', 'set', 'gateway.controlUi.allowedOrigins', $mergedJson, '--strict-json'],
        ['OPENCLAW_CONTAINER' => '', 'OPENCLAW_CONFIG_DIR' => $configDirectory]
    );
}

function syncLocalControlUiOrigins(string $file, string $port): void
{
    ensureSafeWriteFilePath('config file', $file);
    if (!commandExists('python3')) {
        fwrite(STDERR, "Warning: python3 not found; unable to sync gateway.controlUi.allowedOrigins in $file." . PHP_EOL);
        return;
    }

    $directory = dirname($file);
    ensurePrivateExistingDirOwnedByUser('config file directory', $directory);
    $temporary = @tempnam($directory, '.config.tmp.');
    if ($temporary === false) {
        fail("Unable to create temporary config file in $directory");
    }

    $contents = @file_get_contents($file);
    $data = $contents === false ? null : json_decode($contents);
    if (json_last_error() !== JSON_ERROR_NONE) {
        fwrite(
            STDERR,
            "Warning: unable to sync gateway.controlUi.allowedOrigins in $file: existing config is not strict JSON (" .
            json_last_error_msg() . "). Leaving file unchanged." . PHP_EOL
        );
        @unlink($temporary);
        syncLocalControlUiOriginsViaCli($file, $port);
        return;
    }

    if (!$data instanceof stdClass) {
        @unlink($temporary);
        fail("$file: expected top-level object");
    }
    if (!property_exists($data, 'gateway')) {
        $data->gateway = new stdClass();
    }
    if (!$data->gateway instanceof stdClass) {
        @unlink($temporary);
        fail("$file: expected gateway object");
    }
    if (!property_exists($data->gateway, 'mode')) {
        $data->gateway->mode = 'local';
    }
    if (!property_exists($data->gateway, 'controlUi')) {
        $data->gateway->controlUi = new stdClass();
    }
    if (!$data->gateway->controlUi instanceof stdClass) {
        @unlink($temporary);
        fail("$file: expected gateway.controlUi object");
    }

    $allowed = $data->gateway->controlUi->allowedOrigins ?? [];
    if (!is_array($allowed) || !array_is_list($allowed)) {
        $allowed = [];
    }

    $cleaned = [];
    $seen = [];
    foreach ($allowed as $origin) {
        if (!is_string($origin)) {
            continue;
        }
        $normalized = trim($origin);
        if ($normalized === '' || isset($seen[$normalized])) {
            continue;
        }
        $cleaned[] = $normalized;
        $seen[$normalized] = true;
    }
    foreach (desiredOrigins($port) as $origin) {
        if (!isset($seen[$origin])) {
            $cleaned[] = $origin;
            $seen[$origin] = true;
        }
    }
    $data->gateway->controlUi->allowedOrigins = $cleaned;

    $json = json_encode($data, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    if ($json === false) {
        @unlink($temporary);
        return;
    }

    $lines = explode("\n", $json);
    foreach ($lines as &$line) {
        if (preg_match('/^( +)/', $line, $matches)) {
            $line = str_repeat(' ', intdiv(strlen($matches[1]), 2)) . substr($line, strlen($matches[1]));
        }
    }
    unset($line);
    $json = implode("\n", $lines) . PHP_EOL;

    if (@file_put_contents($temporary, $json) === false || @filesize($temporary) === 0) {
        @unlink($temporary);
        return;
    }
    @chmod($temporary, 0600);
    if (!@rename($temporary, $file)) {
        @unlink($temporary);
        fail("Unable to replace config file: $file");
    }
}

function ensureDirectory(string $directory): void
{
    if (!is_dir($directory) && !@mkdir($directory, 0777, true) && !is_dir($directory)) {
        fail("Unable to create directory: $directory");
    }
}

function main(array $arguments): int
{
    $platformName = trim((string) runCommand(['uname', '-s'], null, true)[1]);
    if ($platformName === '') {
        $platformName = 'unknown';
    }

    $effectiveUser = trim((string) runCommand(['id', '-un'], null, true)[1]);
    $effectiveHome = envValue('HOME', '');
    if ($effectiveHome === '') {
        $effectiveHome = resolveUserHome($effectiveUser);
    }

    if (currentUid() === 0) {
        fail('Run run-openclaw-podman.sh as your normal user so Podman stays rootless.');
    }

    if (($arguments[1] ?? '') === 'setup-host') {
        array_shift($arguments);
        $repoRoot = realpath(dirname(__FILE__) . '/..') ?: dirname(__FILE__) . '/..';
        $setupPodman = $repoRoot . '/scripts/podman/setup.sh';
        if (is_file($setupPodman)) {
            $command = array_merge([$setupPodman], array_slice($arguments, 1));
            return runCommand($command)[0];
        }
        $setupPodman = $repoRoot . '/setup-podman.sh';
        if (is_file($setupPodman)) {
            $command = array_merge([$setupPodman], array_slice($arguments, 1));
            return runCommand($command)[0];
        }
        fwrite(STDERR, "Podman setup script not found. Run from repo root: ./scripts/podman/setup.sh" . PHP_EOL);
        return 1;
    }

    if (($arguments[1] ?? '') === 'launch') {
        array_splice($arguments, 1, 1);
    }

    if ($effectiveHome === '') {
        $effectiveHome = '/tmp';
    }
    validateAbsolutePath('effective home', $effectiveHome);

    $configDirectory = envValue('OPENCLAW_CONFIG_DIR', $effectiveHome . '/.openclaw');
    $envFile = envValue('OPENCLAW_PODMAN_ENV', $configDirectory . '/.env');

    if (is_file($envFile)) {
        loadPodmanEnvFile($envFile);
    }

    $configDirectory = envValue('OPENCLAW_CONFIG_DIR', $effectiveHome . '/.openclaw');
    $envFile = envValue('OPENCLAW_PODMAN_ENV', $configDirectory . '/.env');
    $workspaceDirectory = envValue('OPENCLAW_WORKSPACE_DIR', $configDirectory . '/workspace');
    $containerName = envValue('OPENCLAW_PODMAN_CONTAINER', 'openclaw');
    $openclawImage = envValue('OPENCLAW_PODMAN_IMAGE', envValue('OPENCLAW_IMAGE', 'openclaw:local'));
    $podmanPull = envValue('OPENCLAW_PODMAN_PULL', 'never');
    $hostGatewayPort = envValue('OPENCLAW_PODMAN_GATEWAY_HOST_PORT', envValue('OPENCLAW_GATEWAY_PORT', '18789'));
    $hostBridgePort = envValue('OPENCLAW_PODMAN_BRIDGE_HOST_PORT', envValue('OPENCLAW_BRIDGE_PORT', '18790'));
    $publishHost = envValue('OPENCLAW_PODMAN_PUBLISH_HOST', '127.0.0.1');

    validateMountSourcePath('config directory', $configDirectory);
    validateMountSourcePath('workspace directory', $workspaceDirectory);
    validateAbsolutePath('env file path', $envFile);
    validateSingleLineValue('container name', $containerName);
    validateSingleLineValue('image name', $openclawImage);
    validateSingleLineValue('publish host', $publishHost);
    validatePort('gateway host port', $hostGatewayPort);
    validatePort('bridge host port', $hostBridgePort);

    if (!@chdir($effectiveHome)) {
        @chdir('/tmp');
    }

    $runSetup = in_array($arguments[1] ?? '', ['setup', 'onboard'], true);
    if ($runSetup) {
        array_splice($arguments, 1, 1);
    }
    $extraArguments = array_slice($arguments, 1);

    ensureDirectory($configDirectory);
    ensureDirectory($workspaceDirectory);
    ensureDirectory($configDirectory . '/canvas');
    ensureDirectory($configDirectory . '/cron');
    @chmod($configDirectory, 0700);
    @chmod($workspaceDirectory, 0700);
    ensurePrivateExistingDirOwnedByUser('config directory', $configDirectory);
    ensurePrivateExistingDirOwnedByUser('workspace directory', $workspaceDirectory);

    $configGatewayBind = resolveConfigGatewayBind($configDirectory);
    $gatewayBind = envValue('OPENCLAW_GATEWAY_BIND', $configGatewayBind !== '' ? $configGatewayBind : 'lan');

    $gatewayToken = envValue('OPENCLAW_GATEWAY_TOKEN', '');
    if ($gatewayToken === '') {
        try {
            $gatewayToken = bin2hex(random_bytes(32));
        } catch (Throwable $exception) {
            fail('Unable to generate OPENCLAW_GATEWAY_TOKEN.');
        }
        putenv('OPENCLAW_GATEWAY_TOKEN=' . $gatewayToken);
        ensureDirectory(dirname($envFile));
        ensureSafeExistingDir('env file directory', dirname($envFile));
        upsertEnvVar($envFile, 'OPENCLAW_GATEWAY_TOKEN', $gatewayToken);
        fwrite(STDERR, "Generated OPENCLAW_GATEWAY_TOKEN and wrote it to $envFile." . PHP_EOL);
    }

    $configJson = $configDirectory . '/openclaw.json';
    if (!is_file($configJson)) {
        writeFileAtomically($configJson, 0600, "{ \"gateway\": { \"mode\": \"local\" } }" . PHP_EOL);
        fwrite(STDERR, "Created $configJson (minimal gateway.mode=local)." . PHP_EOL);
    }
    syncLocalControlUiOrigins($configJson, $hostGatewayPort);

    $podmanUserns = envValue('OPENCLAW_PODMAN_USERNS', 'keep-id');
    $usernsArguments = [];
    $runUserArguments = [];
    if ($podmanUserns === '' || $podmanUserns === 'auto') {
        // No user namespace arguments are needed.
    } elseif ($podmanUserns === 'keep-id') {
        $usernsArguments = ['--userns=keep-id'];
    } elseif ($podmanUserns === 'host') {
        $usernsArguments = ['--userns=host'];
    } else {
        fwrite(STDERR, "Unsupported OPENCLAW_PODMAN_USERNS=$podmanUserns (expected: keep-id, auto, host)." . PHP_EOL);
        return 2;
    }

    $runUid = currentUid();
    $runGid = (int) trim((string) runCommand(['id', '-g'], null, true)[1]);
    if ($podmanUserns === 'keep-id') {
        $runUserArguments = ['--user', $runUid . ':' . $runGid];
    } else {
        fwrite(STDERR, "Starting container without --user (OPENCLAW_PODMAN_USERNS=$podmanUserns), mounts may require ownership fixes." . PHP_EOL);
    }

    $selinuxMountOptions = '';
    $bindMountOptions = envValue('OPENCLAW_BIND_MOUNT_OPTIONS', '');
    if ($bindMountOptions === '') {
        if (trim((string) runCommand(['uname', '-s'], null, true)[1]) === 'Linux' && commandExists('getenforce')) {
            [, $selinuxMode] = runCommand(['getenforce'], null, true);
            $selinuxMode = trim($selinuxMode);
            if ($selinuxMode === 'Enforcing' || $selinuxMode === 'Permissive') {
                $selinuxMountOptions = ',Z';
            }
        }
    } else {
        $selinuxMountOptions = ltrim($bindMountOptions, ':');
        if ($selinuxMountOptions !== '') {
            $selinuxMountOptions = ',' . $selinuxMountOptions;
        }
    }

    $tokenEnvFile = createTokenEnvFile($envFile, $gatewayToken);
    register_shutdown_function(static function () use (&$tokenEnvFile): void {
        if ($tokenEnvFile !== '' && is_file($tokenEnvFile)) {
            @unlink($tokenEnvFile);
        }
    });

    $commonArguments = array_merge(
        [
            '--init',
        ],
        $usernsArguments,
        $runUserArguments,
        [
            '-e', 'HOME=/home/node',
            '-e', 'TERM=xterm-256color',
        ]
    );

    if ($runSetup) {
        $command = array_merge(
            ['podman', 'run', '--pull=' . $podmanPull, '--rm', '-it'],
            $commonArguments,
            [
                '-e', 'BROWSER=echo',
                '-e', 'NPM_CONFIG_CACHE=/home/node/.openclaw/.npm',
                '-e', 'OPENCLAW_NO_RESPAWN=1',
                '--env-file', $tokenEnvFile,
                '-v', $configDirectory . ':/home/node/.openclaw:rw' . $selinuxMountOptions,
                '-v', $workspaceDirectory . ':/home/node/.openclaw/workspace:rw' . $selinuxMountOptions,
                $openclawImage,
                'node', 'dist/index.js', 'onboard',
            ],
            $extraArguments
        );
        return runCommand($command)[0];
    }

    $command = array_merge(
        ['podman', 'run', '--pull=' . $podmanPull, '-d', '--replace', '--name', $containerName],
        $commonArguments,
        [
            '-e', 'NPM_CONFIG_CACHE=/home/node/.openclaw/.npm',
            '-e', 'OPENCLAW_NO_RESPAWN=1',
            '--env-file', $tokenEnvFile,
            '-v', $configDirectory . ':/home/node/.openclaw:rw' . $selinuxMountOptions,
            '-v', $workspaceDirectory . ':/home/node/.openclaw/workspace:rw' . $selinuxMountOptions,
            '-p', $publishHost . ':' . $hostGatewayPort . ':18789',
            '-p', $publishHost . ':' . $hostBridgePort . ':18790',
            $openclawImage,
            'node', 'dist/index.js', 'gateway', '--bind', $gatewayBind, '--port', '18789',
        ]
    );

    [$status] = runCommand($command, null, false, true);
    if ($status !== 0) {
        return $status;
    }

    echo "Container $containerName started: http://127.0.0.1:$hostGatewayPort/" . PHP_EOL;
    echo "podman exec -it $containerName openclaw dashboard --no-open" . PHP_EOL;
    echo "podman exec -it $containerName openclaw devices approve --latest  # if pairing required" . PHP_EOL;
    echo "podman logs -f $containerName" . PHP_EOL;
    if ($platformName === 'Linux') {
        echo "For auto-start/restarts, use: ./scripts/podman/setup.sh --quadlet (Quadlet + systemd user service)." . PHP_EOL;
    }

    return 0;
}

exit(main($argv));
