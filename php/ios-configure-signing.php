<?php
// abstraction-provenance: {"artifact_sha256": "e55bd9f904e80bc5b8d6b08940a63c7b63654c9c5fd7746d01cecfe3c412483b", "source_sha256": "7434e7c15cfe10e1fe7ca6ae3d5c90b97676c2406bffe4c136681d81534dc3f1", "target_language": "php"}
// ios-configure-signing.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-configure-signing.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
// iOS-Signing-Konfiguration (Portierung von scripts/ios-configure-signing.sh).
// Erzeugt apps/ios/.local-signing.xcconfig anhand der erkannten Team-ID.

error_reporting(E_ALL);

$rootDir = dirname(__DIR__);
$iosDir = $rootDir . '/apps/ios';
$teamIdScript = $rootDir . '/scripts/ios-team-id.sh';
$localSigningFile = $iosDir . '/.local-signing.xcconfig';

/** Entspricht `tr '[:upper:]' '[:lower:]'` gefolgt von
 *  `sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//; s/-+/-/g'`. */
function sanitize_identifier_segment(string $raw): string
{
    $raw = strtolower($raw);
    $raw = preg_replace('/[^a-z0-9]+/', '-', $raw);
    $raw = preg_replace('/^-+/', '', $raw);
    $raw = preg_replace('/-+$/', '', $raw);
    $raw = preg_replace('/-+/', '-', $raw);
    if ($raw === '') {
        $raw = 'local';
    }
    return $raw;
}

/** Entspricht `tr '[:upper:]' '[:lower:]'` gefolgt von
 *  `sed -E 's/[^a-z0-9.-]+/-/g; s/\.+/./g; s/^-+//; s/[.-]+$//'`. */
function normalize_bundle_id(string $raw): string
{
    $raw = strtolower($raw);
    $raw = preg_replace('/[^a-z0-9.-]+/', '-', $raw);
    $raw = preg_replace('/\.+/', '.', $raw);
    $raw = preg_replace('/^-+/', '', $raw);
    $raw = preg_replace('/[.-]+$/', '', $raw);
    if ($raw === '') {
        $raw = 'ai.openclaw.ios.test.local';
    }
    return $raw;
}

