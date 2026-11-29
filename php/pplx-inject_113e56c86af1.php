<?php
// abstraction-provenance: {"artifact_sha256": "7dd09897eda223cfce11884d5a8d79176bb48f207819344595d5fca03cca3b5c", "source_sha256": "9e1571035b3437fe4d1a830b7a20217de22a01508d7fc92bfed5fd58b7738b33", "target_language": "php"}
// pplx-inject.mjs — portiert nach php
// Quelle: javascript, OpenClaw@main:scripts/pplx-tools/pplx-inject.mjs
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// Inject a perplexity.ai web session (the __Secure-next-auth.session-token
// cookie exported from a local browser) into the codespace vault, so the
// extension daemon authenticates as Pro without a browser/Cloudflare login.
//
// Usage: PERPLEXITY_VAULT_PASSPHRASE=... PPLX_DIST=<dist> php pplx-inject.php <cookies-file>
// (normally invoked by pplx-refresh.sh, which resolves passphrase + dist)

$PROFILE = getenv('PERPLEXITY_PROFILE') ?: 'codespace';
$EMAIL = getenv('PPLX_EMAIL') ?: 'KarimKiki@gmx.de';

if ($argc < 2) {
    fwrite(STDERR, "usage: php pplx-inject.php <cookies-file>\n");
    exit(1);
}

$file = $argv[1];

// --- locate the perplexity-user-mcp dist and its Vault / profile chunks ---
$DIST = getenv('PPLX_DIST');
if (!$DIST || !is_dir($DIST)) {
    $home = getenv('HOME');
    $cmd = "find \"$home/.npm/_npx\" -type d -path '*perplexity-user-mcp/dist' 2>/dev/null | head -1";
    $output = shell_exec($cmd);
    $DIST = trim($output);
}

if (!$DIST || !is_dir($DIST)) {
    fwrite(STDERR, "cannot locate perplexity-user-mcp/dist (set PPLX_DIST)\n");
    exit(1);
}

function chunkFor($symbol, $entries = ["manual-login-runner.mjs", "login-runner.mjs", "cli.mjs"], $DIST) {
    foreach ($entries as $entry) {
        $srcPath = "$DIST/$entry";
        if (!file_exists($srcPath)) continue;
        $src = file_get_contents($srcPath);
        preg_match_all('/import\s*\{([^}]*)\}\s*from\s*"(\.\/chunk-[^"]+\.mjs)"/', $src, $matches, PREG_SET_ORDER);
        foreach ($matches as $m) {
            $namesRaw = explode(',', $m[1]);
            $names = [];
            foreach ($namesRaw as $nameRaw) {
                $parts = preg_split('/\s+as\s+/', trim($nameRaw));
                $names[] = trim($parts[0]);
            }
            if (in_array($symbol, $names)) {
                return "$DIST/" . substr($m[2], 2);
            }
        }
    }
    return null;
}

$vaultChunk = chunkFor("Vault", ["manual-login-runner.mjs", "login-runner.mjs", "cli.mjs"], $DIST);
$profChunk = chunkFor("getProfilePaths", ["manual-login-runner.mjs", "login-runner.mjs", "cli.mjs"], $DIST);

if (!$vaultChunk || !$profChunk) {
    fwrite(STDERR, "could not locate Vault/profile chunks in dist\n");
    exit(1);
}

// Since PHP does not support dynamic imports like JS, we'll need to include the files directly.
// This assumes that the chunks are PHP-compatible or have been transpiled appropriately.
require_once($vaultChunk);
require_once($profChunk);

// --- parse the cookie input (token / header / JSON) ---
$text = trim(file_get_contents($file));
$raw = [];

if (strpos($text, '[') === 0 || strpos($text, '{') === 0) {
    $data = json_decode($text, true);
    if (!is_array($data) && isset($data['cookies']) && is_array($data['cookies'])) {
        $raw = $data['cookies'];
    } elseif (is_array($data)) {
        $raw = $data;
    } else {
        fwrite(STDERR, "expected a JSON array of cookies\n");
        exit(1);
    }
} elseif (strpos($text, 'eyJ') === 0 && strpos($text, '=') === false && strpos($text, ';') === false) {
    $raw = [['name' => '__Secure-next-auth.session-token', 'value' => $text]];
} else {
    $pairs = preg_split('/;\s*/', $text);
    foreach ($pairs as $pair) {
        $i = strpos($pair, '=');
        if ($i !== false) {
            $name = trim(substr($pair, 0, $i));
            $value = trim(substr($pair, $i + 1));
            if ($name !== '') {
                $raw[] = ['name' => $name, 'value' => $value];
            }
        }
    }
}

function normSameSite($s) {
    $v = strtolower($s ?? '');
    if ($v === 'no_restriction' || $v === 'none') return 'None';
    if ($v === 'strict') return 'Strict';
    return 'Lax';
}

$cookies = [];
foreach ($raw as $c) {
    if (!isset($c['name']) || !isset($c['value'])) continue;
    $domain = isset($c['domain']) ? (string)$c['domain'] : '';
    if ($domain && strpos($domain, 'perplexity.ai') === false) continue;
    if (!$domain) $domain = '.perplexity.ai';
    $expires = isset($c['expires']) ? $c['expires'] : (isset($c['expirationDate']) ? $c['expirationDate'] : -1);
    $expires = is_numeric($expires) ? floor($expires) : -1;
    $cookies[] = [
        'name' => $c['name'],
        'value' => $c['value'],
        'domain' => $domain,
        'path' => $c['path'] ?? '/',
        'expires' => $expires,
        'httpOnly' => isset($c['httpOnly']) ? (bool)$c['httpOnly'] : false,
        'secure' => isset($c['secure']) ? (bool)$c['secure'] : true,
        'sameSite' => normSameSite($c['sameSite'] ?? '')
    ];
}

$names = array_map(function($c) { return $c['name']; }, $cookies);
echo "Parsed " . count($cookies) . " perplexity.ai cookies: " . implode(', ', $names) . "\n";

$hasSessionToken = false;
foreach ($names as $name) {
    if (strpos($name, '__Secure-next-auth.session-token') === 0) {
        $hasSessionToken = true;
        break;
    }
}
if (!$hasSessionToken) {
    echo "WARNING: no '__Secure-next-auth.session-token' — session likely won't authenticate.\n";
}

$paths = getProfilePaths($PROFILE);
if (!is_dir($paths['dir'])) {
    mkdir($paths['dir'], 0777, true);
}

$vault = new Vault();
$vault->set($PROFILE, 'cookies', json_encode($cookies));
$vault->set($PROFILE, 'email', $EMAIL);

if (!file_exists($paths['modelsCache'])) {
    file_put_contents($paths['modelsCache'], json_encode(['models' => []], JSON_PRETTY_PRINT));
}

recordLoginSuccess($PROFILE, [
    'tier' => 'pro',
    'loginMode' => 'manual',
    'lastLogin' => date('c')
]);

file_put_contents($paths['reinit'], strval(time()));

echo "OK: injected " . count($cookies) . " cookie(s) into vault profile '$PROFILE'.\n";
