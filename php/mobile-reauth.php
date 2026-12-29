<?php
// abstraction-provenance: {"artifact_sha256": "52d11379074b7d1406d72b3ce7df6c61a0e46cb5a6d2fccda7cd1de7268bb273", "source_sha256": "d3300ba4e9de67693d9b48d74a23cb8af1dbdb0cdb126acf48178f9d3b36b39a", "target_language": "php"}
// mobile-reauth.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/mobile-reauth.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
// Mobile-friendly Claude Code re-authentication
// Designed for use via SSH from Termux
//
// This script handles the authentication flow in a way that works
// from a mobile device by:
// 1. Checking if auth is needed
// 2. Running claude setup-token for long-lived auth
// 3. Outputting URLs that can be easily opened on phone

function commandString(array $command): string
{
    return implode(' ', array_map('escapeshellarg', $command));
}

function runCaptured(array $command): array
{
    $process = proc_open(
        commandString($command),
        [
            0 => ['file', 'php://stdin', 'r'],
            1 => ['pipe', 'w'],
            2 => ['file', '/dev/null', 'w'],
        ],
        $pipes
    );

    if (!is_resource($process)) {
        return ['', 1];
    }

    $output = stream_get_contents($pipes[1]);
    fclose($pipes[1]);

    return [$output === false ? '' : $output, proc_close($process)];
}

function runInherited(array $command): int
{
    $process = proc_open(
        commandString($command),
        [
            0 => STDIN,
            1 => STDOUT,
            2 => STDERR,
        ],
        $pipes
    );

    if (!is_resource($process)) {
        return 1;
    }

    return proc_close($process);
}

$scriptDir = __DIR__;

echo "=== Claude Code Mobile Re-Auth ===\n\n";

echo "Checking auth status...\n";
[$authOutput, $authExitCode] = runCaptured([$scriptDir . '/claude-auth-status.sh', 'simple']);
$authStatus = rtrim($authOutput, "\n");
if ($authExitCode !== 0) {
    $authStatus .= 'ERROR';
}

switch ($authStatus) {
    case 'OK':
        echo "\033[0;32mAuth is valid!\033[0m\n";
        $exitCode = runInherited([$scriptDir . '/claude-auth-status.sh', 'full']);
        exit($exitCode);
    case 'CLAUDE_EXPIRING':
    case 'OPENCLAW_EXPIRING':
        echo "\033[1;33mAuth is expiring soon.\033[0m\n\n";
        break;
    default:
        echo "\033[0;31mAuth needs refresh.\033[0m\n\n";
        break;
}

echo "Starting long-lived token setup...\n\n";
echo "\033[0;36mInstructions:\033[0m\n";
echo "1. Open this URL on your phone:\n\n";
echo "   \033[0;36mhttps://console.anthropic.com/settings/api-keys\033[0m\n\n";
echo "2. Sign in if needed\n";
echo "3. Create a new API key or use existing 'Claude Code' key\n";
echo "4. Copy the key (starts with sk-ant-...)\n";
echo "5. When prompted below, paste the key\n\n";
echo "Press Enter when ready to continue...\n";

if (fgets(STDIN) === false) {
    exit(1);
}

echo "\n";
echo "Running 'claude setup-token'...\n";
echo "(Follow the prompts and paste your API key when asked)\n\n";

if (runInherited(['claude', 'setup-token']) === 0) {
    echo "\n";
    echo "\033[0;32mAuthentication successful!\033[0m\n\n";

    $exitCode = runInherited([$scriptDir . '/claude-auth-status.sh', 'full']);
    if ($exitCode !== 0) {
        exit($exitCode);
    }

    [$activeOutput, $activeExitCode] = runCaptured(['systemctl', '--user', 'is-active', 'openclaw']);
    if ($activeExitCode === 0) {
        echo "\n";
        echo "Restarting openclaw service...\n";

        $exitCode = runInherited(['systemctl', '--user', 'restart', 'openclaw']);
        if ($exitCode !== 0) {
            exit($exitCode);
        }

        echo "\033[0;32mService restarted.\033[0m\n";
    }
} else {
    echo "\n";
    echo "\033[0;31mAuthentication failed.\033[0m\n";
    echo "Please try again or check the Claude Code documentation.\n";
    exit(1);
}
