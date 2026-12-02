#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "21aefa06c77c87859a8cec6c4ae967fb1dd99a785846736cd18352de58c15bbb", "source_sha256": "a31945a81504b911c77559a9bed77b74bf3d3be4f62892c7c85a3398598ddd53", "target_language": "perl5"}
# db_maintainer_mod.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway2:tmp/db_maintainer_mod.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use File::Path qw(make_path);
use File::Copy qw(copy);
use File::Basename qw(basename);
use Digest::SHA;
use JSON::PP;
use POSIX qw(strftime);

our $WORKSPACE     = "/workspace";
our $DB_DIR        = "$WORKSPACE/db";
our $BACKUP_DIR    = "$DB_DIR/backups";
our $LOG_DIR       = "$WORKSPACE/logs/db-maintainer";
our $IMPORTANT_DIR = "$WORKSPACE/important";

# Verzeichnisse erstellen
make_path($BACKUP_DIR);
make_path($LOG_DIR);
make_path($IMPORTANT_DIR);

package Logger;

# Einfacher Logger mit Datei-Ausgabe
sub new {
    my ($class) = @_;
    my $today = POSIX::strftime('%Y-%m-%d', localtime);
    my $self = { log_file => "$main::LOG_DIR/$today.log" };
    return bless $self, $class;
}

sub log {
    my ($self, $level, $message) = @_;
    my $timestamp = POSIX::strftime('%Y-%m-%d %H:%M:%S', localtime);
    my $line = "[$timestamp] [$level] $message";
    print "$line\n";
    if (open my $fh, '>>', $self->{log_file}) {
        print $fh "$line\n";
        close $fh;
    }
    else {
        warn "Logdatei $self->{log_file} nicht schreibbar: $!\n";
    }
    return;
}

package main;

# DBI/DBD::SQLite ist optional; ohne die Module wird das sqlite3-Kommando benutzt
my $HAS_DBI = eval { require DBI; require DBD::SQLite; 1 } ? 1 : 0;

sub run_cmd {
    my @cmd = @_;
    open my $fh, '-|', @cmd or return ("", -1);
    local $/;
    my $out = <$fh>;
    close $fh;
    my $rc = $? >> 8;
    $out = '' unless defined $out;
    return ($out, $rc);
}

sub copy2 {
    my ($from, $to) = @_;
    return 0 unless copy($from, $to);
    my @st = stat($from);
    utime $st[8], $st[9], $to if @st;
    return 1;
}

sub file_sha256 {
    my ($path) = @_;
    open my $fh, '<:raw', $path or return undef;
    my $sha = Digest::SHA->new(256);
    $sha->addfile($fh);
    close $fh;
    return $sha->hexdigest;
}

sub list_databases {
    my @dbs;
    opendir(my $dh, $DB_DIR) or return ();
    while (my $entry = readdir $dh) {
        next if $entry =~ /^\./;
        next unless $entry =~ /\.(db|sqlite|sqlite3)$/i;
        my $path = "$DB_DIR/$entry";
        next unless -f $path;
        push @dbs, $path;
    }
    closedir $dh;
    return sort @dbs;
}

sub check_database {
    my ($logger, $db_path) = @_;
    my $name = basename($db_path);
    my $hash = file_sha256($db_path);
    my $result;
    my $ok = 0;

    if ($HAS_DBI) {
        $ok = eval {
            my $dbh = DBI->connect(
                "dbi:SQLite:dbname=$db_path", '', '',
                { RaiseError => 1, PrintError => 0 }
            );
            my $rows = $dbh->selectall_arrayref('PRAGMA integrity_check');
            $dbh->disconnect;
            $result = join('; ', map { $_->[0] } @$rows);
            1;
        };
        $result = "FEHLER: $@" unless $ok;
    }
    else {
        my ($out, $rc) = run_cmd('sqlite3', $db_path, 'PRAGMA integrity_check;');
        if ($rc == 0) {
            $result = $out;
            $ok = 1;
        }
        else {
            $result = "FEHLER: sqlite3 rc=$rc $out";
        }
    }

    $result = '' unless defined $result;
    $result =~ s/\s+\z//;

    if ($ok && $result eq 'ok') {
        $logger->log('INFO', "Integritaetspruefung OK: $name (sha256=$hash)");
        return 1;
    }

    $logger->log('ERROR', "Integritaetspruefung fehlgeschlagen: $name -> $result");
    return 0;
}

