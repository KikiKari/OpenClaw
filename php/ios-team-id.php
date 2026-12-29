<?php
// abstraction-provenance: {"artifact_sha256": "f8ea9b7d4aa9470897642dc25b4dce5697d3fb25fc836de28a0e56d565951c5a", "source_sha256": "ff0a573c1d18ce8554e3d7311f3c2ae463c9664ad4b824e0cb5888b499733213", "target_language": "php"}
// ios-team-id.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-team-id.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function runCommand(array $command, ?string $stdin = null): string
{
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['file', '/dev/null', 'w'],
    ];

    try {
        $process = proc_open($command, $descriptors, $pipes);
    } catch (Throwable $e) {
        return '';
    }

    if (!is_resource($process)) {
        return '';
    }

    if ($stdin !== null) {
        fwrite($pipes[0], $stdin);
    }
    fclose($pipes[0]);

    $output = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    proc_close($process);

    return $output === false ? '' : $output;
}

function pythonString($value): string
{
    if ($value === null) {
        return 'None';
    }
    if ($value === true) {
        return 'True';
    }
    if ($value === false) {
        return 'False';
    }
    if (is_string($value) || is_numeric($value)) {
        return (string) $value;
    }
    if (is_array($value)) {
        return '[]';
    }
    if (is_object($value)) {
        return '{}';
    }

    return '';
}

function pythonTruthy($value): bool
{
    if ($value === null || $value === false) {
        return false;
    }
    if (is_string($value)) {
        return $value !== '';
    }
    if (is_numeric($value)) {
        return (float) $value != 0.0;
    }
    if (is_array($value)) {
        return count($value) > 0;
    }

    return true;
}

function stripWhitespace(string $value): string
{
    $trimmed = preg_replace('/^\s+|\s+$/u', '', $value);
    return $trimmed === null ? trim($value) : $trimmed;
}

$teamIds = [];
$teamIsFree = [];
$teamNames = [];

function appendTeam(string $candidateId, string $candidateIsFree, string $candidateName): void
{
    global $teamIds, $teamIsFree, $teamNames;

    $candidateId = str_replace("\r", '', $candidateId);
    $candidateIsFree = str_replace("\r", '', $candidateIsFree);
    $candidateName = str_replace("\r", '', $candidateName);

    if ($candidateId === '') {
        return;
    }

    if (in_array($candidateId, $teamIds, true)) {
        return;
    }

    $teamIds[] = $candidateId;
    $teamIsFree[] = $candidateIsFree;
    $teamNames[] = $candidateName;
}

function loadTeamsFromXcodePreferences(): void
{
    $home = getenv('HOME');
    $plistPath = ($home === false ? '' : $home) . '/Library/Preferences/com.apple.dt.Xcode.plist';

    if (!is_file($plistPath)) {
        return;
    }

    $json = runCommand(['plutil', '-extract', 'IDEProvisioningTeams', 'json', '-o', '-', $plistPath]);
    $data = json_decode($json);

    if (!is_object($data)) {
        return;
    }

    foreach (get_object_vars($data) as $teams) {
        if (!is_array($teams)) {
            continue;
        }

        foreach ($teams as $team) {
            if (!is_object($team)) {
                continue;
            }

            $fields = get_object_vars($team);
            $teamId = stripWhitespace(pythonString($fields['teamID'] ?? ''));
            if ($teamId === '') {
                continue;
            }

            $isFree = pythonTruthy($fields['isFreeProvisioningTeam'] ?? false) ? '1' : '0';
            $teamName = stripWhitespace(str_replace("\t", ' ', pythonString($fields['teamName'] ?? '')));
            appendTeam($teamId, $isFree, $teamName);
        }
    }
}

function loadTeamsFromLegacyDefaultsKey(): void
{
    $output = runCommand(['defaults', 'read', 'com.apple.dt.Xcode', 'IDEProvisioningTeamIdentifiers']);

    if (preg_match_all('/[A-Z0-9]{10}/', $output, $matches)) {
        foreach ($matches[0] as $team) {
            appendTeam($team, '0', '');
        }
    }
}

function loadTeamsFromXcodeManagedProfiles(): void
{
    $home = getenv('HOME');
    $profilesDir = ($home === false ? '' : $home) . '/Library/MobileDevice/Provisioning Profiles';

    if (!is_dir($profilesDir)) {
        return;
    }

    $teams = [];

    foreach (glob($profilesDir . '/*.mobileprovision') ?: [] as $profilePath) {
        if (!is_file($profilePath)) {
            continue;
        }

        $plist = runCommand(['security', 'cms', '-D', '-i', $profilePath]);
        if ($plist === '') {
            continue;
        }

        $tempPath = tempnam(sys_get_temp_dir(), 'ios-team-id-');
        if ($tempPath === false) {
            continue;
        }

        file_put_contents($tempPath, $plist);
        $json = runCommand(['plutil', '-extract', 'TeamIdentifier', 'json', '-o', '-', $tempPath]);
        unlink($tempPath);

        $teamIdentifiers = json_decode($json);
        if (is_array($teamIdentifiers)) {
            foreach ($teamIdentifiers as $team) {
                $teams[] = pythonString($team);
            }
        }
    }

    $teams = array_values(array_unique($teams, SORT_STRING));
    sort($teams, SORT_STRING);

    foreach ($teams as $team) {
        appendTeam($team, '0', '');
    }
}

