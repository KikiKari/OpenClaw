<?php
// abstraction-provenance: {"artifact_sha256": "7927385f54e3bbb7dcc1af9dde2e38d99c94fa7e469f4716e2cce2cbf37c9365", "source_sha256": "47740d82dac30833751ad7e0c569c7c084b01b1468243a6aebaf3f4a526f0a93", "target_language": "php"}
// pplx-refresh.sh — portiert nach php
// Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-refresh.sh
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Refresh the codespace Perplexity session from a locally-exported cookie.
//
// Usage:
//   php pplx-refresh.php [cookie-file]
//
// cookie-file defaults to ~/pplx-cookies.txt. Put your local browser's
// __Secure-next-auth.session-token value (raw), or the whole Cookie header,
// or a JSON cookie export, into that file first.
//
// Steps: ensure daemon browser -> read daemon passphrase -> inject into vault
//        -> trigger reinit -> verify authenticated.

$here = realpath(dirname(__FILE__));
$cfg = getenv('PERPLEXITY_CONFIG_DIR') ?: getenv('HOME').'/.perplexity-mcp';
$profile = getenv('PERPLEXITY_PROFILE') ?: 'codespace';
$cookie_file = $argv[1] ?? getenv('HOME').'/pplx-cookies.txt';

if (!file_exists($cookie_file) || filesize($cookie_file) == 0) {
    echo "✗ Cookie file empty/missing: $cookie_file\n";
    echo "  Export __Secure-next-auth.session-token from your local browser\n";
    echo "  (DevTools → Application → Cookies → www.perplexity.ai) into that file.\n";
    exit(1);
}

// 1. ensure the extension daemon has a usable browser (idempotent)
exec("bash \"$here/pplx-setup.sh\"", $output, $return_var);
if ($return_var !== 0) {
    exit($return_var);
}

// 2. daemon pid + vault passphrase (never guessed — read from the live daemon)
$lock = "$cfg/daemon.lock";
if (!file_exists($lock)) {
    echo "✗ no daemon.lock at $lock — is the extension running?\n";
    exit(1);
}

$lock_data = json_decode(file_get_contents($lock), true);
$pid = $lock_data['pid'];

// Check if process exists
if (!file_exists("/proc/$pid")) {
    echo "✗ daemon pid $pid not running\n";
    exit(1);
}

// Read environment variables from /proc/$pid/environ
$environ = file_get_contents("/proc/$pid/environ");
$lines = explode("\0", $environ);
$pass = '';
foreach ($lines as $line) {
    if (strpos($line, 'PERPLEXITY_VAULT_PASSPHRASE=') === 0) {
        $pass = substr($line, strlen('PERPLEXITY_VAULT_PASSPHRASE='));
        break;
    }
}

if (!$pass) {
    echo "✗ no PERPLEXITY_VAULT_PASSPHRASE in daemon env\n";
    exit(1);
}

// 3. locate the perplexity-user-mcp dist (populate npx cache if needed)
$home = getenv('HOME');
$npx_dirs = glob("$home/.npm/_npx/*perplexity-user-mcp/dist", GLOB_MARK);
$dist = '';
if (!empty($npx_dirs)) {
    $dist = $npx_dirs[0];
}

if (!$dist) {
    // Try to populate npx cache
    exec("npx -y perplexity-user-mcp --version >/dev/null 2>&1", $output, $return_var);
    $npx_dirs = glob("$home/.npm/_npx/*perplexity-user-mcp/dist", GLOB_MARK);
    if (!empty($npx_dirs)) {
        $dist = $npx_dirs[0];
    }
}

// 4. inject
$env_vars = [
    "PERPLEXITY_VAULT_PASSPHRASE=$pass",
    "PERPLEXITY_CONFIG_DIR=$cfg",
    "PERPLEXITY_PROFILE=$profile",
    "PPLX_DIST=$dist"
];

$cmd = implode(' ', $env_vars) . " node \"$here/pplx-inject.mjs\" " . escapeshellarg($cookie_file);
exec($cmd, $output, $return_var);
if ($return_var !== 0) {
    exit($return_var);
}

// 5. trigger daemon reinit
file_put_contents("$cfg/profiles/$profile/.reinit", time());
echo "→ reinit triggered, waiting for daemon...\n";

// 6. verify
$stat = "$cfg/profiles/$profile/daemon-status.json";
for ($i = 1; $i <= 20; $i++) {
    sleep(1.5);
    $auth = '';
    $tier = '';
    if (file_exists($stat)) {
        $data = json_decode(file_get_contents($stat), true);
        $auth = isset($data['authenticated']) ? $data['authenticated'] : '';
        $tier = isset($data['tier']) ? $data['tier'] : '';
    }
    if ($auth === true) {
        echo "✅ authenticated — tier: $tier\n";
        exit(0);
    }
}
echo "⚠️  not authenticated yet. Check: tail -20 $cfg/daemon.log\n";
exit(1);
?>
