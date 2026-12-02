#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "050a7b865f7a8a60c64b16d314171128784c7c50f867559bd9970288129b95c6", "source_sha256": "f7cd9fc1fe6b9909bb0df672b2313709a085b2793c5d761844bc91cea2053c8c", "target_language": "perl5"}
# db_maintainer.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway2:db_maintainer.py
# auch in: OpenClaw@gateway2:db_maintainer_custom.py
# auch in: OpenClaw@gateway2:db-maintainer.py
# auch in: OpenClaw@gateway2:tmp/db_maintainer.py
# auch in: 2 weiteren Fundstellen
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use File::Path qw(make_path);
use File::Copy;
use File::Find;
use Digest::MD5;
use JSON;
use POSIX qw(strftime);
use Time::Piece;
use Time::Seconds;
use IPC::Run3;

=head1 NAME

Database Maintainer Sub-Agent

=head1 DESCRIPTION

Automated database maintenance with 30min checks, hourly backups (3 days retention),
band tree command execution for important/openclaw-tree.txt

=cut

my $WORKSPACE = "/workspace";
my $DB_DIR = "$WORKSPACE/db";
my $BACKUP_DIR = "$DB_DIR/backups";
my $LOG_DIR = "$WORKSPACE/logs/db-maintainer";
my $IMPORTANT_DIR = "$WORKSPACE/important";

# Verzeichnisse erstellen
make_path($BACKUP_DIR, {verbose => 0});
make_path($LOG_DIR, {verbose => 0});

package Logger;

sub new {
    my $class = shift;
    my $self = {};
    my $today = strftime('%Y-%m-%d', localtime);
    $self->{log_file} = "$LOG_DIR/$today.log";
    bless $self, $class;
    return $self;
}

sub log {
    my ($self, $level, $message) = @_;
    my $timestamp = strftime('%Y-%m-%d %H:%M:%S', localtime);
    my $line = "[$timestamp] [$level] $message\n";
    print $line;
    open(my $fh, '>>', $self->{log_file}) or die "Could not open log file: $!";
    print $fh $line;
    close($fh);
}

sub info { my ($self, $msg) = @_; $self->log('INFO', $msg); }
sub warn { my ($self, $msg) = @_; $self->log('WARN', $msg); }
sub error { my ($self, $msg) = @_; $self->log('ERROR', $msg); }

package DatabaseMaintainer;

sub new {
    my $class = shift;
    my $self = {};
    $self->{logger} = Logger->new();
    $self->{state_file} = "$DB_DIR/maintainer_state.json";
    $self->{retention_days} = 3;  # 3 Tage Backup-Aufbewahrung
    bless $self, $class;
    return $self;
}

sub load_state {
    my $self = shift;
    if (-f $self->{state_file}) {
        open(my $fh, '<', $self->{state_file}) or return {
            'last_check' => undef,
            'last_backup' => undef,
            'last_tree_update' => undef,
            'file_hashes' => {}
        };
        my $json_text = do { local $/; <$fh> };
        close($fh);
        return decode_json($json_text);
    }
    return {
        'last_check' => undef,
        'last_backup' => undef,
        'last_tree_update' => undef,
        'file_hashes' => {}
    };
}

sub save_state {
    my ($self, $state) = @_;
    open(my $fh, '>', $self->{state_file}) or die "Could not open state file: $!";
    print $fh encode_json($state);
    close($fh);
}

sub get_file_hash {
    my ($self, $filepath) = @_;
    eval {
        open(my $fh, '<', $filepath) or return undef;
        binmode($fh);
        my $md5 = Digest::MD5->new;
        $md5->addfile($fh);
        close($fh);
        return $md5->hexdigest;
    };
    return undef if $@;
    return undef;
}

sub run_tree_command {
    my $self = shift;
    eval {
        my @cmd = ('tree', '-a', '-L', '6', $WORKSPACE);
        my ($stdout, $stderr);
        run3(\@cmd, \undef, \$stdout, \$stderr);
        if ($? == 0) {
            $self->{logger}->info("tree -a -L 6 erfolgreich ausgeführt");
            return $stdout;
        } else {
            $self->{logger}->error("tree command fehlgeschlagen: $stderr");
            return undef;
        }
    };
    if ($@) {
        $self->{logger}->error("tree command Exception: $@");
        return undef;
    }
    return undef;
}

