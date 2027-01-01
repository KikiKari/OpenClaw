<?php
// abstraction-provenance: {"artifact_sha256": "226b763f486b34be878eae74762a8cecf097682b2b2ed4aa907a5353260459fd", "source_sha256": "cb5f3c66f2f8ef6dd2ba9a71832aceb3d4c3af596567dad4241cf94d8e3fd8ba", "target_language": "php"}
// setup-auth-system.sh — portiert nach php
// Quelle: shell, Manager: setup-auth-system.sh
// Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py
// Setup OpenClaw Auth Management System
// Run this once to set up:
// 1. Long-lived Claude Code token
// 2. Auth monitoring with notifications
// 3. Instructions for Termux widgets

error_reporting(E_ALL);
ini_set('display_errors', '1');

$scriptDir = dirname(__FILE__);

echo "=== OpenClaw Auth System Setup ===\n";
echo "\n";

// Step 1: Check current auth status
echo "Step 1: Checking current auth status...\n";
$statusScript = "$scriptDir/claude-auth-status.sh";
exec("$statusScript full", $output, $returnCode);
echo "\n";

// Step 2: Set up long-lived token
echo "Step 2: Long-lived token setup\n";
echo "\n";
echo "Option A: Use 'claude setup-token' (recommended)\n";
echo "  - Creates a long-lived API token\n";
echo "  - No daily re-auth needed\n";
echo "  - Run: claude setup-token\n";
echo "\n";
echo "Would you like to set up a long-lived token now? [y/N]\n";
$setupToken = trim(fread(STDIN, 1024) ?? '');

if (preg_match('/^[Yy]$/', $setupToken)) {
    echo "\n";
    echo "Opening https://console.anthropic.com/settings/api-keys\n";
    echo "Create a new key or copy existing one, then paste below.\n";
    echo "\n";
    exec('claude setup-token', $output, $returnCode);
}

echo "\n";

// Step 3: Set up auth monitoring
echo "Step 3: Auth monitoring setup\n";
echo "\n";
echo "The auth monitor checks expiry every 30 minutes and notifies you.\n";
echo "\n";
echo "Configure notification channels:\n";
echo "\n";

// Check for ntfy
echo "  ntfy.sh: Free push notifications to your phone\n";
echo "  1. Install ntfy app on your phone\n";
echo "  2. Subscribe to a topic (e.g., 'openclaw-alerts')\n";
echo "\n";
echo "Enter ntfy.sh topic (or leave blank to skip):\n";
$ntfyTopic = trim(fread(STDIN, 1024) ?? '');

// Phone notification
echo "\n";
echo "  OpenClaw message: Send warning via OpenClaw itself\n";
echo "Enter your phone number for alerts (or leave blank to skip):\n";
$phoneNumber = trim(fread(STDIN, 1024) ?? '');

// Update service file
$serviceFile = "$scriptDir/systemd/openclaw-auth-monitor.service";
if (file_exists($serviceFile)) {
    if ($ntfyTopic !== '') {
        $content = file_get_contents($serviceFile);
        $content = preg_replace('/# Environment=NOTIFY_NTFY=.*\|/', "Environment=NOTIFY_NTFY=$ntfyTopic|", $content);
        file_put_contents($serviceFile, $content);
    }
    if ($phoneNumber !== '') {
        $content = file_get_contents($serviceFile);
        $content = preg_replace('/# Environment=NOTIFY_PHONE=.*\|/', "Environment=NOTIFY_PHONE=$phoneNumber|", $content);
        file_put_contents($serviceFile, $content);
    }
}

// Install systemd units
echo "\n";
echo "Installing systemd timer...\n";
$homeDir = $_SERVER['HOME'] ?? getcwd();
$unitDir = "$homeDir/.config/systemd/user";
mkdir($unitDir, 0777, true);
copy("$scriptDir/systemd/openclaw-auth-monitor.service", "$unitDir/openclaw-auth-monitor.service");
copy("$scriptDir/systemd/openclaw-auth-monitor.timer", "$unitDir/openclaw-auth-monitor.timer");
exec('systemctl --user daemon-reload');
exec('systemctl --user enable --now openclaw-auth-monitor.timer');

echo "Auth monitor installed and running.\n";
echo "\n";

// Step 4: Termux widget setup
echo "Step 4: Termux widget setup (for phone)\n";
echo "\n";
echo "To set up quick auth from your phone:\n";
echo "\n";
echo "1. Install Termux and Termux:Widget from F-Droid\n";
echo "2. Create ~/.shortcuts/ directory in Termux:\n";
echo "   mkdir -p ~/.shortcuts\n";
echo "\n";
echo "3. Copy the widget scripts:\n";
echo "   scp $scriptDir/termux-quick-auth.sh phone:~/.shortcuts/ClawdAuth\n";
echo "   scp $scriptDir/termux-auth-widget.sh phone:~/.shortcuts/ClawdAuth-Full\n";
echo "\n";
echo "4. Make them executable on phone:\n";
echo "   ssh phone 'chmod +x ~/.shortcuts/Clawd*'\n";
echo "\n";
echo "5. Add Termux:Widget to your home screen\n";
echo "6. Tap the widget to see your auth scripts\n";
echo "\n";
echo "The quick widget (ClawdAuth) shows status and opens auth URL if needed.\n";
echo "The full widget (ClawdAuth-Full) provides guided re-auth flow.\n";
echo "\n";

// Summary
echo "=== Setup Complete ===\n";
echo "\n";
echo "What's configured:\n";
echo "  - Auth status: $scriptDir/claude-auth-status.sh\n";
echo "  - Mobile re-auth: $scriptDir/mobile-reauth.sh\n";
echo "  - Auth monitor: systemctl --user status openclaw-auth-monitor.timer\n";
echo "\n";
echo "Quick commands:\n";
echo "  Check auth:  $scriptDir/claude-auth-status.sh\n";
echo "  Re-auth:     $scriptDir/mobile-reauth.sh\n";
echo "  Test monitor: $scriptDir/auth-monitor.sh\n";
echo "\n";
