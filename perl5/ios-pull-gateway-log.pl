#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "6ef2cdca0ed9d9192eb390055168b1d626435df97664c2e277681ca106af17c0", "source_sha256": "994170e8e95ae7e8bd7564512b31b67821e81c5b77b3b9fd41bad3d0fc2ee46c", "target_language": "perl5"}
# ios-pull-gateway-log.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/dev/ios-pull-gateway-log.sh
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Temp qw(tempfile);
use IPC::Run3;

my $device_udid = $ARGV[0] // '00008130-000630CE0146001C';
my $bundle_id = $ARGV[1] // 'ai.openclaw.ios.dev.mariano.test';
my $dest = $ARGV[2] // '/tmp/openclaw-gateway.log';

my @cmd = (
    'xcrun', 'devicectl', 'device', 'copy', 'from',
    '--device', $device_udid,
    '--domain-type', 'appDataContainer',
    '--domain-identifier', $bundle_id,
    '--source', 'Documents/openclaw-gateway.log',
    '--destination', $dest
);

# Führe den Befehl aus und leite stdout/stderr auf /dev/null
run3(\@cmd, \undef, \undef, \undef);

# Prüfe den Exit-Status
if ($?) {
    die "Command failed with exit code $?";
}

print "Pulled to: $dest\n";

# Zeige die letzten 200 Zeilen der Zieldatei an
open(my $fh, '<', $dest) or die "Could not open file '$dest': $!";
my @lines = <$fh>;
close($fh);

# Gib die letzten 200 Zeilen aus (oder alle, wenn weniger vorhanden)
my $start = @lines > 200 ? @lines - 200 : 0;
print @lines[$start..$#lines];
