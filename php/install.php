<?php
// abstraction-provenance: {"artifact_sha256": "1946371a9cb43f38617807217bab34f5ea11aa4eadc79a25027c8873c444b886", "source_sha256": "4a2907e2ea521dc1e81ebd6e57ee9ab2269d633101a5fe398c3b55dfc0d99040", "target_language": "php"}
// install.ps1 — portiert nach php
// Quelle: powershell, workspace@local:skills/github-clones/openclaw/scripts/install.ps1
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// OpenClaw Installer for Windows (PHP port)
// Usage: php install.php [--install-method=npm] [--tag=latest] [--git-dir=...] [--no-onboard] [--no-git-update] [--dry-run]

use function getenv;
use function implode;
use function in_array;
use function is_dir;
use function is_executable;
use function is_file;
use function proc_close;
use function proc_open;
use function realpath;
use function shell_exec;
use function sprintf;
use function str_replace;
use function strlen;
use function strpos;
use function strtolower;
use function trim;

// Colors
$ACCENT = "\033[38;2;255;77;77m";    // coral-bright
$SUCCESS = "\033[38;2;0;229;204m";    // cyan-bright
$WARN = "\033[38;2;255;176;32m";     // amber
$ERROR = "\033[38;2;230;57;70m";     // coral-mid
$MUTED = "\033[38;2;90;100;128m";    // text-muted
$NC = "\033[0m";                     // No Color

// Parse command-line arguments
$installMethod = 'npm';
$tag = 'latest';
$gitDir = getenv('USERPROFILE') . '/openclaw';
$noOnboard = false;
$noGitUpdate = false;
$dryRun = false;

$argv = array_slice($argv, 1);
foreach ($argv as $arg) {
    if (strpos($arg, '--install-method=') === 0) {
        $installMethod = substr($arg, strlen('--install-method='));
    } elseif (strpos($arg, '--tag=') === 0) {
        $tag = substr($arg, strlen('--tag='));
    } elseif (strpos($arg, '--git-dir=') === 0) {
        $gitDir = substr($arg, strlen('--git-dir='));
    } elseif ($arg === '--no-onboard') {
        $noOnboard = true;
    } elseif ($arg === '--no-git-update') {
        $noGitUpdate = true;
    } elseif ($arg === '--dry-run') {
        $dryRun = true;
    }
}

function writeHost(string $message, string $level = 'info'): void {
    global $ACCENT, $SUCCESS, $WARN, $ERROR, $MUTED, $NC;
    $msg = match ($level) {
        'success' => "$SUCCESS✓$NC $message",
        'warn' => "$WARN!$NC $message",
        'error' => "$ERROR✗$NC $message",
        default => "$MUTED·$NC $message",
    };
    echo $msg . PHP_EOL;
}

function writeBanner(): void {
    global $ACCENT, $MUTED, $NC;
    writeHost('');
    writeHost("${ACCENT}  🦞 OpenClaw Installer$NC", 'info');
    writeHost("${MUTED}  All your chats, one OpenClaw.$NC", 'info');
    writeHost('');
}

function getExecutionPolicyStatus(): array {
    $policy = trim(shell_exec('powershell -Command "Get-ExecutionPolicy" 2>&1'));
    if ($policy === 'Restricted' || $policy === 'AllSigned') {
        return ['Blocked' => true, 'Policy' => $policy];
    }
    return ['Blocked' => false, 'Policy' => $policy];
}

function isAdministrator(): bool {
    $cmd = 'powershell -Command "[Security.Principal.WindowsIdentity]::GetCurrent()"';
    $output = trim(shell_exec($cmd . ' 2>&1'));
    if (empty($output)) {
        return false;
    }
    $cmd = 'powershell -Command "([Security.Principal.WindowsPrincipal]([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)"';
    $result = trim(shell_exec($cmd . ' 2>&1'));
    return $result === 'True';
}

function ensureExecutionPolicy(): bool {
    $status = getExecutionPolicyStatus();
    if ($status['Blocked']) {
        writeHost("PowerShell execution policy is set to: {$status['Policy']}", 'warn');
        writeHost("This prevents scripts like npm.ps1 from running.", 'warn');
        writeHost('');

        // Try to set execution policy for current process
        $cmd = 'powershell -Command "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process -ErrorAction Stop"';
        $output = shell_exec($cmd . ' 2>&1');
        if (empty($output)) {
            writeHost("Set execution policy to RemoteSigned for current process", 'success');
            return true;
        }

        writeHost("Could not automatically set execution policy", 'error');
        writeHost('');
        writeHost("To fix this, run:", 'info');
        writeHost('  powershell -Command "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope Process"', 'info');
        writeHost('');
        writeHost("Or run PowerShell as Administrator and execute:", 'info');
        writeHost('  powershell -Command "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine"', 'info');
        return false;
    }
    return true;
}