sub update_tree_file {
    my ($self, $tree_output) = @_;
    return 0 unless defined $tree_output;
    
    my $tree_file = "$IMPORTANT_DIR/openclaw-tree.txt";
    
    # Header mit Timestamp
    my $timestamp = strftime('%Y-%m-%dT%H:%M:%S', localtime);
    my $header = "# OpenClaw Workspace Tree
# Generiert: $timestamp
# Befehl: tree -a -L 6 $WORKSPACE
# Diese Datei wird automatisch von db-maintainer aktualisiert

";
    
    eval {
        open(my $fh, '>', $tree_file) or die "Cannot write to $tree_file: $!";
        print $fh $header;
        print $fh $tree_output;
        close($fh);
        $self->{logger}->info("openclaw-tree.txt aktualisiert: $tree_file");
        return 1;
    };
    if ($@) {
        $self->{logger}->error("Fehler beim Schreiben von openclaw-tree.txt: $@");
        return 0;
    }
    return 0;
}

sub scan_documentations {
    my $self = shift;
    my @docs = ();
    
    find(sub {
        return unless /\.md$/ && -f $_ && !-l $_;
        my $full_path = $File::Find::name;
        return if $full_path =~ m{/db/backups/} || $full_path =~ m{/node_modules/};
        
        my $relative_path = $full_path;
        $relative_path =~ s{^\Q$WORKSPACE\E/*}{};
        
        my @stat = stat($_);
        push @docs, {
            'path' => $relative_path,
            'hash' => $self->get_file_hash($_),
            'mtime' => $stat[9]
        };
    }, $WORKSPACE);
    
    return \@docs;
}

sub check_for_changes {
    my $self = shift;
    my $state = $self->load_state();
    my $current_docs = $self->scan_documentations();
    
    my @changes = ();
    my %current_hashes = ();
    
    for my $doc (@$current_docs) {
        my $path = $doc->{'path'};
        $current_hashes{$path} = $doc->{'hash'};
        
        if (!exists $state->{'file_hashes'}->{$path}) {
            push @changes, "NEW: $path";
        } elsif ($state->{'file_hashes'}->{$path} ne $doc->{'hash'}) {
            push @changes, "CHANGED: $path";
        }
    }
    
    # Prüfe auf gelöschte Dateien
    for my $old_path (keys %{$state->{'file_hashes'}}) {
        if (!exists $current_hashes{$old_path}) {
            push @changes, "DELETED: $old_path";
        }
    }
    
    return (\@changes, \%current_hashes);
}

sub update_databases {
    my $self = shift;
    eval {
        # Update docs.db
        my @cmd = ('python3', "$WORKSPACE/scripts/update_docs_db.py");
        my ($stdout, $stderr);
        run3(\@cmd, \undef, \$stdout, \$stderr);
        
        if ($? == 0) {
            $self->{logger}->info("docs.db aktualisiert");
            return 1;
        } else {
            $self->{logger}->error("DB-Update fehlgeschlagen: $stderr");
            return 0;
        }
    };
    if ($@) {
        $self->{logger}->error("DB-Update Exception: $@");
        return 0;
    }
    return 0;
}

sub update_tree_db_v2 {
    my $self = shift;
    eval {
        my @cmd = ('python3', "$WORKSPACE/scripts/tree_indexer_v2.py");
        my ($stdout, $stderr);
        run3(\@cmd, \undef, \$stdout, \$stderr);
        
        if ($? == 0) {
            $self->{logger}->info("tree.db v2 aktualisiert");
            return 1;
        } else {
            $self->{logger}->error("Tree-DB v2 fehlgeschlagen: $stderr");
            return 0;
        }
    };
    if ($@) {
        $self->{logger}->error("Tree-DB v2 Exception: $@");
        return 0;
    }
    return 0;
}

sub create_backup {
    my $self = shift;
    my $timestamp = strftime('%Y-%m-%d_%H-%M', localtime);
    
    for my $db_name ('docs.db', 'tree.db') {
        my $source = "$DB_DIR/$db_name";
        if (-f $source) {
            my $backup_name = "${timestamp}_${db_name}.bak";
            my $backup_path = "$BACKUP_DIR/$backup_name";
            copy($source, $backup_path) or warn "Failed to copy $source to $backup_path: $!";
            $self->{logger}->info("Backup erstellt: $backup_name");
        }
    }
    
    return $timestamp;
}

sub cleanup_old_backups {
    my $self = shift;
    my $cutoff = time() - ($self->{retention_days} * 24 * 60 * 60);
    my $deleted = 0;
    
    for my $db_name ('docs.db', 'tree.db') {
        opendir(my $dh, $BACKUP_DIR) or next;
        my @backups = grep { /\.${db_name}\.bak$/ && -f "$BACKUP_DIR/$_" } readdir($dh);
        closedir($dh);
        
        for my $backup (@backups) {
            # Extrahiere Datum aus Filename (Format: YYYY-MM-DD_HH-MM)
            eval {
                my ($date_part, $time_part) = split(/_/, $backup, 2);
                my ($year, $month, $day) = split(/-/, $date_part);
                my ($hour, $minute) = split(/-/, $time_part);
                my $backup_time = Time::Piece->strptime("$year-$month-$day $hour:$minute", "%Y-%m-%d %H:%M");
                
                if ($backup_time->epoch < $cutoff) {
                    unlink("$BACKUP_DIR/$backup") or warn "Failed to delete $backup: $!";
                    $deleted++;
                    $self->{logger}->info("Altes Backup gelöscht: $backup");
                }
            };
            if ($@) {
                $self->{logger}->warn("Konnte Backup-Datum nicht parsen: $backup");
            }
        }
    }
    
    if ($deleted == 0) {
        $self->{logger}->info("Keine alten Backups zum Löschen");
    } else {
        $self->{logger}->info("$deleted alte Backups gelöscht (< 3 Tage)");
    }
}

sub run_cycle {
    my $self = shift;
    $self->{logger}->info("=" x 60);
    $self->{logger}->info("DB MAINTAINER CYCLE START");
    $self->{logger}->info("=" x 60);
    
    my $state = $self->load_state();
    
    # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    $self->{logger}->info("Führe tree -a -L 8 aus...");
    my $tree_output = $self->run_tree_command();
    if (defined $tree_output) {
        $self->update_tree_file($tree_output);
        $state->{'last_tree_update'} = strftime('%Y-%m-%dT%H:%M:%S', localtime);
    }
    
    # 2. tree.db aktualisieren (intern v2)
    $self->{logger}->info("Aktualisiere tree.db v2...");
    $self->update_tree_db_v2();
    
    # 3. Änderungen prüfen
    $self->{logger}->info("Prüfe auf Dokumentations-Änderungen...");
    my ($changes_ref, $current_hashes_ref) = $self->check_for_changes();
    my @changes = @$changes_ref;
    
    if (@changes) {
        $self->{logger}->info(scalar(@changes) . " Änderungen gefunden:");
        my $count = 0;
        for my $change (@changes) {
            last if $count++ >= 10;
            $self->{logger}->info("  - $change");
        }
        if (@changes > 10) {
            $self->{logger}->info("  ... und " . (@changes-10) . " weitere");
        }
        
        # 4. docs.db aktualisieren
        $self->{logger}->info("Aktualisiere docs.db...");
        if ($self->update_databases()) {
            $state->{'last_check'} = strftime('%Y-%m-%dT%H:%M:%S', localtime);
            $state->{'file_hashes'} = $current_hashes_ref;
        }
    } else {
        $self->{logger}->info("Keine Dokumentations-Änderungen gefunden");
    }
    
    # 5. Prüfe ob Backup fällig (stündlich)
    my $last_backup = $state->{'last_backup'};
    my $do_backup = 0;
    
    if (defined $last_backup) {
        my $last_backup_time = Time::Piece->strptime($last_backup, "%Y-%m-%dT%H:%M:%S");
        $do_backup = (time() - $last_backup_time->epoch) >= 3600; # 1 hour
    } else {
        $do_backup = 1;
    }
    
    if ($do_backup) {
        $self->{logger}->info("Erstelle stündliches Backup...");
        my $timestamp = $self->create_backup();
        $state->{'last_backup'} = strftime('%Y-%m-%dT%H:%M:%S', localtime);
        
        # 6. Alte Backups aufräumen (3 Tage Retention)
        $self->{logger}->info("Räume alte Backups auf (3 Tage Retention)...");
        $self->cleanup_old_backups();
    } else {
        $self->{logger}->info("Backup nicht nötig (letztes < 1h)");
    }
    
    $self->save_state($state);
    
    $self->{logger}->info("=" x 60);
    $self->{logger}->info("DB MAINTAINER CYCLE END");
    $self->{logger}->info("=" x 60);
}

package main;

sub main {
    my $maintainer = DatabaseMaintainer->new();
    
    eval {
        $maintainer->run_cycle();
    };
    if ($@) {
        $maintainer->{logger}->error("CRITICAL ERROR: $@");
        exit(1);
    }
}

main() if __FILE__ eq $0;
