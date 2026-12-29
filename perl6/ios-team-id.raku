#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "4ac2cf32c910e4c1de594052ed0ecc8b45f4e913c47184296521e85590e36791", "source_sha256": "ff0a573c1d18ce8554e3d7311f3c2ae463c9664ad4b824e0cb5888b499733213", "target_language": "perl6"}
# ios-team-id.sh — portiert nach perl6
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/ios-team-id.sh
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

sub capture(*@cmd, :$input = '', :$binary = False) {
    my $proc = try { run |@cmd, :out, :err, :in };
    return ('', '', 127) unless $proc;

    my $bytes = $input ~~ Blob ?? $input !! $input.encode('utf8');
    $proc.in.write($bytes);
    $proc.in.close;

    my $stdout = $proc.out.slurp(:bin);
    my $stderr = $proc.err.slurp(:bin);
    my $exitcode = $proc.exitcode;

    return (
        $binary ?? $stdout !! $stdout.decode('utf8'),
        $stderr.decode('utf8'),
        $exitcode
    );
}

my $development-team = %*ENV<IOS_DEVELOPMENT_TEAM> // '';
if $development-team.chars {
    $*OUT.say($development-team);
    exit 0;
}

my $preferred-team = %*ENV<IOS_PREFERRED_TEAM_ID>
    // %*ENV<OPENCLAW_IOS_DEFAULT_TEAM_ID>
    // 'Y5PE65HELJ';
my $preferred-team-name = %*ENV<IOS_PREFERRED_TEAM_NAME> // '';
my $allow-keychain-fallback = %*ENV<IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK> // '0';
my $prefer-non-free-team = %*ENV<IOS_PREFER_NON_FREE_TEAM> // '1';

$preferred-team = $preferred-team.subst("\r", '', :g);
$preferred-team-name = $preferred-team-name.subst("\r", '', :g);

my @team-ids;
my @team-is-free;
my @team-names;

sub command-exists(Str $candidate --> Bool) {
    return False unless $candidate.chars;
    my ($stdout, $stderr, $status) = capture(
        'sh', '-c', 'command -v "$1" >/dev/null 2>&1', 'sh', $candidate
    );
    return $status == 0;
}

