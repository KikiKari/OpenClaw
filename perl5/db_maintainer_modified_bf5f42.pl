#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "979a5bea3828127c6dc4d376133494315d997487582078eff26d1d462004a559", "source_sha256": "bf5f42b163736e39ac6cc25962a1fa20d11c1e128ce31df62325be06a905b8bb", "target_language": "perl5"}
# db_maintainer_modified.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_modified.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;

use File::Path qw(make_path);
use File::Spec;
use Digest::MD5 qw(md5_hex);
use JSON::PP;
use POSIX qw(strftime);
use IPC::Open3;
use IO::Select;

binmode STDOUT, ':encoding(UTF-8)';

# Aktualisierter Workspace-Pfad für die aktuelle Sandbox-Umgebung
my $WORKSPACE     = '/workspace';
my $DB_DIR        = File::Spec->catdir($WORKSPACE, 'db');
my $BACKUP_DIR    = File::Spec->catdir($DB_DIR, 'backups');
my $LOG_DIR       = File::Spec->catdir($WORKSPACE, 'logs', 'db-maintainer');
my $IMPORTANT_DIR = File::Spec->catdir($WORKSPACE, 'important');

# Verzeichnisse erstellen
make_path($BACKUP_DIR);
make_path($LOG_DIR);

package Logger;

# Einfacher Logger mit Datei-Ausgabe

sub new {
    my ($class) = @_;
    my $today = strftime('%Y-%m-%d', localtime);
    my $self = {
        log_file => File::Spec->catfile($LOG_DIR, "$today.log"),
    };
    return bless $self, $class;
}

sub log {
    my ($self, $level, $message) = @_;
    my $timestamp = strftime('%Y-%m-%d %H:%M:%S', localtime);
    my $line = "[$timestamp] [$level] $message";
    print "$line\n";
    if (open my $fh, '>>:encoding(UTF-8)', $self->{log_file}) {
        print $fh "$line\n";
        close $fh;
    } else {
        CORE::warn "Konnte Logdatei $self->{log_file} nicht öffnen: $!";
    }
}

sub info  { my ($self, $msg) = @_; $self->log('INFO',  $msg) }
sub warn  { my ($self, $msg) = @_; $self->log('WARN',  $msg) }
sub error { my ($self, $msg) = @_; $self->log('ERROR', $msg) }

1;

package DatabaseMaintainer;

sub new {
    my ($class) = @_;
    my $self = {
        logger         => Logger->new(),
        state_file     => File::Spec->catfile($DB_DIR, 'maintainer_state.json'),
        retention_days => 3,  # 3 Tage Backup-Aufbewahrung
    };
    return bless $self, $class;
}

# Lädt letzten Check-Zustand
sub load_state {
    my ($self) = @_;
    if (-e $self->{state_file}) {
        if (open my $fh, '<:encoding(UTF-8)', $self->{state_file}) {
            local $/;
            my $content = <$fh>;
            close $fh;
            my $state = eval { JSON::PP->new->decode($content) };
            return $state if $state;
        }
    }
    return {
        last_check       => undef,
        last_backup      => undef,
        last_tree_update => undef,
        file_hashes      => {},
    };
}

# Speichert aktuellen Zustand
sub save_state {
    my ($self, $state) = @_;
    my $json = JSON::PP->new->pretty->indent_length(2)->encode($state);
    if (open my $fh, '>:encoding(UTF-8)', $self->{state_file}) {
        print $fh $json;
        close $fh;
    } else {
        $self->{logger}->error("Konnte State-Datei $self->{state_file} nicht schreiben: $!");
    }
}

# Berechnet MD5-Hash einer Datei
sub get_file_hash {
    my ($self, $filepath) = @_;
    if (open my $fh, '<:raw', $filepath) {
        local $/;
        my $data = <$fh>;
        close $fh;
        return md5_hex($data);
    }
    return undef;
}

# Führt tree -a -L 8 auf workspace aus und gibt Ergebnis zurück
sub run_tree_command {
    my ($self) = @_;
    my $timeout = 60;

    my ($wtr, $rdr, $err);
    my $pid = eval { open3($wtr, $rdr, $err, 'tree', '-a', '-L', '8', $WORKSPACE) };
    if (!$pid) {
        my $e = $@ || 'unbekannter Fehler';
        $self->{logger}->error("tree command fehlgeschlagen: $e");
        return undef;
    }
    close $wtr;

    my $sel    = IO::Select->new($rdr, $err);
    my $stdout = '';
    my $stderr = '';
    my $start  = time();
    my $timed_out = 0;

    while ($sel->count > 0) {
        my @ready = $sel->can_read(1);
        if (!@ready) {
            if (time() - $start > $timeout) {
                $timed_out = 1;
                last;
            }
            next;
        }
        for my $fh (@ready) {
            my $buf;
            my $n = sysread($fh, $buf, 65536);
            if (!defined $n || $n == 0) {
                $sel->remove($fh);
                next;
            }
            if (fileno($fh) == fileno($rdr)) {
                $stdout .= $buf;
            } else {
                $stderr .= $buf;
            }
        }
        if (time() - $start > $timeout) {
            $timed_out = 1;
            last;
        }
    }

    if ($timed_out) {
        kill 'TERM', $pid;
        waitpid($pid, 0);
        $self->{logger}->error("tree command fehlgeschlagen: Timeout nach ${timeout}s");
        return undef;
    }

    waitpid($pid, 0);
    my $rc = $? >> 8;
    if ($rc == 0) {
        $self->{logger}->info("tree -a -L 8 erfolgreich ausgeführt");
        return $stdout;
    }
    $self->{logger}->error("tree command fehlgeschlagen: $stderr");
    return undef;
}

1;