function getCommandOutput(string $command): ?string {
    $output = shell_exec($command . ' 2>&1');
    if ($output === null) {
        return null;
    }
    return trim($output);
}

function getCommandExists(string $command): bool {
    $output = shell_exec("where $command 2>&1");
    return $output !== null && trim($output) !== '' && strpos($output, 'Could not find file') === false;
}

function getNodeVersion(): ?string {
    $version = getCommandOutput('node --version');
    if ($version && strpos($version, 'v') === 0) {
        return substr($version, 1);
    }
    return null;
}

function getNpmVersion(): ?string {
    return getCommandOutput('npm --version');
}

function installNode(): bool {
    writeHost("Node.js not found", 'info');
    writeHost("Installing Node.js...", 'info');

    // Try winget first
    if (getCommandExists('winget')) {
        writeHost("  Using winget...", 'info');
        $cmd = 'winget install OpenJS.NodeJS.LTS --accept-package-agreements --accept-source-agreements 2>&1';
        $output = shell_exec($cmd);
        if ($output === null || trim($output) === '') {
            // Refresh PATH
            $machinePath = getenv('PATH', true);
            $userPath = getenv('PATH', false);
            $newPath = $machinePath . ';' . $userPath;
            putenv("PATH=$newPath");
            $_ENV['PATH'] = $newPath;
            writeHost("  Node.js installed via winget", 'success');
            return true;
        }
        writeHost("  Winget install failed: $output", 'warn');
    }

    // Try chocolatey
    if (getCommandExists('choco')) {
        writeHost("  Using chocolatey...", 'info');
        $cmd = 'choco install nodejs-lts -y 2>&1';
        $output = shell_exec($cmd);
        if ($output === null || trim($output) === '') {
            $machinePath = getenv('PATH', true);
            $userPath = getenv('PATH', false);
            $newPath = $machinePath . ';' . $userPath;
            putenv("PATH=$newPath");
            $_ENV['PATH'] = $newPath;
            writeHost("  Node.js installed via chocolatey", 'success');
            return true;
        }
        writeHost("  Chocolatey install failed: $output", 'warn');
    }

    // Try scoop
    if (getCommandExists('scoop')) {
        writeHost("  Using scoop...", 'info');
        $cmd = 'scoop install nodejs-lts 2>&1';
        $output = shell_exec($cmd);
        if ($output === null || trim($output) === '') {
            $machinePath = getenv('PATH', true);
            $userPath = getenv('PATH', false);
            $newPath = $machinePath . ';' . $userPath;
            putenv("PATH=$newPath");
            $_ENV['PATH'] = $newPath;
            writeHost("  Node.js installed via scoop", 'success');
            return true;
        }
        writeHost("  Scoop install failed: $output", 'warn');
    }

    writeHost("Could not install Node.js automatically", 'error');
    writeHost("Please install Node.js 22+ manually from: https://nodejs.org", 'info');
    return false;
}

function ensureNode(): bool {
    $nodeVersion = getNodeVersion();
    if ($nodeVersion) {
        $parts = explode('.', $nodeVersion);
        $major = (int)$parts[0];
        if ($major >= 22) {
            writeHost("Node.js v$nodeVersion found", 'success');
            return true;
        }
        writeHost("Node.js v$nodeVersion found, but need v22+", 'warn');
    }
    return installNode();
}

function getGitVersion(): ?string {
    return getCommandOutput('git --version');
}

function installGit(): bool {
    writeHost("Git not found", 'info');

    if (getCommandExists('winget')) {
        writeHost("  Installing Git via winget...", 'info');
        $cmd = 'winget install Git.Git --accept-package-agreements --accept-source-agreements 2>&1';
        $output = shell_exec($cmd);
        if ($output === null || trim($output) === '') {
            $machinePath = getenv('PATH', true);
            $userPath = getenv('PATH', false);
            $newPath = $machinePath . ';' . $userPath;
            putenv("PATH=$newPath");
            $_ENV['PATH'] = $newPath;
            writeHost("  Git installed", 'success');
            return true;
        }
        writeHost("  Winget install failed", 'warn');
    }

    writeHost("Please install Git for Windows from: https://git-scm.com", 'error');
    return false;
}

function ensureGit(): bool {
    $gitVersion = getGitVersion();
    if ($gitVersion) {
        writeHost("$gitVersion found", 'success');
        return true;
    }
    return installGit();
}

function resolvePackageInstallSpec(string $target): string {
    $trimmed = trim($target);
    if ($trimmed === '' || $trimmed === null) {
        return 'openclaw@latest';
    }
    if (strtolower($trimmed) === 'main') {
        return 'github:openclaw/openclaw#main';
    }
    if (strpos($trimmed, '://') !== false ||
        strpos($trimmed, '#') !== false ||
        preg_match('/^(file|github|git\+ssh|git\+https|git\+http|git\+file|npm):/', $trimmed)
    ) {
        return $trimmed;
    }
    return "openclaw@$trimmed";
}

