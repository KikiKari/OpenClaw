#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "fceafff7fd6ace1647d120fff3086b3aceb3e759abeb38f20e0e5f26979b3d83", "source_sha256": "798b4e7a5cac0730fd574c00315844603ba1567a831b167368d86c9ceeba4b49", "target_language": "perl5"}
# run_sync_agent.go — portiert nach perl5
# Quelle: go, Manager: run_sync_agent.go
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Temp qw(tempfile);
use File::Spec;
use POSIX qw(WEXITSTATUS);

# Konstante für den Pfad zum Python-Skript
my $SRC = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py";

# Lese den Python-Skriptinhalt
my $content;
eval {
    open(my $fh, '<', $SRC) or die "Fehler beim Lesen der Datei $SRC: $!";
    local $/; # Setze den String-Delimiter auf undefiniert, um den gesamten Inhalt zu lesen
    $content = <$fh>;
    close $fh;
};
if ($@) {
    print STDERR "Fehler beim Lesen der Datei $SRC: $@\n";
    exit 1;
}

# Ersetze Pfade
my $code = $content;
$code =~ s|/home/openclaw/.openclaw/workspace|/workspace|g;

# Erstelle temporäre Datei für das modifizierte Skript
my ($tmpfile, $tmpname) = tempfile(unlink_on_exit => 1);

# Schreibe den modifizierten Code in die temporäre Datei
open(my $fh_out, '>', $tmpname) or do {
    print STDERR "Fehler beim Schreiben in die temporäre Datei: $!\n";
    exit 1;
};
print $fh_out $code;
close $fh_out;

# Bereite Argumente vor: python-Skript-Pfad + ursprüngliche Argumente
my @args = ();
# Füge den Pfad zur temporären Datei hinzu
push @args, $tmpname;
# Füge die ursprünglichen Argumente (ab Index 1) hinzu
for my $i (1 .. $#ARGV) {
    push @args, $ARGV->[$i];
}

# Führe das Python-Skript mit den Argumenten aus
my $cmd = "python3";
my @cmd_args = @args;

# Führe den Befehl aus und leite I/O um
my $exit_code = system("$cmd @cmd_args");

# Prüfe den Exit-Code
if ($exit_code == -1) {
    # Fehler beim Ausführen des Prozesses (z.B. Befehl nicht gefunden)
    print STDERR "Fehler beim Ausführen des Skripts: $!\n";
    exit 1;
} elsif ($exit_code != 0) {
    # Der Prozess ist beendet, aber mit einem nicht-null Exit-Code
    # system() gibt den Exit-Code als -exit_code zurück, wenn er nicht 0 ist.
    my $status = $exit_code >> 8; # Auf einigen Systemen ist der Exit-Code im oberen Byte
    # Auf modernen Systemen ist der Rückgabewert von system() oft der tatsächliche Exit-Code,
    # aber um das Verhalten von exec.ExitError zu emulieren, prüfen wir den Status.
    # Da wir system() verwenden, ist der Rückgabewert oft der Status des Prozesses.
    # Wir verwenden WEXITSTATUS, falls wir exec verwenden würden, aber bei system() ist es einfacher:
    my $actual_exit_code = $exit_code & 0xFF; # Nimmt den unteren Byte, was oft der Exit-Code ist
    if ($actual_exit_code != 0) {
        exit $actual_exit_code;
    }
}

# Wenn der Exit-Code 0 ist, wird das Skript erfolgreich beendet.
exit 0;
