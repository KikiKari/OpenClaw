#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "0ffebbff4dc44dbf8e11bf6ae54b6782b6eac7b080b00eadaebb27ff100f8b73", "source_sha256": "2fbb1bf9915d5fef7d76c9ddcf7e1c42963604eeed1dcd8b01b6ce9be2b780b0", "target_language": "perl5"}
# run_sync_agent.js — portiert nach perl5
# Quelle: javascript, Manager: run_sync_agent.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long;
use File::Path qw(make_path);
use Exception::Class;

our $SRC = '/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py';

# Fügt /workspace/scripts zum Python-Pfad hinzu
$ENV{PYTHONPATH} = "/workspace/scripts:" . ($ENV{PYTHONPATH} // '');

# Lies die Datei und ersetze den Pfad
my $code = do {
    open my $fh, '<', $SRC or die $!;
    local $/;
    my $data = <$fh>;
    close $fh;
    $data;
};

$code =~ s{\Q'/home/openclaw/.openclaw/workspace'\E}{'/workspace'};

# Setze die Argumente
my @args = ($SRC, @ARGV);

# Führe den Code aus
# In Perl können wir Python-Code nicht direkt ausführen,
# daher verwenden wir execSync um Python aufzurufen
sub main {
    my $python_code = "import sys\nsys.path.insert(0, '/workspace/scripts')\n" . $code;

    my $cmd = "python3 -c \"" . $python_code . "\" " . join(' ', @ARGV[1..$#ARGV]);

    system($cmd);
    return $?;
}

main();
