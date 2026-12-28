<?php
// abstraction-provenance: {"artifact_sha256": "d6f09b8e72c67257eaab7eac045bfed38d4b3f03ffa6464c277aaff0912082f8", "source_sha256": "3c82de39b963e31592918456342c499f4e6477d2ee7404f215a5685c6d02674c", "target_language": "php"}
// ios-asc-keychain-setup.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-asc-keychain-setup.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
/**
 * Port of scripts/ios-asc-keychain-setup.sh
 *
 * Usage:
 *   scripts/ios-asc-keychain-setup.php --key-path /path/to/AuthKey_XXXXXX.p8 --issuer-id <issuer-uuid> [options]
 *
 * Required:
 *   --key-path <path>      Path to App Store Connect API key (.p8)
 *   --issuer-id <uuid>     App Store Connect issuer ID
 *
 * Optional:
 *   --key-id <id>          API key ID (auto-detected from AuthKey_<id>.p8 if omitted)
 *   --service <name>       Keychain service name (default: openclaw-asc-key)
 *   --account <name>       Keychain account name (default: $USER or $LOGNAME)
 *   --write-env            Upsert non-secret env vars into apps/ios/fastlane/.env
 *   --env-file <path>      Override env file path used with --write-env
 *   -h, --help             Show this help
 *
 * Example:
 *   scripts/ios-asc-keychain-setup.php \
 *     --key-path "$HOME/keys/AuthKey_ABC1234567.p8" \
 *     --issuer-id "00000000-1111-2222-3333-444444444444" \
 *     --write-env
 */

// Exit codes mirror the original shell script.
const EXIT_OK = 0;
const EXIT_USAGE = 1;
const EXIT_KEY_FILE_NOT_FOUND = 1;
const EXIT_EMPTY_KEY = 1;
const EXIT_KEY_ID_UNRESOLVED = 1;
const EXIT_ACCOUNT_UNRESOLVED = 1;

const DEFAULT_SERVICE = 'openclaw-asc-key';

/**
 * Writes a single non-secret environment variable into an env file,
 * replacing any existing line with the same key.
 *
 * @param string $file
 * @param string $key
 * @param string $value
 */
