<?php
// abstraction-provenance: {"artifact_sha256": "5b33377dfc72e222c16b53b5888ba4693bf82137c9656d9ebe8d3861c8ef7fe1", "source_sha256": "53a6908a18055c2a46b63b5da3ddbf4ea5f6b1867c1482c1dcc8903c3ab7b89a", "target_language": "php"}
// setup.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/podman/setup.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
// Einmalige Einrichtung eines rootless OpenClaw-Hosts mit Podman. Das Skript
// verwendet durchgehend den aktuellen nicht privilegierten Benutzer und legt
// Konfiguration standardmäßig unter ~/.openclaw ab.

function fail(string $message): never
{
    fwrite(STDERR, $message . PHP_EOL);
    exit(1);
}

function envValue(string $name, string $default = ''): string
{
    $value = getenv($name);
    return $value === false ? $default : $value;
}

function commandExists(string $name): bool
{
    $path = envValue('PATH');
    foreach (explode(PATH_SEPARATOR, $path) as $directory) {
        $directory = $directory === '' ? '.' : $directory;
        if (is_file($directory . DIRECTORY_SEPARATOR . $name)
            && is_executable($directory . DIRECTORY_SEPARATOR . $name)) {
            return true;
        }
    }
    return false;
}

function runCommand(array $arguments, bool $quiet = false): int
{
    $null = $quiet ? @fopen('/dev/null', 'w') : null;
    $descriptors = [
        0 => STDIN,
        1 => $quiet ? $null : STDOUT,
        2 => $quiet ? $null : STDERR,
    ];

    $process = @proc_open($arguments, $descriptors, $pipes);
    if (!is_resource($process)) {
        if (is_resource($null)) {
            fclose($null);
        }
        return 127;
    }

    $status = proc_close($process);
    if (is_resource($null)) {
        fclose($null);
    }
    return $status;
}

