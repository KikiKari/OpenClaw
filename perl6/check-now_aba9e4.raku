#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "54fff4864bfb9f975e06bea3185fb1cf1f29c0cb1e5e1c7f99be930af5678f57", "source_sha256": "aba9e4133d8c25ec468afdd7084ad0ebd41e058279a5f476f96412f6ab86f87f", "target_language": "perl6"}
# check-now.js — portiert nach perl6
# Quelle: javascript, OpenClaw@gateway1:tiktok-live-app/check-now.js
# Erzeugt: 2026-12-03 durch ABSTRACTIONS_MANAGER.py

# @deprecated Legacy API probe. Not a canonical Live-status signal.
# See /home/openclaw/.openclaw/workspace/TIKTOK-CURRENT.md.

use v6.d;

# Note: Raku does not have a direct equivalent of Node.js packages.
# This script assumes the existence of a Raku module 'TikTokLiveConnector'
# providing similar functionality. If not available, this would need
# implementation using HTTP::UserAgent and JSON::Fast, etc.

# For demonstration, we define a minimal stub if the module is missing.
# In practice, replace this with actual module usage.

# BEGIN stub for missing module
class TikTokLiveConnector::WebcastPushConnection {
    has $.username;

    method new(Str $username) {
        self.bless(:$username);
    }

    method getRoomInfo() {
        # Stub implementation – replace with real logic if module exists
        return Promise.new(
            .result( {
                isLive => False,
                streamUrl => Nil
            } )
        );
    }
}
# END stub

my $username = @*ARGS[2] // 'example_creator';
$username ~~ s/^ '@'+ //;

my $connection = TikTokLiveConnector::WebcastPushConnection.new($username);

sub getStreamUrl() is export {
    CATCH {
        when X::AdHoc { .message.put; }
        default { "ERROR: " ~ .message.put; }
    }

    my $state = $connection.getRoomInfo().result;

    if $state<isLive> && $state<streamUrl> {
        my %stream = $state<streamUrl>;
        say 'FLV_URL: ' ~ (%stream<flv_url> // 'NOT_FOUND');
        say 'HLS_URL: ' ~ (%stream<hls_url> // 'NOT_FOUND');
        say 'RTMP_URL: ' ~ (%stream<rtmp_url> // 'NOT_FOUND');
    } else {
        say 'OFFLINE';
    }

    exit 0;
}

getStreamUrl();
