#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "63a4baa6bb2524ef26cb75769d78bedb900a115c74c2b139ef14a37065277104", "source_sha256": "df77fd3273a53bf6d33c1c4df50c24d9526e06de477779a9b7a58f5b8ce3ed1d", "target_language": "perl5"}
# test-cleanup-docker.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/test-cleanup-docker.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use IPC::Run3;

# Bestimme das Wurzelverzeichnis
my $script_dir = dirname(__FILE__);
my $root_dir = abs_path("$script_dir/..");

# Lade die Logging-Funktionen (simuliert durch einfache Ausgabe)
# In der echten Implementierung muesste eine entsprechende Perl-Bibliothek eingebunden werden

# Setze Umgebungsvariablen mit Standardwerten
my $image_name = $ENV{OPENCLAW_CLEANUP_SMOKE_IMAGE} // 'openclaw-cleanup-smoke:local';
my $platform = $ENV{OPENCLAW_CLEANUP_SMOKE_PLATFORM} // 'linux/am64';

print "==> Build image: $image_name\n";

# Fuehre den Docker-Build-Befehl aus
my @build_cmd = (
    'docker', 'build',
    '-t', $image_name,
    '-f', "$root_dir/scripts/docker/cleanup-smoke/Dockerfile",
    $root_dir
);

# Fuehre den Befehl aus und gib die Ausgabe direkt weiter
system(@build_cmd) == 0
    or die "Docker build failed: $?";

print "==> Run cleanup smoke test\n";

# Fuehre den Docker-Run-Befehl aus
my @run_cmd = (
    'docker', 'run', '--rm', '--platform', $platform, '-t', $image_name
);

# Fuehre den Befehl aus und gib die Ausgabe direkt weiter
system(@run_cmd) == 0
    or die "Docker run failed: $?";
