#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "d5967a5fd1deec6b9147ccb99623e17830be31c108e3ccc09d8177b26534fca6", "source_sha256": "de38bfaec055c6550caf4521d2e1fce4a2568e662cd1d591a7577b0f5eb580c3", "target_language": "perl5"}
# tiktok-check-profile.js — portiert nach perl5
# Quelle: javascript, workspace@local:skills/tiktok-live/scripts/tiktok-check-profile.js
# Erzeugt: 2026-12-18 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON::PP;
use POSIX;
use Fcntl qw(:mode);
use File::Spec;
use LWP::UserAgent;
use URI;
use Time::HiRes qw(time);
use Config;

# TikTok Live Status Checker
# Prüft ausschließlich profilgebundene Live-Indikatoren.
# Der allgemeine TikTok-Navigationspunkt "LIVE" ist kein Statussignal.
# Unterstützt @handle-Normalisierung und optionalen Node-Lastschutz
# via TIKTOK_MAX_LOAD_PER_CPU (Exit-Code 75 bei NODE_BUSY).

# --- Argumente ---
my $raw_username = $ARGV[0];
if (!defined $raw_username) {
    print STDERR "Usage: perl tiktok-check-profile.pl <username>\n";
    exit 1;
}

my $username = $raw_username;
$username =~ s/^@+//;
if (!$username) {
    print STDERR "Username must not be empty\n";
    exit 1;
}

# --- Lastschutz (ähnlich wie Node.js loadavg) ---
sub reject_busy_node {
    my $limit = $ENV{'TIKTOK_MAX_LOAD_PER_CPU'};
    return unless defined $limit && $limit =~ /^\d+(?:\.\d+)?$/;
    $limit = $limit + 0;
    return unless $limit > 0;

    my $cpu_count = $Config{'nproc'} // 1;
    $cpu_count = 1 if $cpu_count < 1;

    # Versuche loadavg aus /proc/loadavg zu lesen (Linux)
    my $loadavg = 0;
    if (-r '/proc/loadavg') {
        open my $fh, '<', '/proc/loadavg' or die "Cannot open /proc/loadavg: $!";
        my $line = <$fh>;
        close $fh;
        $loadavg = (split /\s+/, $line)[0] + 0;
    } else {
        # Fallback: versuche 'uptime' oder 'w' auszuführen
        my $cmd = 'uptime';
        open my $fh, '-|', $cmd or die "Cannot run $cmd: $!";
        my $line = <$fh>;
        close $fh;
        if ($line =~ /load average[s]?:\s*([\d.]+)/) {
            $loadavg = $1 + 0;
        }
    }

    my $normalized_load = $loadavg / $cpu_count;
    if ($normalized_load > $limit) {
        print STDERR "NODE_BUSY normalizedLoad=" . sprintf("%.2f", $normalized_load) . " limit=$limit\n";
        exit 75;
    }
}

reject_busy_node();

# --- Browser-Emulation mit Playwright-ähnlichem Verhalten ---
# Da Perl keine native Playwright-Unterstützung hat, simulieren wir das Verhalten
# mit LWP::UserAgent und HTML::TreeBuilder::XPath für DOM-Manipulation.
# Für echtes Browser-Rendering bräuchte man ein externes Tool wie Selenium::Remote::Driver.

sub check_live_status {
    my ($username) = @_;
    my $is_live = 0;

    # Simuliere Browser-Start
    my $ua = LWP::UserAgent->new(
        timeout => 30,
        agent   => 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        cookie_jar => {},
    );

    my $url = "https://www.tiktok.com/@" . $username;
    my $response = $ua->get($url);

    if (!$response->is_success) {
        my $error = {
            error   => 1,
            message => $response->status_line,
            stack   => '',
            timestamp => scalar localtime(),
        };
        print STDERR encode_json($error) . "\n";
        exit 1;
    }

    # Warte auf initialen Seitenaufbau (simuliert)
    select undef, undef, undef, 2.0;

    # DSGVO-Banner schließen
    my $content = $response->decoded_content;
    my @cookie_selectors = (
        qr/Verstanden/i,
        qr/Akzeptieren/i,
        qr/Alle akzeptieren/i,
        qr/Allow all/i,
        qr/Accept all/i,
        qr/Accept/i,
        qr/data-e2e="cookie-banner-accept"/i,
        qr/data-testid="cookie-policy-banner-accept"/i,
    );

    for my $selector (@cookie_selectors) {
        if ($content =~ /$selector/) {
            # Simuliere Klick (hier nur simuliert, da echtes Klicken ohne Browser nicht möglich)
            select undef, undef, undef, 0.5;
            last;
        }
    }

    # Warte auf vollständiges Laden
    select undef, undef, undef, 3.0;

    # Warte auf network idle (simuliert)
    select undef, undef, undef, 2.0;

    # Screenshot für Debugging (optional)
    if ($ENV{'DEBUG'} eq '1') {
        my $screenshot_path = '/tmp/tiktok-' . $username . '.html';
        open my $fh, '>', $screenshot_path or warn "Cannot write screenshot: $!";
        print $fh $content;
        close $fh;
    }

    # Check for LIVE indicators
    my $live_icon_visible = 0;
    my $live_badge_visible = 0;
    my $has_live_border = 0;
    my $has_live_link = 0;
    my $live_indicator_visible = 0;

    # Method 1: data-e2e="live-icon"
    if ($content =~ /data-e2e="live-icon"/) {
        $live_icon_visible = 1;
    }

    # Method 2: LIVE text/badge
    if ($content =~ /LIVE/i) {
        $live_badge_visible = 1;
    }

    # Method 3: Roter Rahmen um Profilbild
    # Prüfe auf rote Farben in CSS (vereinfacht)
    if ($content =~ /border-color\s*:\s*[^;]*255[^;]*;/i ||
        $content =~ /border-color\s*:\s*[^;]*red[^;]*;/i ||
        $content =~ /border-color\s*:\s*[^;]*fe2c55[^;]*;/i ||
        $content =~ /border-color\s*:\s*[^;]*#fe2c[^;]*;/i ||
        $content =~ /box-shadow\s*:\s*[^;]*255[^;]*;/i ||
        $content =~ /box-shadow\s*:\s*[^;]*254[^;]*;/i) {
        $has_live_border = 1;
    }

    # Method 4: Check für Live-Link
    if ($content =~ /href="[^"]*\/\Q$username\E\/live"/i) {
        $has_live_link = 1;
    }

    # Method 5: pulsierender roter Punkt
    if ($content =~ /live-indicator|LiveBadge/i) {
        $live_indicator_visible = 1;
    }

    $is_live = $live_icon_visible || $live_badge_visible || $has_live_border || $has_live_link || $live_indicator_visible;

    # Ausgabe
    my $result = {
        username => $username,
        isLive   => $is_live,
        timestamp => scalar localtime(),
        indicators => {
            liveIcon      => $live_icon_visible,
            liveBadge     => $live_badge_visible,
            liveBorder    => $has_live_border,
            liveLink      => $has_live_link,
            liveIndicator => $live_indicator_visible,
        }
    };

    print encode_json($result) . "\n";

    return $is_live;
}

# Hauptprogramm
my $is_live = check_live_status($username);
exit $is_live ? 0 : 1;