function hasXcodeAccount(): bool
{
    $home = getenv('HOME');
    $plistPath = ($home === false ? '' : $home) . '/Library/Preferences/com.apple.dt.Xcode.plist';

    if (!is_file($plistPath)) {
        return false;
    }

    $accounts = runCommand(['defaults', 'read', 'com.apple.dt.Xcode', 'DVTDeveloperAccountManagerAppleIDLists']);

    return $accounts !== ''
        && strpos($accounts, 'does not exist') === false
        && strpos($accounts, 'identifier') !== false;
}

function failWithMessage(string $message): void
{
    fwrite(STDERR, $message);
    exit(1);
}

$developmentTeam = getenv('IOS_DEVELOPMENT_TEAM');
if ($developmentTeam !== false && $developmentTeam !== '') {
    fwrite(STDOUT, $developmentTeam . "\n");
    exit(0);
}

$preferredTeam = getenv('IOS_PREFERRED_TEAM_ID');
if ($preferredTeam === false) {
    $preferredTeam = getenv('OPENCLAW_IOS_DEFAULT_TEAM_ID');
}
if ($preferredTeam === false) {
    $preferredTeam = 'Y5PE65HELJ';
}

$preferredTeamName = getenv('IOS_PREFERRED_TEAM_NAME');
if ($preferredTeamName === false) {
    $preferredTeamName = '';
}

$allowKeychainFallback = getenv('IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK');
if ($allowKeychainFallback === false) {
    $allowKeychainFallback = '0';
}

$preferNonFreeTeam = getenv('IOS_PREFER_NON_FREE_TEAM');
if ($preferNonFreeTeam === false) {
    $preferNonFreeTeam = '1';
}

$preferredTeam = str_replace("\r", '', $preferredTeam);
$preferredTeamName = str_replace("\r", '', $preferredTeamName);

loadTeamsFromXcodePreferences();
loadTeamsFromLegacyDefaultsKey();

if (count($teamIds) === 0) {
    loadTeamsFromXcodeManagedProfiles();
}

if (count($teamIds) === 0 && $allowKeychainFallback === '1') {
    $identities = runCommand(['security', 'find-identity', '-p', 'codesigning', '-v']);

    if (preg_match_all('/\(([A-Z0-9]{10})\)/', $identities, $matches)) {
        foreach ($matches[1] as $team) {
            appendTeam($team, '0', '');
        }
    }
}

if (count($teamIds) === 0) {
    if (hasXcodeAccount()) {
        failWithMessage(
            "An Apple account is signed in to Xcode, but no Team ID could be resolved.\n" .
            "\n" .
            "On Xcode 16+, team data is not written until you build a project.\n" .
            "To fix this, do ONE of the following:\n" .
            "\n" .
            "  1. Open the iOS project in Xcode, select your Team in Signing &\n" .
            "     Capabilities, and build once. Then re-run this script.\n" .
            "\n" .
            "  2. Set your Team ID directly:\n" .
            "       export IOS_DEVELOPMENT_TEAM=<your-10-char-team-id>\n" .
            "     Find your Team ID at: https://developer.apple.com/account#MembershipDetailsCard\n"
        );
    }

    if ($allowKeychainFallback === '1') {
        failWithMessage("No Apple Team ID found. Open Xcode or install signing certificates first.\n");
    }

    failWithMessage(
        "No Apple Team ID found in Xcode accounts. Open Xcode → Settings → Accounts and sign in, then retry.\n" .
        "(Set IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK=1 to allow keychain-only team detection.)\n"
    );
}

foreach ($teamIds as $teamId) {
    if ($teamId === $preferredTeam) {
        fwrite(STDOUT, $teamId . "\n");
        exit(0);
    }
}

if ($preferredTeamName !== '') {
    $preferredTeamNameLower = function_exists('mb_strtolower')
        ? mb_strtolower($preferredTeamName, 'UTF-8')
        : strtolower($preferredTeamName);

    foreach ($teamIds as $index => $teamId) {
        $teamNameLower = function_exists('mb_strtolower')
            ? mb_strtolower($teamNames[$index], 'UTF-8')
            : strtolower($teamNames[$index]);

        if ($teamNameLower === $preferredTeamNameLower) {
            fwrite(STDOUT, $teamId . "\n");
            exit(0);
        }
    }
}

if ($preferNonFreeTeam === '1') {
    foreach ($teamIds as $index => $teamId) {
        if ($teamIsFree[$index] === '0') {
            fwrite(STDOUT, $teamId . "\n");
            exit(0);
        }
    }
}

fwrite(STDOUT, $teamIds[0] . "\n");