function installOpenClawNpm(string $target): bool {
    $installSpec = resolvePackageInstallSpec($target);
    writeHost("Installing OpenClaw ($installSpec)...", 'info');

    $cmd = "npm install -g $installSpec --no-fund --no-audit 2>&1";
    $output = shell_exec($cmd);
    if ($output === null || trim($output) === '') {
        writeHost("OpenClaw installed", 'success');
        return true;
    }
    writeHost("npm install failed: $output", 'error');
    return false;
}

function installOpenClawGit(string $repoDir, bool $update): bool {
    writeHost("Installing OpenClaw from git...", 'info');

    if (!is_dir($repoDir)) {
        writeHost("  Cloning repository...", 'info');
        $cmd = "git clone https://github.com/openclaw/openclaw.git $repoDir 2>&1";
        $output = shell_exec($cmd);
        if ($output !== null && trim($output) !== '') {
            writeHost("  Clone failed: $output", 'warn');
            return false;
        }
    } elseif ($update) {
        writeHost("  Updating repository...", 'info');
        $cmd = "git -C $repoDir pull --rebase 2>&1";
        $output = shell_exec($cmd);
        if ($output !== null && trim($output) !== '') {
            writeHost("  Update failed: $output", 'warn');
            return false;
        }
    }

    // Install pnpm if not present
    if (!getCommandExists('pnpm')) {
        writeHost("  Installing pnpm...", 'info');
        $cmd = 'npm install -g pnpm 2>&1';
        $output = shell_exec($cmd);
        if ($output !== null && trim($output) !== '') {
            writeHost("  pnpm install failed: $output", 'warn');
        }
    }

    // Install dependencies
    writeHost("  Installing dependencies...", 'info');
    $cmd = "pnpm install --dir $repoDir 2>&1";
    $output = shell_exec($cmd);
    if ($output !== null && trim($output) !== '') {
        writeHost("  Dependency install failed: $output", 'warn');
    }

    // Build
    writeHost("  Building...", 'info');
    $cmd = "pnpm --dir $repoDir build 2>&1";
    $output = shell_exec($cmd);
    if ($output !== null && trim($output) !== '') {
        writeHost("  Build failed: $output", 'warn');
    }

    // Create wrapper
    $wrapperDir = getenv('USERPROFILE') . '/.local/bin';
    if (!is_dir($wrapperDir)) {
        mkdir($wrapperDir, 0755, true);
    }

    $wrapperContent = "@echo off\nnode \"%~dp0..\\openclaw\\dist\\entry.js\" %*\n";
    file_put_contents($wrapperDir . '/openclaw.cmd', $wrapperContent);

    writeHost("OpenClaw installed", 'success');
    return true;
}

function addToPath(string $path): void {
    $currentPath = getenv('PATH', false);
    if ($currentPath === false) {
        $currentPath = '';
    }
    if (strpos($currentPath, $path) === false) {
        $newPath = $currentPath . ';' . $path;
        putenv("PATH=$newPath");
        $_ENV['PATH'] = $newPath;
        writeHost("Added $path to user PATH", 'info');
    }
}

// Main
writeBanner();

writeHost("Windows detected", 'success');

// Check and handle execution policy FIRST, before any npm calls
if (!ensureExecutionPolicy()) {
    writeHost('');
    writeHost("Installation cannot continue due to execution policy restrictions", 'error');
    exit(1);
}

if (!ensureNode()) {
    exit(1);
}

if ($installMethod === 'git') {
    if (!ensureGit()) {
        exit(1);
    }

    if ($dryRun) {
        writeHost("[DRY RUN] Would install OpenClaw from git to $gitDir", 'info');
    } else {
        installOpenClawGit($gitDir, !$noGitUpdate);
    }
} else {
    // npm method
    if (!ensureGit()) {
        writeHost("Git is required for npm installs. Please install Git and try again.", 'warn');
    }

    if ($dryRun) {
        writeHost("[DRY RUN] Would install OpenClaw via npm (" . resolvePackageInstallSpec($tag) . ")", 'info');
    } else {
        if (!installOpenClawNpm($tag)) {
            exit(1);
        }
    }
}

// Try to add npm global bin to PATH
try {
    $npmPrefix = getCommandOutput('npm config get prefix');
    if ($npmPrefix && is_dir($npmPrefix)) {
        addToPath($npmPrefix);
    }
} catch (Exception $e) {
    // Ignore
}

if (!$noOnboard && !$dryRun) {
    writeHost('');
    writeHost("Run 'openclaw onboard' to complete setup", 'info');
}

writeHost('');
writeHost("🦞 OpenClaw installed successfully!", 'success');
