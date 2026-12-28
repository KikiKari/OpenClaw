#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "44d316aa43c40f2b0a26da0c79a18c98adb7ded0f95dcf66d2fb16161ba675f7", "source_sha256": "dc92d263a4de2bfcfe000c77725080966bf593f19606aaea55eceb9a6e1286b5", "target_language": "perl5"}
# abstractions-manager-cron.sh — portiert nach perl5
# Quelle: shell, workspace@local:scripts/abstractions-manager-cron.sh
# Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

$ENV{PATH} = '/home/openclaw/.local/bin:/usr/local/bin:/usr/bin:/bin';

sub expand_vars {
    my ($s) = @_;
    $s =~ s/\$\{([A-Za-z_][A-Za-z0-9_]*)\}/defined $ENV{$1} ? $ENV{$1} : ''/ge;
    $s =~ s/\$([A-Za-z_][A-Za-z0-9_]*)/defined $ENV{$1} ? $ENV{$1} : ''/ge;
    return $s;
}

sub source_env_file {
    my ($path) = @_;
    open my $fh, '<', $path or die "cannot open $path: $!\n";
    while (my $line = <$fh>) {
        chomp $line;
        $line =~ s/\r$//;
        $line =~ s/^\s+//;
        $line =~ s/\s+$//;
        next if $line eq '';
        next if $line =~ /^#/;
        $line =~ s/^export\s+//;
        next unless $line =~ /^([A-Za-z_][A-Za-z0-9_]*)=(.*)$/s;
        my ($name, $val) = ($1, $2);
        if ($val =~ /^'([^']*)'/) {
            $val = $1;
        } elsif ($val =~ /^"((?:[^"\\]|\\.)*)"/) {
            my $inner = $1;
            $inner =~ s/\\(["\\$`])/$1/g;
            $val = expand_vars($inner);
        } else {
            $val =~ s/\s+#.*$//;
            $val = expand_vars($val);
        }
        $ENV{$name} = $val;
    }
    close $fh;
}

source_env_file('/home/openclaw/.openclaw/.env');

die "OPENROUTER_API_KEY fehlt\n"
    unless defined $ENV{OPENROUTER_API_KEY} && length $ENV{OPENROUTER_API_KEY};

my $gh = $ENV{GITHUB_TOKEN};
$gh = $ENV{GH_TOKEN} if !defined $gh || $gh eq '';
$gh = $ENV{GH_ACCESS_TOKEN} if !defined $gh || $gh eq '';
$gh = '' unless defined $gh;
$ENV{GITHUB_TOKEN} = $gh;

my $lock   = '/home/openclaw/.openclaw/locks/abstractions-manager.lock';
my $script = '/home/openclaw/.openclaw/workspace/skills/script-abstractions-manager/scripts/ABSTRACTIONS_MANAGER.py';

exec('/usr/bin/flock', '--wait', '900', $lock, '/usr/bin/python3', $script, @ARGV)
    or die "exec flock failed: $!\n";
