#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "6c8303f78813297a1f7f1d217d8279d276d60640b96b19258f6e4879d9bf456d", "source_sha256": "994170e8e95ae7e8bd7564512b31b67821e81c5b77b3b9fd41bad3d0fc2ee46c", "target_language": "perl6"}
# ios-pull-gateway-log.sh — portiert nach perl6
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/dev/ios-pull-gateway-log.sh
# Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py

use v6;

sub arg-or(Int $idx, Str $default --> Str) {
    my $v = @*ARGS[$idx];
    return $v.defined && $v ne '' ?? $v !! $default;
}

my $device-udid = arg-or(0, '00008130-000630CE0146001C');
my $bundle-id   = arg-or(1, 'ai.openclaw.ios.dev.mariano.test');
my $dest        = arg-or(2, '/tmp/openclaw-gateway.log');

my $devnull = open '/dev/null', :w;
my $proc = run 'xcrun', 'devicectl', 'device', 'copy', 'from',
    '--device', $device-udid,
    '--domain-type', 'appDataContainer',
    '--domain-identifier', $bundle-id,
    '--source', 'Documents/openclaw-gateway.log',
    '--destination', $dest,
    :out($devnull);
my $exit = $proc.exitcode;
$devnull.close;
exit $exit if $exit != 0;

say "Pulled to: $dest";

my @lines = $dest.IO.lines;
for @lines.tail(200) -> $line {
    say $line;
}