sub backup_database {
    my ($logger, $db_path) = @_;
    my $name  = basename($db_path);
    my $stamp = strftime('%Y%m%d-%H%M%S', localtime);
    my $target = "$BACKUP_DIR/${name}.$stamp.bak";

    if (copy2($db_path, $target)) {
        $logger->log('INFO', "Backup erstellt: $target");
        return $target;
    }

    $logger->log('ERROR', "Backup fehlgeschlagen fuer $db_path: $!");
    return undef;
}

sub cleanup_backups {
    my ($logger, $max_age_seconds) = @_;
    my $now = time;
    my $removed = 0;

    opendir(my $dh, $BACKUP_DIR) or return 0;
    while (my $entry = readdir $dh) {
        next if $entry =~ /^\./;
        my $path = "$BACKUP_DIR/$entry";
        next unless -f $path;
        my $mtime = (stat $path)[9];
        next unless defined $mtime;
        next unless $now - $mtime > $max_age_seconds;

        if (unlink $path) {
            $removed++;
            $logger->log('INFO', "Altes Backup entfernt: $path");
        }
        else {
            $logger->log('WARN', "Backup konnte nicht entfernt werden: $path: $!");
        }
    }
    closedir $dh;

    return $removed;
}

sub run_tree_command {
    my ($logger) = @_;
    my $target = "$IMPORTANT_DIR/openclaw-tree.txt";

    my ($out, $rc) = run_cmd('band', 'tree', $WORKSPACE);
    if ($rc != 0 || $out eq '') {
        $logger->log('WARN', "'band tree' fehlgeschlagen (rc=$rc), verwende find als Ersatz");
        ($out, $rc) = run_cmd('find', $WORKSPACE, '-maxdepth', '4', '-print');
    }

    if ($rc != 0) {
        $logger->log('ERROR', "Tree-Befehl fehlgeschlagen (rc=$rc)");
        return 0;
    }

    my $tmp = "$target.tmp";
    if (open my $fh, '>', $tmp) {
        print $fh $out;
        close $fh;
        if (rename $tmp, $target) {
            $logger->log('INFO', "Tree nach $target geschrieben (" . length($out) . " Bytes)");
            return 1;
        }
        $logger->log('ERROR', "Umbenennen nach $target fehlgeschlagen: $!");
        return 0;
    }

    $logger->log('ERROR', "Konnte $tmp nicht schreiben: $!");
    return 0;
}

sub load_state {
    my $path = "$LOG_DIR/state.json";
    return {} unless -f $path;

    open my $fh, '<', $path or return {};
    local $/;
    my $raw = <$fh>;
    close $fh;

    my $data = eval { JSON::PP->new->decode($raw) };
    return (ref $data eq 'HASH') ? $data : {};
}

sub save_state {
    my ($state) = @_;
    my $path = "$LOG_DIR/state.json";

    open my $fh, '>', $path or return 0;
    print $fh JSON::PP->new->canonical->encode($state);
    close $fh;
    return 1;
}

sub run_checks {
    my ($logger) = @_;
    my @dbs = list_databases();

    if (!@dbs) {
        $logger->log('WARN', "Keine Datenbanken in $DB_DIR gefunden");
    }

    for my $db (@dbs) {
        check_database($logger, $db);
    }

    run_tree_command($logger);
    return;
}

sub run_backups {
    my ($logger) = @_;
    my @dbs = list_databases();

    for my $db (@dbs) {
        backup_database($logger, $db);
    }
    return;
}

sub main {
    my $logger = Logger->new();
    $logger->log('INFO', 'DB Maintainer gestartet');

    my $state = load_state();

    my $check_interval  = 30 * 60;          # 30 Minuten
    my $backup_interval = 60 * 60;          # 1 Stunde
    my $retention       = 3 * 24 * 60 * 60; # 3 Tage

    while (1) {
        my $now = time;

        if (!defined $state->{last_check} || $now - $state->{last_check} >= $check_interval) {
            run_checks($logger);
            $state->{last_check} = $now;
            save_state($state);
        }

        if (!defined $state->{last_backup} || $now - $state->{last_backup} >= $backup_interval) {
            run_backups($logger);
            cleanup_backups($logger, $retention);
            $state->{last_backup} = $now;
            save_state($state);
        }

        sleep 60;
    }

    return 0;
}

exit main();
