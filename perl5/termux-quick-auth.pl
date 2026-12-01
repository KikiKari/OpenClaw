#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "5124ccaa272ecc4accc536c44bead42386f38283d07731fa4cef5f3470d0ab23", "source_sha256": "32acbaa2d9f84dca0c2fd8f987ab23e0153c0e63d20e7ee9c3e279058ab681c6", "target_language": "perl5"}
# termux-quick-auth.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/termux-quick-auth.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

# Quick Auth Check - Minimal widget for Termux
# Place in ~/.shortcuts/ for Termux:Widget
#
# One-tap: shows status toast
# If expired: directly opens auth URL

use strict;
use warnings;
use IPC::Run3;

my $server = $ENV{'OPENCLAW_SERVER'} // 'l36';

my ($stdout, $stderr);
my @cmd = ('ssh', '-o', 'ConnectTimeout=5', $server, '$HOME/openclaw/scripts/claude-auth-status.sh simple');
run3(\@cmd, undef, \$stdout, \$stderr);
my $status = $stdout // $stderr;

chomp($status) if defined $status;

if ($status eq 'OK') {
    system('termux-toast', '-s', 'Auth OK');
} elsif ($status =~ /EXPIRING/) {
    system('termux-vibrate', '-d', '100');
    system('termux-toast', 'Auth expiring soon - tap again if needed');
} elsif ($status =~ /EXPIRED/ || $status =~ /MISSING/) {
    system('termux-vibrate', '-d', '200');
    system('termux-toast', 'Auth expired - opening console...');
    system('termux-open-url', 'https://console.anthropic.com/settings/api-keys');
    sleep(2);
    system('termux-notification', '-t', 'OpenClaw Re-Auth', '-c', "After getting key, run: ssh $server '~/openclaw/scripts/mobile-reauth.sh'", '--id', 'openclaw-auth');
} else {
    system('termux-toast', 'Connection error');
}
