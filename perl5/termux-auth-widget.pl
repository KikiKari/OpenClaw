#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "a07e940a679f483f866c50b030589f13bd66c235ac4564d01bb18fcd4f1292e7", "source_sha256": "5633c73683c9a3e413c1958a2736550b913651537faccecaa22df360eec1c69e", "target_language": "perl5"}
# termux-auth-widget.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/termux-auth-widget.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# OpenClaw Auth Widget for Termux
# Place in ~/.shortcuts/ for Termux:Widget
#
# This widget checks auth status and helps with re-auth if needed.
# It's designed for quick one-tap checking from phone home screen.

# Server hostname (via Tailscale or SSH config)
my $SERVER = $ENV{'OPENCLAW_SERVER'} || 'l36';

# Check auth status
system('termux-toast', 'Checking OpenClaw auth...');

my $ssh_command = "ssh $SERVER '\$HOME/openclaw/scripts/claude-auth-status.sh simple'";
my $STATUS = `$ssh_command 2>&1`;
my $EXIT_CODE = $?;

chomp $STATUS;

if ($STATUS eq 'OK') {
    # Get remaining time
    my $details_command = "ssh $SERVER '\$HOME/openclaw/scripts/claude-auth-status.sh json'";
    my $DETAILS = `$details_command 2>&1`;
    chomp $DETAILS;

    my $HOURS = '?';
    if ($DETAILS =~ /\d+(?=h)/) {
        ($HOURS) = $DETAILS =~ /(\d+)h/;
    }

    system('termux-vibrate', '-d', '50');
    system('termux-toast', "Auth OK (${HOURS}h left)");
}
elsif ($STATUS eq 'CLAUDE_EXPIRING' || $STATUS eq 'OPENCLAW_EXPIRING') {
    system('termux-vibrate', '-d', '100');

    # Ask if user wants to re-auth now
    my $dialog_command = "termux-dialog radio -t 'Auth Expiring Soon' -v 'Re-auth now,Check later,Dismiss'";
    my $CHOICE = `$dialog_command`;
    chomp $CHOICE;

    my $SELECTED = 'Dismiss';
    if ($CHOICE =~ /"text"\s*:\s*"([^"]+)"/) {
        $SELECTED = $1;
    }

    if ($SELECTED eq 'Re-auth now') {
        system('termux-toast', 'Opening auth page...');
        system('termux-open-url', 'https://console.anthropic.com/settings/api-keys');

        # Show instructions
        system('termux-dialog', 'confirm', '-t', 'Re-auth Instructions', '-i', "1. Create/copy API key from browser\n2. Return here and tap OK\n3. SSH to server and paste key");

        # Open terminal to server
        system('am', 'start', '-n', 'com.termux/com.termux.app.TermuxActivity', '-a', 'android.intent.action.MAIN');
        system('termux-toast', "Run: ssh $SERVER '\$HOME/openclaw/scripts/mobile-reauth.sh'");
    }
    else {
        system('termux-toast', 'Reminder: Auth expires soon');
    }
}
elsif ($STATUS eq 'CLAUDE_EXPIRED' || $STATUS eq 'OPENCLAW_EXPIRED') {
    system('termux-vibrate', '-d', '300');

    my $dialog_command = "termux-dialog radio -t 'Auth Expired!' -v 'Re-auth now,Dismiss'";
    my $CHOICE = `$dialog_command`;
    chomp $CHOICE;

    my $SELECTED = 'Dismiss';
    if ($CHOICE =~ /"text"\s*:\s*"([^"]+)"/) {
        $SELECTED = $1;
    }

    if ($SELECTED eq 'Re-auth now') {
        system('termux-toast', 'Opening auth page...');
        system('termux-open-url', 'https://console.anthropic.com/settings/api-keys');

        system('termux-dialog', 'confirm', '-t', 'Re-auth Steps', '-i', "1. Create/copy API key from browser\n2. Return here and tap OK to SSH");

        system('am', 'start', '-n', 'com.termux/com.termux.app.TermuxActivity', '-a', 'android.intent.action.MAIN');
        system('termux-toast', "Run: ssh $SERVER '\$HOME/openclaw/scripts/mobile-reauth.sh'");
    }
    else {
        system('termux-toast', 'Warning: OpenClaw won\'t work until re-auth');
    }
}
else {
    system('termux-vibrate', '-d', '200');
    system('termux-toast', "Error: $STATUS");
}