function upsertEnvLine(string $file, string $key, string $value): void
{
    $tmp = tempnam(sys_get_temp_dir(), 'ios-asc-keychain') . '.tmp';
    if (!is_file($file)) {
        file_put_contents($tmp, "$key=$value\n", FILE_APPEND);
        rename($tmp, $file);
        return;
    }

    $lines = file($file, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
    $updated = false;

    foreach ($lines as $line) {
        if (str_starts_with($line, $key . '=')) {
            $lines[] = "$key=$value";
            $updated = true;
            continue;
        }
        $lines[] = $line;
    }

    if (!$updated) {
        $lines[] = "$key=$value";
    }

    file_put_contents($tmp, implode("\n", $lines) . "\n");
    rename($tmp, $file);
}

/**
 * Removes a single environment variable line from an env file.
 *
 * @param string $file
 * @param string $key
 */
function deleteEnvLine(string $file, string $key): void
{
    if (!is_file($file)) {
        return;
    }

    $lines = array_filter(
        file($file, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES),
        static fn (string $line): bool => !str_starts_with($line, $key . '=')
    );

    file_put_contents($tmp = tempnam(sys_get_temp_dir(), 'ios-asc-keychain') . '.tmp', implode("\n", $lines) . "\n");
    rename($tmp, $file);
}

/**
 * Reads the entire contents of the App Store Connect API key file.
 */
function readApiKeyFile(string $keyPath): string
{
    if (!is_file($keyPath)) {
        fwrite(STDERR, "Key file not found: {$keyPath}\n");
        exit(EXIT_KEY_FILE_NOT_FOUND);
    }

    $keyContent = file_get_contents($keyPath);
    if ($keyContent === false || trim($keyContent) === '') {
        fwrite(STDERR, "Key file is empty: {$keyPath}\n");
        exit(EXIT_EMPTY_KEY);
    }

    return $keyContent;
}

/**
 * Infers the API key ID from a filename of the form AuthKey_<id>.p8.
 */
function inferKeyIdFromFilename(string $keyPath): ?string
{
    $filename = basename($keyPath);
    if (preg_match('/^AuthKey_([A-Za-z0-9]+)\.p8$/', $filename, $matches)) {
        return $matches[1];
    }

    return null;
}

/**
 * Stores the private key in the macOS Keychain.
 *
 * @param string $account
 * @param string $service
 * @param string $keyContent
 */
function storeKeyInKeychain(string $account, string $service, string $keyContent): void
{
    exec(
        sprintf(
            'security add-generic-password -a %s -s %s -w %s -U >/dev/null 2>&1',
            escapeshellarg($account),
            escapeshellarg($service),
            escapeshellarg($keyContent)
        ),
        $output,
        $returnCode
    );

    if ($returnCode !== 0) {
        fwrite(STDERR, "Failed to store API key in macOS Keychain (service='{$service}', account='{$account}').\n");
        exit(EXIT_KEYCHAIN_STORE_FAILED);
    }
}

/**
 * Prints the export command lines for Fastlane.
 */
function printExportInstructions(string $keyId, string $issuerId, string $service, string $account): void
{
    echo "Export these vars for Fastlane:\n";
    echo "ASC_KEY_ID=$keyId\n";
    echo "ASC_ISSUER_ID=$issuerId\n";
    echo "ASC_KEYCHAIN_SERVICE=$service\n";
    echo "ASC_KEYCHAIN_ACCOUNT=$account\n";
}

/**
 * Parses command line arguments.
 *
 * @return array<string, mixed>
 */
function parseArguments(array $argv): array
{
    $options = [
        'key-path' => '',
        'key-id' => '',
        'issuer-id' => '',
        'service' => DEFAULT_SERVICE,
        'account' => '',
        'write-env' => false,
        'env-file' => '',
    ];

    $i = 1;
    while ($i < count($argv)) {
        $arg = $argv[$i];

        switch (true) {
            case $arg === '-h' || $arg === '--help':
                usage();
                exit(EXIT_OK);

            case $arg === '--key-path':
                $options['key-path'] = $i + 1 < count($argv) ? $argv[$i + 1] : '';
                $i += 2;
                break;

            case $arg === '--key-id':
                $options['key-id'] = $i + 1 < count($argv) ? $argv[$i + 1] : '';
                $i += 2;
                break;

            case $arg === '--issuer-id':
                $options['issuer-id'] = $i + 1 < count($argv) ? $argv[$i + 1] : '';
                $i += 2;
                break;

            case $arg === '--service':
                $options['service'] = $i + 1 < count($argv) ? $argv[$i + 1] : '';
                $i += 2;
                break;

            case $arg === '--account':
                $options['account'] = $i + 1 < count($argv) ? $argv[$i + 1] : '';
                $i += 2;
                break;

            case $arg === '--write-env':
                $options['write-env'] = true;
                $i++;
                break;

            case $arg === '--env-file':
                $options['env-file'] = $i + 1 < count($argv) ? $argv[$i + 1] : '';
                $i += 2;
                break;

            default:
                fwrite(STDERR, "Unknown argument: {$arg}\n");
                usage();
                exit(EXIT_USAGE);
        }
    }

    return $options;
}

/**
 * Prints the usage text and exits.
 */
function usage(): void
{
    echo <<<'EOF'
Usage:
  scripts/ios-asc-keychain-setup.php --key-path /path/to/AuthKey_XXXXXX.p8 --issuer-id <issuer-uuid> [options]

Required:
  --key-path <path>      Path to App Store Connect API key (.p8)
  --issuer-id <uuid>     App Store Connect issuer ID

Optional:
  --key-id <id>          API key ID (auto-detected from AuthKey_<id>.p8 if omitted)
  --service <name>       Keychain service name (default: openclaw-asc-key)
  --account <name>       Keychain account name (default: $USER or $LOGNAME)
  --write-env            Upsert non-secret env vars into apps/ios/fastlane/.env
  --env-file <path>      Override env file path used with --write-env
  -h, --help             Show this help

Example:
  scripts/ios-asc-keychain-setup.php \
    --key-path "$HOME/keys/AuthKey_ABC1234567.p8" \
    --issuer-id "00000000-1111-2222-3333-444444444444" \
    --write-env
EOF;
}

/**
 * @param array<string, mixed> $options
 */
function main(array $options): void
{
    $keyPath = $options['key-path'];
    $issuerId = $options['issuer-id'];

    if ($keyPath === '' || $issuerId === '') {
        fwrite(STDERR, "Missing required arguments.\n");
        usage();
        exit(EXIT_USAGE);
    }

    $keyContent = readApiKeyFile($keyPath);

    $keyId = $options['key-id'];
    if ($keyId === '') {
        $keyId = inferKeyIdFromFilename($keyPath);
        if ($keyId === null) {
            fwrite(STDERR, "Could not infer --key-id from filename '{$keyPath}'. Pass --key-id explicitly.\n");
            exit(EXIT_KEY_ID_UNRESOLVED);
        }
    }

    $account = $options['account'];
    if ($account === '') {
        $account = getenv('USER') ?: getenv('LOGNAME');
        if ($account === false || $account === '') {
            fwrite(STDERR, "Could not determine Keychain account. Pass --account explicitly.\n");
            exit(EXIT_ACCOUNT_UNRESOLVED);
        }
    }

    storeKeyInKeychain($account, $options['service'], $keyContent);

    printExportInstructions($keyId, $issuerId, $options['service'], $account);

    if ($options['write-env']) {
        $envFile = $options['env-file'] ?: dirname(__DIR__) . '/apps/ios/fastlane/.env';

        if (!is_dir(dirname($envFile))) {
            mkdir(dirname($envFile), 0777, true);
        }
        touch($envFile);

        upsertEnvLine($envFile, 'ASC_KEY_ID', $keyId);
        upsertEnvLine($envFile, 'ASC_ISSUER_ID', $issuerId);
        upsertEnvLine($envFile, 'ASC_KEYCHAIN_SERVICE', $options['service']);
        upsertEnvLine($envFile, 'ASC_KEYCHAIN_ACCOUNT', $account);
        // Remove file/path based keys so Keychain is used by default.
        deleteEnvLine($envFile, 'ASC_KEY_PATH');
        deleteEnvLine($envFile, 'ASC_KEY_CONTENT');
        deleteEnvLine($envFile, 'APP_STORE_CONNECT_API_KEY_PATH');

        echo "\nUpdated env file: {$envFile}\n";
    }
}

$options = parseArguments($_SERVER['argv'] ?? []);
main($options);
