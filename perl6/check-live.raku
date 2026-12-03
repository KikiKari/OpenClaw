#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "1c6c359e2bd6c77c0c626b026a5646b53adc62ee0ca6c5719be3aa6604bed495", "source_sha256": "bdd08cb7cb317990edf3c4e23730ea74210ea701ec4672659edbcc854c321666", "target_language": "perl6"}
# check-live.js — portiert nach perl6
# Quelle: javascript, OpenClaw@gateway2:tiktok-live-app/check-live.js
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

# LEGACY PROTOTYPE: retained for history only.
# Use tiktok-monitor/tiktok_dispatch.py for operational checks.

# There is no Raku equivalent of "tiktok-live-connector", so the room
# info is fetched with native means (HTTPS via curl) from TikTok's public
# live page and parsed from the embedded JSON blob.

my constant $USER-AGENT =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    ~ '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

my constant $DEFAULT-USERNAME = 'example_creator';

class WebcastPushConnection {
    has Str $.username;

    # Extracts the JSON payload embedded in the HTML document and
    # resolves the usual HTML entities inside it.
    method !page-json(Str $html --> Str) {
        my $blob = ($html ~~ /
            'id="__UNIVERSAL_DATA_FOR_REHYDRATION__"' .*? '>' (.*?) '</script>'
        /)[0];

        die "Room info of @$.username not found in the page payload"
            unless $blob.defined;

        $blob.trim
             .subst('&quot;', '"', :g)
             .subst('&#x27;', "'", :g)
             .subst('&#39;', "'", :g)
             .subst('&lt;', '<', :g)
             .subst('&gt;', '>', :g)
             .subst('&amp;', '&', :g);
    }

    # Analogous to getRoomInfo(): returns a hash with isLive, roomId
    # and viewerCount for the given TikTok user.
    method get-room-info(--> Hash()) {
        my $url = 'https://www.tiktok.com/@' ~ $.username ~ '/live';

        my $proc = run 'curl', '--silent', '--show-error', '--location',
                       '--max-time', '20',
                       '--user-agent', $USER-AGENT,
                       '--header', 'Accept-Language: de-DE,de;q=0.9',
                       $url, :out, :err;
        my $html = $proc.out.slurp(:close);
        my $err  = $proc.err.slurp(:close);

        die "Room info of @$.username could not be loaded: {$err.trim()}"
            if $proc.exitcode != 0 || $html.chars == 0;

        my $json = self!page-json($html);

        die "Room info of @$.username not found (user unknown or layout changed)"
            unless ($json ~~ /'"roomInfo"'/).defined;

        my $room-id = ($json ~~ / '"roomId"' \s* ':' \s* '"'? (\d+) /)[0];
        my $status  = ($json ~~ / '"liveRoom"' .*? '"status"' \s* ':' \s* (\d+) /)[0];
        my $viewers = ($json ~~ / '"userCount"' \s* ':' \s* (\d+) /)[0];

        my Bool $is-live =
            ($json ~~ / '"isLive"' \s* ':' \s* 'true' /).Bool
            || ($status.defined && $status == 2);

        %(
            :$is-live,
            :roomId($room-id // Str),
            :viewerCount($viewers.defined ?? $viewers.Int !! Int),
        );
    }
}

my Str $username = @*ARGS[0] || $DEFAULT-USERNAME;
my $connection   = WebcastPushConnection.new(:$username);

sub check-live-status(--> Nil) {
    my $state;
    try {
        $state = $connection.get-room-info();
        CATCH {
            default {
                note "Fehler beim Prüfen des Status: { .message }";
                exit 1;
            }
        }
    }

    if $state<isLive> {
        say "✅ @$username IST LIVE!";
        say "Stream ID: $state<roomId>";
        say "Zuschauer: { $state<viewerCount> // 'unbekannt' }";
        say "Startzeit: { Date.today().yyyy-mm-dd }";
    }
    else {
        say "❌ @$username ist NICHT live.";
    }

    exit 0;
}

check-live-status();
