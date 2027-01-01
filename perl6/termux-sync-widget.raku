#!/data/data/com.termux/files/usr/bin/raku
# abstraction-provenance: {"artifact_sha256": "e24f67051a6f581fa4a1c948bdb51ad19b79d9575a3c57b97809b60c6e1b7e08", "source_sha256": "5a61490f9c6c3ae52acdce976cbcad0d09396f906ddb85d7ae357ab98e762893", "target_language": "perl6"}
# termux-sync-widget.sh — portiert nach perl6
# Quelle: shell, Manager: termux-sync-widget.sh
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

# OpenClaw OAuth Sync Widget
# Syncs Claude Code tokens to OpenClaw on l36 server
# Place in ~/.shortcuts/ on phone for Termux:Widget

run 'termux-toast', 'Syncing OpenClaw auth...';

# Run sync on l36 server
my $server = %*ENV<OPENCLAW_SERVER> // '';
$server = 'l36' unless $server.chars;

my $proc = run 'sh', '-c', 'exec ssh "$1" /home/admin/openclaw/scripts/sync-claude-code-auth.sh 2>&1', 'sh', $server, :out;
my $result = $proc.out.slurp;
my $exit-code = $proc.exitcode;

if $exit-code == 0 {
    # Extract expiry time from output
    my @expiry-lines = $result.lines
        .grep({ .contains('Token expires:') })
        .map({
            my $colon = .index(':');
            .substr($colon + 1)
        });
    my $expiry = @expiry-lines.join("\n");

    run 'termux-vibrate', '-d', '100';
    run 'termux-toast', "OpenClaw synced! Expires:$expiry";

    # Optional: restart openclaw service
    run 'sh', '-c', 'exec ssh "$1" "systemctl --user restart openclaw" 2>/dev/null', 'sh', $server;
} else {
    run 'termux-vibrate', '-d', '300';
    run 'termux-toast', "Sync failed: $result";
}
