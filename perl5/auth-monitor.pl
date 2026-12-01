#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "e2e424e28b7f4b350a48f6c60c5b8c1b5a642f18c0aa7426a747e14cb48d8cc9", "source_sha256": "1a67bf0d8a66b56fba5df9f18c7370e48304461313b9611ab6f238f553332b50", "target_language": "perl5"}
# auth-monitor.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/auth-monitor.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON qw(decode_json);
use File::Path qw(make_path);
use File::Basename qw(dirname);
use HTTP::Tiny;

# Auth Expiry Monitor
# Run via cron or systemd timer to get proactive notifications
# before Claude Code auth expires.
#
# Suggested cron: */30 * * * * /home/admin/openclaw/scripts/auth-monitor.sh
#
# Environment variables:
#   NOTIFY_PHONE - Phone number to send OpenClaw notification (e.g., +1234567890)
#   NOTIFY_NTFY  - ntfy.sh topic for push notifications (e.g., openclaw-alerts)
#   WARN_HOURS   - Hours before expiry to warn (default: 2)

my $script_dir = dirname($0);
my $claude_creds = $ENV{'HOME'} . '/.claude/.credentials.json';
my $state_file = $ENV{'HOME'} . '/.openclaw/auth-monitor-state';

# Configuration
my $warn_hours = $ENV{'WARN_HOURS'} // 2;
my $notify_phone = $ENV{'NOTIFY_PHONE'} // '';
my $notify_ntfy = $ENV{'NOTIFY_NTFY'} // '';

# State tracking to avoid spam
make_path(dirname($state_file));
my $last_notified = 0;
if (-f $state_file) {
    open my $fh, '<', $state_file or die "Could not open $state_file: $!";
    $last_notified = <$fh>;
    chomp $last_notified;
    close $fh;
}
my $now = time();

# Only notify once per hour max
my $min_interval = 3600;

sub send_notification {
    my ($message, $priority) = @_;
    $priority //= 'default';

    print scalar(localtime()) . " - $message\n";

    # Check if we notified recently
    if (($now - $last_notified) < $min_interval) {
        print "Skipping notification (sent recently)\n";
        return;
    }

    # Send via OpenClaw if phone configured and auth still valid
    if ($notify_phone ne '') {
        # Check if we can still use openclaw
        my $status_cmd = "$script_dir/claude-auth-status.sh simple";
        my $status_output = `$status_cmd 2>/dev/null`;
        if ($status_output =~ /OK|EXPIRING/) {
            print "Sending via OpenClaw to $notify_phone...\n";
            system("openclaw send --to '$notify_phone' --message '$message' 2>/dev/null");
        }
    }

    # Send via ntfy.sh if configured
    if ($notify_ntfy ne '') {
        print "Sending via ntfy.sh to $notify_ntfy...\n";
        my $url = "https://ntfy.sh/$notify_ntfy";
        my $http = HTTP::Tiny->new();
        my $response = $http->post_form($url, {
            message => $message,
        }, {
            headers => {
                'Title' => 'OpenClaw Auth Alert',
                'Priority' => $priority,
                'Tags' => 'warning,key'
            }
        });
        unless ($response->{success}) {
            warn "Failed to send ntfy.sh notification: $response->{status} $response->{reason}\n";
        }
    }

    # Update state
    open my $fh, '>', $state_file or die "Could not write to $state_file: $!";
    print $fh $now;
    close $fh;
}

# Check auth status
unless (-f $claude_creds) {
    send_notification('Claude Code credentials missing! Run: claude setup-token', 'high');
    exit 1;
}

open my $fh, '<', $claude_creds or die "Could not read $claude_creds: $!";
my $json_text = do { local $/; <$fh> };
close $fh;

my $data = decode_json($json_text);
my $expires_at = $data->{claudeAiOauth}->{expiresAt} // 0;
my $now_ms = $now * 1000;
my $diff_ms = $expires_at - $now_ms;
my $hours_left = int($diff_ms / 3600000);
my $mins_left = int(($diff_ms % 3600000) / 60000);

if ($diff_ms < 0) {
    send_notification('Claude Code auth EXPIRED! OpenClaw is down. Run: ssh l36 \'~/openclaw/scripts/mobile-reauth.sh\'', 'urgent');
    exit 1;
} elsif ($hours_left < $warn_hours) {
    send_notification("Claude Code auth expires in ${hours_left}h ${mins_left}m. Consider re-auth soon.", 'high');
    exit 0;
} else {
    print scalar(localtime()) . " - Auth OK: ${hours_left}h ${mins_left}m remaining\n";
    exit 0;
}