function captureCommand(array $arguments): array
{
    $process = @proc_open(
        $arguments,
        [0 => STDIN, 1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
        $pipes
    );

    if (!is_resource($process)) {
        return ['', 127];
    }

    $stdout = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    stream_get_contents($pipes[2]);
    fclose($pipes[2]);

    return [$stdout === false ? '' : $stdout, proc_close($process)];
}

function runOrFail(array $arguments): void
{
    $status = runCommand($arguments);
    if ($status !== 0) {
        exit($status);
    }
}

function currentUid(): int
{
    if (function_exists('posix_geteuid')) {
        return posix_geteuid();
    }

    [$output, $status] = captureCommand(['id', '-u']);
    return $status === 0 ? (int) trim($output) : -1;
}

function currentUser(): string
{
    if (function_exists('posix_getpwuid')) {
        $entry = posix_getpwuid(currentUid());
        if (is_array($entry) && isset($entry['name'])) {
            return $entry['name'];
        }
    }

    [$output, $status] = captureCommand(['id', '-un']);
    return $status === 0 ? trim($output) : envValue('USER');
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

    foreach (explode('/', $value) as $segment) {
        if ($segment === '.' || $segment === '..') {
            fail("Invalid $label: dot path segments are not allowed.");
        }
    }
}

function validateMountSourcePath(string $label, string $value): void
{
    validateAbsolutePath($label, $value);
    if (str_contains($value, ':')) {
        fail("Invalid $label: ':' is not allowed in Podman bind-mount source paths.");
    }
}

function validateContainerName(string $value): void
{
    validateSingleLineValue('container name', $value);
    if (!preg_match('/^[A-Za-z0-9][A-Za-z0-9_.-]*$/', $value)) {
        fail("Invalid container name: $value");
    }
}

function validateImageName(string $value): void
{
    validateSingleLineValue('image name', $value);

    foreach ([
        'oci-archive:',
        'docker-archive:',
        'dir:',
        'oci:',
        'containers-storage:',
        'docker-daemon:',
        'archive:',
    ] as $prefix) {
        if (str_starts_with($value, $prefix)) {
            fail("Invalid image name: transport prefixes are not allowed: $value");
        }
    }

    if (!preg_match('/^[A-Za-z0-9][A-Za-z0-9._\/:@-]*$/', $value)) {
        fail("Invalid image name: $value");
    }
}

function ensureSafeExistingDir(string $label, string $directory): void
{
    validateAbsolutePath($label, $directory);

    if (!is_dir($directory)) {
        fail("Missing $label: $directory");
    }
    if (is_link($directory)) {
        fail("Unsafe $label: symlinks are not allowed ($directory)");
    }
}

function ensurePrivateExistingDirOwnedByUser(string $label, string $directory): void
{
    ensureSafeExistingDir($label, $directory);

    $stat = @stat($directory);
    if ($stat === false || (string) $stat['uid'] !== (string) currentUid()) {
        fail("Unsafe $label: not owned by current user ($directory)");
    }

    if (($stat['mode'] & 0022) !== 0) {
        fail("Unsafe $label: group/other writable ($directory)");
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

    $temporary = @tempnam(dirname($file), '.tmp.');
    if ($temporary === false) {
        fail("Unable to create temporary file in " . dirname($file));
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

function resolveUserHome(string $user): string
{
    if (commandExists('getent')) {
        [$output, $status] = captureCommand(['getent', 'passwd', $user]);
        if ($status === 0 && $output !== '') {
            $fields = explode(':', strtok($output, "\n"));
            if (isset($fields[5])) {
                $home = $fields[5];
                if ($home !== '') {
                    return $home;
                }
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

function generateTokenHex32(): string
{
    return bin2hex(random_bytes(32));
}

function seedLocalControlUiOrigins(string $file, string $port): void
{
    ensureSafeWriteFilePath('config file', $file);

    if (!commandExists('python3')) {
        fwrite(STDERR, "Warning: python3 not found; unable to seed gateway.controlUi.allowedOrigins in $file." . PHP_EOL);
        return;
    }

    $contents = @file_get_contents($file);
    if ($contents === false) {
        return;
    }

    try {
        $data = json_decode($contents, false, 512, JSON_THROW_ON_ERROR);
    } catch (JsonException $exception) {
        fwrite(
            STDERR,
            "Warning: unable to seed gateway.controlUi.allowedOrigins in $file: existing config is not strict JSON ({$exception->getMessage()}). Leaving file unchanged." . PHP_EOL
        );
        return;
    }

    if (!$data instanceof stdClass) {
        fwrite(STDERR, "$file: expected top-level object" . PHP_EOL);
        return;
    }

    if (!property_exists($data, 'gateway')) {
        $data->gateway = new stdClass();
    }
    if (!$data->gateway instanceof stdClass) {
        fwrite(STDERR, "$file: expected gateway object" . PHP_EOL);
        return;
    }

    $gateway = $data->gateway;
    if (!property_exists($gateway, 'mode')) {
        $gateway->mode = 'local';
    }
    if (!property_exists($gateway, 'controlUi')) {
        $gateway->controlUi = new stdClass();
    }
    if (!$gateway->controlUi instanceof stdClass) {
        fwrite(STDERR, "$file: expected gateway.controlUi object" . PHP_EOL);
        return;
    }

    $controlUi = $gateway->controlUi;
    $allowed = $controlUi->allowedOrigins ?? null;
    $desired = [
        "http://127.0.0.1:$port",
        "http://localhost:$port",
    ];
    $cleaned = [];

    if (is_array($allowed)) {
        foreach ($allowed as $origin) {
            if (!is_string($origin)) {
                continue;
            }

            $normalized = trim($origin);
            if ($normalized === '') {
                continue;
            }

            if (str_starts_with($normalized, 'http://')) {
                $hostPort = substr($normalized, strlen('http://'));
                $host = explode(':', $hostPort, 2)[0];
                if ($host === '127.0.0.1' || $host === 'localhost') {
                    continue;
                }
            }

            $cleaned[] = $normalized;
        }
    }

    $controlUi->allowedOrigins = array_merge($cleaned, $desired);
    $encoded = json_encode(
        $data,
        JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE
    );

    if ($encoded === false) {
        return;
    }

    $temporary = @tempnam(dirname($file), '.config.tmp.');
    if ($temporary === false) {
        return;
    }

    if (@file_put_contents($temporary, $encoded . "\n") === false) {
        @unlink($temporary);
        return;
    }

    @chmod($temporary, 0600);
    if (!@rename($temporary, $file)) {
        @unlink($temporary);
    }
}

function upsertEnvVar(string $file, string $key, string $value): void
{
    ensureSafeWriteFilePath('env file', $file);

    $temporary = @tempnam(dirname($file), '.env.tmp.');
    if ($temporary === false) {
        fail("Unable to create temporary env file in " . dirname($file));
    }

    if (is_file($file)) {
        $contents = @file_get_contents($file);
        if ($contents === false) {
            @unlink($temporary);
            fail("Unable to read env file: $file");
        }

        $lines = preg_split('/(?<=\n)/', $contents, -1, PREG_SPLIT_NO_EMPTY);
        if ($lines === false) {
            $lines = [];
        }

        $found = false;
        $output = '';
        foreach ($lines as $line) {
            $withoutNewline = rtrim($line, "\r\n");
            if (str_starts_with($withoutNewline, $key . '=')) {
                $output .= $key . '=' . $value . "\n";
                $found = true;
            } else {
                $output .= $line;
            }
        }

        if (!$found) {
            $output .= $key . '=' . $value . "\n";
        }
    } else {
        $output = $key . '=' . $value . "\n";
    }

    if (@file_put_contents($temporary, $output) === false || !@rename($temporary, $file)) {
        @unlink($temporary);
        fail("Unable to update env file: $file");
    }
    @chmod($file, 0600);
}

$scriptDirectory = __DIR__;
$defaultRepoPath = realpath(dirname($scriptDirectory, 2));
$repoPath = envValue('OPENCLAW_REPO_PATH', $defaultRepoPath === false ? dirname($scriptDirectory, 2) : $defaultRepoPath);
$runScriptSource = $repoPath . '/scripts/run-openclaw-podman.sh';
$quadletTemplate = $repoPath . '/scripts/podman/openclaw.container.in';

$openclawUser = currentUser();
$openclawHome = envValue('HOME');
$configDirectory = envValue('OPENCLAW_CONFIG_DIR');
$workspaceDirectory = envValue('OPENCLAW_WORKSPACE_DIR');
$image = envValue('OPENCLAW_PODMAN_IMAGE', envValue('OPENCLAW_IMAGE', 'openclaw:local'));
$containerName = envValue('OPENCLAW_PODMAN_CONTAINER', 'openclaw');
$platformName = php_uname('s');
$hostGatewayPort = envValue('OPENCLAW_PODMAN_GATEWAY_HOST_PORT', envValue('OPENCLAW_GATEWAY_PORT', '18789'));
$quadletGatewayPort = '18789';

$installQuadlet = false;
foreach (array_slice($argv, 1) as $argument) {
    if ($argument === '--quadlet') {
        $installQuadlet = true;
    } elseif ($argument === '--container') {
        $installQuadlet = false;
    }
}

$quadletSetting = envValue('OPENCLAW_PODMAN_QUADLET');
if ($quadletSetting !== '') {
    $normalizedSetting = strtolower($quadletSetting);
    if (in_array($normalizedSetting, ['1', 'yes', 'true'], true)) {
        $installQuadlet = true;
    } elseif (in_array($normalizedSetting, ['0', 'no', 'false'], true)) {
        $installQuadlet = false;
    }
}

if ($installQuadlet && $platformName !== 'Linux') {
    fail('--quadlet is only supported on Linux with systemd user services.');
}

$seedGatewayPort = $installQuadlet ? $quadletGatewayPort : $hostGatewayPort;

if (!commandExists('podman')) {
    fwrite(STDERR, "Missing dependency: podman" . PHP_EOL);
    exit(1);
}

if (currentUid() === 0) {
    fwrite(STDERR, "Run scripts/podman/setup.sh as your normal user so Podman stays rootless." . PHP_EOL);
    exit(1);
}

if ($image === 'openclaw:local' && !is_file($repoPath . '/Dockerfile')) {
    fwrite(STDERR, "Dockerfile not found at $repoPath. Set OPENCLAW_REPO_PATH to the repo root." . PHP_EOL);
    exit(1);
}
if (!is_file($runScriptSource)) {
    fwrite(STDERR, "Launch script not found at $runScriptSource." . PHP_EOL);
    exit(1);
}

if ($openclawHome === '') {
    $openclawHome = resolveUserHome($openclawUser);
}
if ($openclawHome === '') {
    fwrite(STDERR, "Unable to resolve HOME for user $openclawUser." . PHP_EOL);
    exit(1);
}
if ($configDirectory === '') {
    $configDirectory = $openclawHome . '/.openclaw';
}
if ($workspaceDirectory === '') {
    $workspaceDirectory = $configDirectory . '/workspace';
}

validateAbsolutePath('home directory', $openclawHome);
validateMountSourcePath('config directory', $configDirectory);
validateMountSourcePath('workspace directory', $workspaceDirectory);
validateContainerName($containerName);
validateImageName($image);
validatePort('gateway host port', $hostGatewayPort);
validatePort('seed gateway port', $seedGatewayPort);

foreach ([$configDirectory, $workspaceDirectory] as $directory) {
    if (!is_dir($directory) && !@mkdir($directory, 0700, true) && !is_dir($directory)) {
        fail("Unable to create directory: $directory");
    }
    @chmod($directory, 0700);
}

ensurePrivateExistingDirOwnedByUser('config directory', $configDirectory);
ensurePrivateExistingDirOwnedByUser('workspace directory', $workspaceDirectory);

$buildArguments = [];
$aptPackages = envValue('OPENCLAW_DOCKER_APT_PACKAGES');
$extensions = envValue('OPENCLAW_EXTENSIONS');

if ($aptPackages !== '') {
    $buildArguments[] = '--build-arg';
    $buildArguments[] = 'OPENCLAW_DOCKER_APT_PACKAGES=' . $aptPackages;
}
if ($extensions !== '') {
    $buildArguments[] = '--build-arg';
    $buildArguments[] = 'OPENCLAW_EXTENSIONS=' . $extensions;
}

if ($image === 'openclaw:local') {
    echo "Building image $image ..." . PHP_EOL;
    runOrFail(array_merge(
        ['podman', 'build', '-t', $image, '-f', $repoPath . '/Dockerfile'],
        $buildArguments,
        [$repoPath]
    ));
} else {
    if (runCommand(['podman', 'image', 'exists', $image], true) === 0) {
        echo "Using existing image $image" . PHP_EOL;
    } else {
        echo "Pulling image $image ..." . PHP_EOL;
        runOrFail(['podman', 'pull', $image]);
    }
}

$envFile = $configDirectory . '/.env';
if (!is_file($envFile)) {
    $token = generateTokenHex32();
    writeFileAtomically($envFile, 0600, "OPENCLAW_GATEWAY_TOKEN=$token\n");
    echo "Generated OPENCLAW_GATEWAY_TOKEN and wrote it to $envFile" . PHP_EOL;
}
upsertEnvVar($envFile, 'OPENCLAW_PODMAN_CONTAINER', $containerName);
upsertEnvVar($envFile, 'OPENCLAW_PODMAN_IMAGE', $image);

$configJson = $configDirectory . '/openclaw.json';
if (!is_file($configJson)) {
    $initialConfig = <<<JSON
{
  "gateway": {
    "mode": "local",
        "controlUi": {
          "allowedOrigins": [
        "http://127.0.0.1:$seedGatewayPort",
        "http://localhost:$seedGatewayPort"
      ]
    }
  }
}

JSON;
    writeFileAtomically($configJson, 0600, $initialConfig);
    echo "Wrote minimal config to $configJson" . PHP_EOL;
}
seedLocalControlUiOrigins($configJson, $seedGatewayPort);

if ($installQuadlet) {
    $quadletDirectory = $openclawHome . '/.config/containers/systemd';
    $quadletDestination = $quadletDirectory . '/openclaw.container';

    echo "Installing Quadlet to $quadletDestination ..." . PHP_EOL;

    if (!is_dir($quadletDirectory) && !@mkdir($quadletDirectory, 0777, true) && !is_dir($quadletDirectory)) {
        fail("Unable to create directory: $quadletDirectory");
    }
    ensureSafeExistingDir('quadlet directory', $quadletDirectory);

    $template = @file_get_contents($quadletTemplate);
    if ($template === false) {
        fail("Unable to read Quadlet template: $quadletTemplate");
    }

    $renderedTemplate = strtr($template, [
        '{{OPENCLAW_HOME}}' => $openclawHome,
        '{{OPENCLAW_CONFIG_DIR}}' => $configDirectory,
        '{{OPENCLAW_WORKSPACE_DIR}}' => $workspaceDirectory,
        '{{IMAGE_NAME}}' => $image,
        '{{CONTAINER_NAME}}' => $containerName,
    ]);

    writeFileAtomically($quadletDestination, 0644, $renderedTemplate);

    if (commandExists('systemctl')) {
        echo "Reloading and starting user service..." . PHP_EOL;
        $reloadStatus = runCommand(['systemctl', '--user', 'daemon-reload']);
        $startStatus = $reloadStatus === 0
            ? runCommand(['systemctl', '--user', 'start', 'openclaw.service'])
            : $reloadStatus;

        if ($reloadStatus === 0 && $startStatus === 0) {
            echo "Quadlet installed and service started." . PHP_EOL;
        } else {
            fwrite(STDERR, "Quadlet installed, but automatic start failed." . PHP_EOL);
            fwrite(STDERR, "Try: systemctl --user daemon-reload && systemctl --user start openclaw.service" . PHP_EOL);
            if (commandExists('loginctl')) {
                fwrite(STDERR, 'For boot persistence on headless hosts, you may also need: sudo loginctl enable-linger ' . $openclawUser . PHP_EOL);
            }
        }
    } else {
        echo "systemctl not found; Quadlet installed but not started." . PHP_EOL;
    }
} else {
    echo "Container setup complete." . PHP_EOL;
}

echo PHP_EOL;
echo "Next:" . PHP_EOL;
echo "  ./scripts/run-openclaw-podman.sh launch" . PHP_EOL;
echo "  ./scripts/run-openclaw-podman.sh launch setup" . PHP_EOL;
echo "  openclaw --container $containerName dashboard --no-open" . PHP_EOL;
