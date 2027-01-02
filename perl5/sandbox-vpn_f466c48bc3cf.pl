#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "2c55f049fa9405a45f09e1af35374a13b4e3964fbd21424e6401bf188a843048", "source_sha256": "35c6a650bdc5195a41139262f744b408f233414f4d7c10d1f8e5c64246f71695", "target_language": "perl5"}
# sandbox-vpn.sh — portiert nach perl5
# Quelle: shell, Onboarding@main:scripts/sandbox-vpn.sh
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Basename qw(dirname);

# Bringt die Sandbox reproduzierbar in das Tailscale-Tailnet des Nutzers —
# als Brücke am Agent-MITM-Proxy vorbei (sauberer Egress via SOCKS5) und mit
# Tailscale-SSH, damit die eigenen Geräte des Nutzers in die Sandbox kommen.
#
# Nutzt den WIEDERVERWENDBAREN Auth-Key aus der .env (nichts committet).
# userspace-networking: verändert NICHT die Host-Routen/den Agent-Proxy dieser
# Session; stellt einen SOCKS5-Proxy auf localhost:1055 bereit.
#
# Aufruf: scripts/sandbox-vpn.pl   (idempotent; No-op ohne Auth-Key/tailscale)

my $script_dir = dirname($0);
chdir("$script_dir/..");

sub log {
    printf "[sandbox-vpn] %s\n", join(' ', @_);
}

# Auth-Key aus .env lesen (ohne die gesamte .env zu sourcen)
my $key = '';
if (-f '.env') {
    if (open my $fh, '<', '.env') {
        while (my $line = <$fh>) {
            if ($line =~ /^TAILSCALE_AUTH_KEY="(.*)"/) {
                $key = $1;
                last;
            }
        }
        close $fh;
    }
}
if ($key eq '') {
    log("kein TAILSCALE_AUTH_KEY in .env — überspringe VPN");
    exit 0;
}

sub command_exists {
    my ($cmd) = @_;
    my $path = $ENV{PATH} // '';
    for my $dir (split /:/, $path) {
        $dir = '.' if $dir eq '';
        return 1 if -x "$dir/$cmd";
    }
    return 0;
}

# Tailscale installieren, falls nicht vorhanden
if (!command_exists('tailscale')) {
    log("installiere Tailscale …");
    if (system("bash -o pipefail -c 'curl -fsSL https://tailscale.com/install.sh | sh >/dev/null 2>&1'") != 0) {
        log("WARNUNG: Tailscale-Install fehlgeschlagen");
        exit 0;
    }
}

# tailscaled im userspace-Modus starten (SOCKS5 + HTTP-Proxy für Tailnet-Egress)
if (system("tailscale status >/dev/null 2>&1") != 0) {
    log("starte tailscaled (userspace, SOCKS5 localhost:1055) …");
    system("mkdir -p /var/lib/tailscale");
    system("nohup tailscaled --tun=userspace-networking --socks5-server=localhost:1055 --outbound-http-proxy-listen=localhost:1056 --statedir=/var/lib/tailscale >/tmp/tailscaled.log 2>&1 &");
    sleep 4;
}

# Ins Tailnet, mit Tailscale-SSH aktiviert
if (system("tailscale status 2>/dev/null | grep -q claude-sandbox") != 0) {
    log("tailscale up (hostname=claude-sandbox, --ssh) …");
    my $quoted_key = $key;
    $quoted_key =~ s/'/'\\''/g;
    if (system("tailscale up --authkey='$quoted_key' --hostname=claude-sandbox --ssh --accept-routes >/dev/null 2>&1") != 0) {
        log("WARNUNG: tailscale up fehlgeschlagen");
    }
} else {
    system("tailscale set --ssh >/dev/null 2>&1");
}

if (system("tailscale status >/dev/null 2>&1") == 0) {
    my $ip = `tailscale ip -4 2>/dev/null | head -1`;
    chomp $ip;
    $ip = '?' if $ip eq '';
    log("im Tailnet: claude-sandbox $ip · SSH aktiv · SOCKS5 localhost:1055");
}
exit 0;
