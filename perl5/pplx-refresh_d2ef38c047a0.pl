#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "a570efa6734ba856dbb98f950c78e12feae3118982a4e743e71a66cff3913c88", "source_sha256": "47740d82dac30833751ad7e0c569c7c084b01b1468243a6aebaf3f4a526f0a93", "target_language": "perl5"}
# pplx-refresh.sh — portiert nach perl5
# Quelle: shell, OpenClaw@main:scripts/pplx-tools/pplx-refresh.sh
# Erzeugt: 2026-11-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Spec;
use Cwd qw(abs_path);
use JSON;
use IPC::Run3;

# Refresh the codespace Perplexity session from a locally-exported cookie.
#
# Usage:
#   ./pplx-refresh.sh [cookie-file]
#
# cookie-file defaults to ~/pplx-cookies.txt. Put your local browser's
# __Secure-next-auth.session-token value (raw), or the whole Cookie header,
# or a JSON cookie export, into that file first.
#
# Steps: ensure daemon browser -> read daemon passphrase -> inject into vault
#        -> trigger reinit -> verify authenticated.

my $script_dir = dirname(abs_path($0));
my $cfg = $ENV{PERPLEXITY_CONFIG_DIR} // "$ENV{HOME}/.perplexity-mcp";
my $profile = $ENV{PERPLEXITY_PROFILE} // "codespace";
my $cookie_file = $ARGV[0] // "$ENV{HOME}/pplx-cookies.txt";

unless (-s $cookie_file) {
    print STDERR "✗ Cookie file empty/missing: $cookie_file\n";
    print STDERR "  Export __Secure-next-auth.session-token from your local browser\n";
    print STDERR "  (DevTools → Application → Cookies → www.perplexity.ai) into that file.\n";
    exit 1;
}

# 1. ensure the extension daemon has a usable browser (idempotent)
system("bash", "$script_dir/pplx-setup.sh") == 0
    or die "Failed to run pplx-setup.sh: $?";

# 2. daemon pid + vault passphrase (never guessed — read from the live daemon)
my $lock = "$cfg/daemon.lock";
unless (-f $lock) {
    print STDERR "✗ no daemon.lock at $lock — is the extension running?\n";
    exit 1;
}

my $pid_data;
{
    open my $fh, '<', $lock or die "Cannot open $lock: $!";
    local $/;
    $pid_data = <$fh>;
    close $fh;
}
my $pid_json = decode_json($pid_data);
my $pid = $pid_json->{pid};

unless (kill(0, $pid)) {
    print STDERR "✗ daemon pid $pid not running\n";
    exit 1;
}

my $passphrase;
{
    open my $fh, '<', "/proc/$pid/environ" or die "Cannot open /proc/$pid/environ: $!";
    local $/;
    my $env_data = <$fh>;
    close $fh;
    for my $pair (split /\0/, $env_data) {
        if ($pair =~ /^PERPLEXITY_VAULT_PASSPHRASE=(.*)$/) {
            $passphrase = $1;
            last;
        }
    }
}
unless (defined $passphrase && length $passphrase) {
    print STDERR "✗ no PERPLEXITY_VAULT_PASSPHRASE in daemon env\n";
    exit 1;
}

# 3. locate the perplexity-user-mcp dist (populate npx cache if needed)
my $dist = '';
{
    opendir(my $dh, "$ENV{HOME}/.npm/_npx") or die "Cannot opendir $ENV{HOME}/.npm/_npx: $!";
    while (readdir $dh) {
        my $entry = "$ENV{HOME}/.npm/_npx/$_";
        next unless -d $entry;
        if (-d "$entry/perplexity-user-mcp/dist") {
            $dist = "$entry/perplexity-user-mcp/dist";
            last;
        }
    }
    closedir $dh;
}

unless ($dist) {
    system("npx", "-y", "perplexity-user-mcp", "--version");
    opendir(my $dh, "$ENV{HOME}/.npm/_npx") or die "Cannot opendir $ENV{HOME}/.npm/_npx: $!";
    while (readdir $dh) {
        my $entry = "$ENV{HOME}/.npm/_npx/$_";
        next unless -d $entry;
        if (-d "$entry/perplexity-user-mcp/dist") {
            $dist = "$entry/perplexity-user-mcp/dist";
            last;
        }
    }
    closedir $dh;
}

# 4. inject
{
    local %ENV = %ENV;
    $ENV{PERPLEXITY_VAULT_PASSPHRASE} = $passphrase;
    $ENV{PERPLEXITY_CONFIG_DIR} = $cfg;
    $ENV{PERPLEXITY_PROFILE} = $profile;
    $ENV{PPLX_DIST} = $dist;
    system("node", "$script_dir/pplx-inject.mjs", $cookie_file) == 0
        or die "Failed to run pplx-inject.mjs: $?";
}

# 5. trigger daemon reinit
{
    open my $fh, '>', "$cfg/profiles/$profile/.reinit"
        or die "Cannot write to .reinit: $!";
    print $fh time();
    close $fh;
}
print "→ reinit triggered, waiting for daemon...\n";

# 6. verify
my $stat_file = "$cfg/profiles/$profile/daemon-status.json";
for my $i (1..20) {
    sleep(1.5);
    my ($auth, $tier);
    eval {
        open my $fh, '<', $stat_file or die "Cannot open $stat_file: $!";
        local $/;
        my $json_text = <$fh>;
        close $fh;
        my $data = decode_json($json_text);
        $auth = $data->{authenticated};
        $tier = $data->{tier};
    };
    if (defined $auth && $auth eq "True") {
        print "✅ authenticated — tier: $tier\n";
        exit 0;
    }
}
print STDERR "⚠️  not authenticated yet. Check: tail -20 $cfg/daemon.log\n";
exit 1;

sub dirname {
    my ($file) = @_;
    my ($volume, $directories, $filename) = File::Spec->splitpath($file);
    return File::Spec->catpath($volume, $directories, '');
}