/** Führt $script aus, verwirft stderr und liefert [Exit-Code, stdout]. */
function run_helper(string $script): array
{
    $pipes = [];
    $process = proc_open(
        escapeshellarg($script),
        [1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
        $pipes
    );
    if (!is_resource($process)) {
        return [1, ''];
    }

    $stdout = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    // stderr verwerfen (entspricht 2>/dev/null).
    stream_get_contents($pipes[2]);
    fclose($pipes[2]);

    $exitCode = proc_close($process);
    return [$exitCode, $stdout === false ? '' : $stdout];
}

/** Aktueller Benutzername, entspricht `id -un 2>/dev/null || true`. */
function current_username(): string
{
    if (function_exists('posix_geteuid')) {
        $entry = posix_getpwuid(posix_geteuid());
        if (is_array($entry) && isset($entry['name'])) {
            return (string)$entry['name'];
        }
    }
    $output = @shell_exec('id -un 2>/dev/null');
    if (is_string($output)) {
        return rtrim($output, "\n");
    }
    return '';
}

/** Umgebungsvariable als String (leer, wenn nicht gesetzt). */
function env_string(string $name): string
{
    $value = getenv($name);
    return $value === false ? '' : $value;
}

if (!is_executable($teamIdScript)) {
    fwrite(STDERR, "ERROR: Missing team detection helper: {$teamIdScript}\n");
    exit(1);
}

[$teamIdExitCode, $teamIdOutput] = run_helper($teamIdScript);
if ($teamIdExitCode !== 0) {
    if (env_string('IOS_SIGNING_REQUIRED') === '1') {
        // Erneut ausführen, damit die Fehlerausgabe des Helpers sichtbar wird.
        passthru(escapeshellarg($teamIdScript), $passthruExitCode);
        exit(1);
    }

    fwrite(STDERR, "WARN: Unable to detect an Apple Team ID; keeping existing iOS signing override (if any).\n");
    exit(0);
}
// Command Substitution entfernt abschließende Zeilenumbrüche.
$teamId = rtrim($teamIdOutput, "\n");

$bundleSuffixEnv = env_string('OPENCLAW_IOS_BUNDLE_SUFFIX');
if ($bundleSuffixEnv !== '') {
    $identitySource = $bundleSuffixEnv;
} else {
    $identitySource = env_string('USER');
    if ($identitySource === '') {
        $identitySource = current_username();
    }
    $teamSegment = sanitize_identifier_segment($teamId);
    $identitySource = $identitySource . '-' . $teamSegment;
}
$bundleSuffix = sanitize_identifier_segment($identitySource);

$bundleBase = env_string('OPENCLAW_IOS_APP_BUNDLE_ID');
if ($bundleBase === '') {
    $bundleBase = env_string('OPENCLAW_IOS_BUNDLE_ID_BASE');
}
if ($bundleBase === '') {
    $bundleBase = 'ai.openclaw.ios.test.' . $bundleSuffix;
}
$bundleBase = normalize_bundle_id($bundleBase);

$shareBundleId = env_string('OPENCLAW_IOS_SHARE_BUNDLE_ID');
if ($shareBundleId === '') {
    $shareBundleId = $bundleBase . '.share';
}
$activityWidgetBundleId = env_string('OPENCLAW_IOS_ACTIVITY_WIDGET_BUNDLE_ID');
if ($activityWidgetBundleId === '') {
    $activityWidgetBundleId = $bundleBase . '.activitywidget';
}
$watchAppBundleId = env_string('OPENCLAW_IOS_WATCH_APP_BUNDLE_ID');
if ($watchAppBundleId === '') {
    $watchAppBundleId = $bundleBase . '.watchkitapp';
}
$watchExtensionBundleId = env_string('OPENCLAW_IOS_WATCH_EXTENSION_BUNDLE_ID');
if ($watchExtensionBundleId === '') {
    $watchExtensionBundleId = $watchAppBundleId . '.extension';
}

$codeSignStyle = env_string('OPENCLAW_IOS_CODE_SIGN_STYLE');
if ($codeSignStyle === '') {
    $codeSignStyle = 'Automatic';
}
$appProfile = env_string('OPENCLAW_IOS_APP_PROFILE');
$shareProfile = env_string('OPENCLAW_IOS_SHARE_PROFILE');
$watchAppProfile = env_string('OPENCLAW_IOS_WATCH_APP_PROFILE');
$watchExtensionProfile = env_string('OPENCLAW_IOS_WATCH_EXTENSION_PROFILE');

$content = <<<EOF
// Auto-generated by scripts/ios-configure-signing.sh.
// This file is local-only and should not be committed.
// Override values with env vars if needed:
// OPENCLAW_IOS_APP_BUNDLE_ID / OPENCLAW_IOS_BUNDLE_ID_BASE
// OPENCLAW_IOS_SHARE_BUNDLE_ID / OPENCLAW_IOS_ACTIVITY_WIDGET_BUNDLE_ID
// OPENCLAW_IOS_WATCH_APP_BUNDLE_ID / OPENCLAW_IOS_WATCH_EXTENSION_BUNDLE_ID
// OPENCLAW_IOS_CODE_SIGN_STYLE / OPENCLAW_IOS_APP_PROFILE / OPENCLAW_IOS_SHARE_PROFILE
// OPENCLAW_IOS_WATCH_APP_PROFILE / OPENCLAW_IOS_WATCH_EXTENSION_PROFILE
OPENCLAW_CODE_SIGN_STYLE = {$codeSignStyle}
OPENCLAW_DEVELOPMENT_TEAM = {$teamId}
// Keep legacy key for compatibility with older signing config paths.
OPENCLAW_IOS_SELECTED_TEAM = {$teamId}
OPENCLAW_APP_BUNDLE_ID = {$bundleBase}
OPENCLAW_SHARE_BUNDLE_ID = {$shareBundleId}
OPENCLAW_ACTIVITY_WIDGET_BUNDLE_ID = {$activityWidgetBundleId}
OPENCLAW_WATCH_APP_BUNDLE_ID = {$watchAppBundleId}
OPENCLAW_WATCH_EXTENSION_BUNDLE_ID = {$watchExtensionBundleId}
OPENCLAW_APP_PROFILE = {$appProfile}
OPENCLAW_SHARE_PROFILE = {$shareProfile}
OPENCLAW_WATCH_APP_PROFILE = {$watchAppProfile}
OPENCLAW_WATCH_EXTENSION_PROFILE = {$watchExtensionProfile}

EOF;

$tmpDir = env_string('TMPDIR');
if ($tmpDir === '') {
    $tmpDir = '/tmp';
}
$tmpFile = tempnam($tmpDir, 'openclaw-ios-signing');
if ($tmpFile === false) {
    fwrite(STDERR, "ERROR: Unable to create a temporary file in {$tmpDir}\n");
    exit(1);
}

if (file_put_contents($tmpFile, $content) === false) {
    fwrite(STDERR, "ERROR: Unable to write signing config to {$tmpFile}\n");
    @unlink($tmpFile);
    exit(1);
}

if (is_file($localSigningFile) && file_get_contents($localSigningFile) === $content) {
    @unlink($tmpFile);
    echo "iOS signing config already up to date: team={$teamId} app={$bundleBase}\n";
    exit(0);
}

if (!@rename($tmpFile, $localSigningFile)) {
    fwrite(STDERR, "ERROR: Unable to move signing config into place: {$localSigningFile}\n");
    @unlink($tmpFile);
    exit(1);
}
echo "Configured iOS signing: team={$teamId} app={$bundleBase}\n";