my $python-cmd = '';
my @python-candidates;
@python-candidates.push(%*ENV<IOS_PYTHON_BIN>)
    if (%*ENV<IOS_PYTHON_BIN> // '').chars;
@python-candidates.append('python3', 'python', '/usr/bin/python3');

for @python-candidates -> $candidate {
    if command-exists($candidate) {
        $python-cmd = $candidate;
        last;
    }
}

sub append-team(Str $candidate-id, Str $candidate-is-free, Str $candidate-name) {
    my $id = $candidate-id.subst("\r", '', :g);
    my $is-free = $candidate-is-free.subst("\r", '', :g);
    my $name = $candidate-name.subst("\r", '', :g);

    return unless $id.chars;
    return if @team-ids.grep(* eq $id).elems;

    @team-ids.push($id);
    @team-is-free.push($is-free);
    @team-names.push($name);
}

my $python-json = q:to/PYTHON_JSON/;
import json
import sys

try:
    data = json.load(sys.stdin)
except Exception:
    raise SystemExit(0)

if not isinstance(data, dict):
    raise SystemExit(0)

for teams in data.values():
    if not isinstance(teams, list):
        continue
    for team in teams:
        if not isinstance(team, dict):
            continue
        team_id = str(team.get("teamID", "")).strip()
        if not team_id:
            continue
        is_free = "1" if bool(team.get("isFreeProvisioningTeam", False)) else "0"
        team_name = str(team.get("teamName", "")).replace("\t", " ").strip()
        print(f"{team_id}\t{is_free}\t{team_name}")
PYTHON_JSON

sub load-teams-from-xcode-preferences() {
    my $home = %*ENV<HOME> // '';
    my $plist-path = "$home/Library/Preferences/com.apple.dt.Xcode.plist";
    return unless $plist-path.IO.f;
    return unless $python-cmd.chars;

    my ($json, $stderr, $status) = capture(
        'plutil', '-extract', 'IDEProvisioningTeams', 'json', '-o', '-', $plist-path
    );
    my ($output, $python-stderr, $python-status) = capture(
        $python-cmd, '-c', $python-json, :input($json)
    );

    for $output.lines -> $line {
        next unless $line.chars;
        my @parts = $line.split("\t", :skip-empty(False));
        next unless (@parts[0] // '').chars;
        append-team(
            @parts[0],
            (@parts[1] // '0'),
            (@parts[2] // '')
        );
    }
}

sub load-teams-from-legacy-defaults-key() {
    my ($output, $stderr, $status) = capture(
        'defaults', 'read', 'com.apple.dt.Xcode', 'IDEProvisioningTeamIdentifiers'
    );

    for $output.comb(/<[A..Z0..9]> ** 10/) -> $team {
        append-team($team.Str, '0', '');
    }
}

my $python-plist = q:to/PYTHON_PLIST/;
import plistlib, sys
try:
    raw = sys.stdin.buffer.read()
    if not raw:
        raise SystemExit(0)
    d = plistlib.loads(raw)
    for tid in d.get("TeamIdentifier", []):
        print(tid)
except Exception:
    pass
PYTHON_PLIST

sub load-teams-from-xcode-managed-profiles() {
    my $home = %*ENV<HOME> // '';
    my $profiles-dir = "$home/Library/MobileDevice/Provisioning Profiles";
    return unless $profiles-dir.IO.d;
    return unless $python-cmd.chars;

    my @teams;
    for $profiles-dir.IO.dir -> $profile {
        next unless $profile.f;
        next unless $profile.basename.ends-with('.mobileprovision');

        my ($raw, $stderr, $status) = capture(
            'security', 'cms', '-D', '-i', $profile.Str, :binary
        );
        my ($output, $python-stderr, $python-status) = capture(
            $python-cmd, '-c', $python-plist, :input($raw)
        );

        @teams.append($output.lines.grep(*.chars));
    }

    for @teams.unique.sort -> $team {
        append-team($team, '0', '');
    }
}

sub has-xcode-account(--> Bool) {
    my $home = %*ENV<HOME> // '';
    my $plist-path = "$home/Library/Preferences/com.apple.dt.Xcode.plist";
    return False unless $plist-path.IO.f;

    my ($accounts, $stderr, $status) = capture(
        'defaults', 'read', 'com.apple.dt.Xcode', 'DVTDeveloperAccountManagerAppleIDLists'
    );

    return $accounts.chars
        && !$accounts.contains('does not exist')
        && $accounts.contains('identifier');
}

load-teams-from-xcode-preferences();
load-teams-from-legacy-defaults-key();

load-teams-from-xcode-managed-profiles() unless @team-ids.elems;

if !@team-ids.elems && $allow-keychain-fallback eq '1' {
    my ($identities, $stderr, $status) = capture(
        'security', 'find-identity', '-p', 'codesigning', '-v'
    );

    for $identities.match(/\((<[A..Z0..9]> ** 10)\)/, :g) -> $match {
        append-team($match[0].Str, '0', '');
    }
}

if !@team-ids.elems {
    if has-xcode-account() {
        $*ERR.say("An Apple account is signed in to Xcode, but no Team ID could be resolved.");
        $*ERR.say("");
        $*ERR.say("On Xcode 16+, team data is not written until you build a project.");
        $*ERR.say("To fix this, do ONE of the following:");
        $*ERR.say("");
        $*ERR.say("  1. Open the iOS project in Xcode, select your Team in Signing &");
        $*ERR.say("     Capabilities, and build once. Then re-run this script.");
        $*ERR.say("");
        $*ERR.say("  2. Set your Team ID directly:");
        $*ERR.say("       export IOS_DEVELOPMENT_TEAM=<your-10-char-team-id>");
        $*ERR.say("     Find your Team ID at: https://developer.apple.com/account#MembershipDetailsCard");
    }
    elsif $allow-keychain-fallback eq '1' {
        $*ERR.say("No Apple Team ID found. Open Xcode or install signing certificates first.");
    }
    else {
        $*ERR.say("No Apple Team ID found in Xcode accounts. Open Xcode → Settings → Accounts and sign in, then retry.");
        $*ERR.say("(Set IOS_ALLOW_KEYCHAIN_TEAM_FALLBACK=1 to allow keychain-only team detection.)");
    }
    exit 1;
}

for ^@team-ids.elems -> $i {
    if @team-ids[$i] eq $preferred-team {
        $*OUT.say(@team-ids[$i]);
        exit 0;
    }
}

if $preferred-team-name.chars {
    my $preferred-name-lc = $preferred-team-name.lc;
    for ^@team-ids.elems -> $i {
        if @team-names[$i].lc eq $preferred-name-lc {
            $*OUT.say(@team-ids[$i]);
            exit 0;
        }
    }
}

if $prefer-non-free-team eq '1' {
    for ^@team-ids.elems -> $i {
        if @team-is-free[$i] eq '0' {
            $*OUT.say(@team-ids[$i]);
            exit 0;
        }
    }
}

$*OUT.say(@team-ids[0]);
