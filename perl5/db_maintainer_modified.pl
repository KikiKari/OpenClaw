#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "3cccecd086b1f759cb0d8e34c4be96ae5ef7129de4cf79321199043d88c6b998", "source_sha256": "28dc4d8a4fae9b52f4c819847295d39a8cb5619addbeacc425d2c9f4a32fa1c9", "target_language": "perl5"}
# db_maintainer_modified.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway2:db_maintainer_modified.py
# auch in: OpenClaw@gateway2:db_maintainer_fixed.py
# auch in: OpenClaw@gateway2:skills/db-maintainer/scripts/db_maintainer.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Path qw(make_path);
use File::Copy qw(copy);
use File::Glob qw(bsd_glob);
use JSON::PP;
use Time::Piece;
use Time::Local;
use Cwd qw(abs_path);
use File::Basename;
use File::Spec;
use POSIX qw(strftime);

# Konfiguration
my $WORKSPACE = "/home/openclaw/.openclaw/workspace";
my $DB_DIR = File::Spec->catdir($WORKSPACE, "db");
my $BACKUP_DIR = File::Spec->catdir($DB_DIR, "backups");
my $LOG_DIR = File::Spec->catdir($WORKSPACE, "logs", "db-maintainer");
my $IMPORTANT_DIR = File::Spec->catdir($WORKSPACE, "important");

# Verzeichnisse erstellen
make_path($BACKUP_DIR, { mode => 0755 });
make_path($LOG_DIR, { mode => 0755 });

# Logger-Klasse
package Logger;

sub new {
    my ($class) = @_;
    my $today = Time::Piece->new->strftime('%Y-%m-%d');
    my $self = {
        log_file => File::Spec->catfile($::LOG_DIR, "$today.log")
    };
    bless $self, $class;
    return $self;
}

sub log {
    my ($self, $level, $message) = @_;
    my $timestamp = Time::Piece->new->strftime('%Y-%m-%d %H:%M:%S');
    my $line = "[$timestamp] [$level] $message";
    print "$line\n";
    open my $fh, '>>', $self->{log_file} or die "Konnte Logdatei nicht öffnen: $!";
    print $fh "$line\n";
    close $fh;
}

sub info { shift->log('INFO', @_) }
sub warn { shift->log('WARN', @_) }
sub error { shift->log('ERROR', @_) }

# Hauptklasse
package DatabaseMaintainer;

sub new {
    my ($class) = @_;
    my $self = {
        logger => Logger->new(),
        state_file => File::Spec->catfile($::DB_DIR, "maintainer_state.json"),
        retention_days => 3
    };
    bless $self, $class;
    return $self;
}

sub load_state {
    my ($self) = @_;
    if (-e $self->{state_file}) {
        open my $fh, '<', $self->{state_file} or die "Konnte State-Datei nicht öffnen: $!";
        local $/ = undef;
        my $content = <$fh>;
        close $fh;
        my $json = JSON::PP->new->utf8->canonical;
        my $data = $json->decode($content);
        return $data;
    }
    return {
        last_check => undef,
        last_backup => undef,
        last_tree_update => undef,
        file_hashes => {}
    };
}

sub save_state {
    my ($self, $state) = @_;
    open my $fh, '>', $self->{state_file} or die "Konnte State-Datei nicht schreiben: $!";
    my $json = JSON::PP->new->utf8->canonical->indent->indent_length(2);
    print $fh $json->encode($state);
    close $fh;
}

sub get_file_hash {
    my ($self, $filepath) = @_;
    eval {
        open my $fh, '<:raw', $filepath or die "Konnte Datei nicht öffnen: $!";
        my $md5 = Digest::MD5->new;
        $md5->addfile($fh);
        close $fh;
        return $md5->hexdigest;
    };
    return $@ ? undef : $@;
}

sub run_tree_command {
    my ($self) = @_;
    eval {
        my $cmd = "tree -a -L 6 " . quotemeta($::WORKSPACE);
        open my $fh, '-|', $cmd or die "Konnte tree nicht starten: $!";
        local $/ = undef;
        my $output = <$fh>;
        close $fh;
        if ($? == 0) {
            $self->{logger}->info("tree -a -L 6 erfolgreich ausgeführt");
            return $output;
        } else {
            $self->{logger}->error("tree command fehlgeschlagen: $?");
            return undef;
        }
    };
    if ($@) {
        $self->{logger}->error("tree command Exception: $@");
        return undef;
    }
}

sub update_tree_file {
    my ($self, $tree_output) = @_;
    return 0 unless defined $tree_output && length($tree_output) > 0;
    
    my $tree_file = File::Spec->catfile($::IMPORTANT_DIR, "openclaw-tree.txt");
    my $timestamp = Time::Piece->new->isoformat;
    
    my $header = "# OpenClaw Workspace Tree\n" .
                 "# Generiert: $timestamp\n" .
                 "# Befehl: tree -a -L 6 $::WORKSPACE\n" .
                 "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
    
    eval {
        open my $fh, '>', $tree_file or die "Konnte Datei nicht schreiben: $!";
        print $fh $header;
        print $fh $tree_output;
        close $fh;
        $self->{logger}->info("openclaw-tree.txt aktualisiert: $tree_file");
        return 1;
    };
    if ($@) {
        $self->{logger}->error("Fehler beim Schreiben von openclaw-tree.txt: $@");
        return 0;
    }
}

sub scan_documentations {
    my ($self) = @_;
    my @docs;
    
    # Glob patterns
    my @patterns = ('*.md', '**/*.md');
    
    for my $pattern (@patterns) {
        my @files;
        if ($pattern eq '**/*.md') {
            # Rekursives Globbing
            eval {
                require File::Find;
                File::Find::find({
                    wanted => sub {
                        return unless -f $_ && $_ =~ /\.md$/;
                        return if $_ =~ m{db/backups/} || $_ =~ m{node_modules/};
                        push @files, $File::Find::name;
                    },
                    no_chdir => 1
                }, $::WORKSPACE);
            };
            if ($@) {
                $self->{logger}->warn("File::Find fehlgeschlagen: $@");
                next;
            }
        } else {
            @files = bsd_glob(File::Spec->catfile($::WORKSPACE, $pattern));
        }
        
        for my $md_file (@files) {
            next unless -f $md_file && ! -l $md_file;
            next if $md_file =~ m{db/backups/} || $md_file =~ m{node_modules/};
            
            my $rel_path = File::Spec->abs2rel($md_file, $::WORKSPACE);
            my $hash = $self->get_file_hash($md_file);
            my $mtime = (stat($md_file))[9];
            
            push @docs, {
                path => $rel_path,
                hash => $hash,
                mtime => $mtime
            };
        }
    }
    
    return \@docs;
}

sub check_for_changes {
    my ($self) = @_;
    my $state = $self->load_state();
    my $current_docs = $self->scan_documentations();
    
    my @changes;
    my %current_hashes;
    
    for my $doc (@$current_docs) {
        my $path = $doc->{path};
        $current_hashes{$path} = $doc->{hash};
        
        if (!exists $state->{file_hashes}{$path}) {
            push @changes, "NEW: $path";
        } elsif ($state->{file_hashes}{$path} ne $doc->{hash}) {
            push @changes, "CHANGED: $path";
        }
    }
    
    # Prüfe auf gelöschte Dateien
    for my $old_path (keys %{$state->{file_hashes}}) {
        if (!exists $current_hashes{$old_path}) {
            push @changes, "DELETED: $old_path";
        }
    }
    
    return (\@changes, \%current_hashes);
}

sub update_databases {
    my ($self) = @_;
    eval {
        my $script = File::Spec->catfile($::WORKSPACE, "scripts", "update_docs_db.py");
        my $cmd = "python3 " . quotemeta($script);
        open my $fh, '-|', $cmd or die "Konnte update_docs_db.py nicht starten: $!";
        local $/ = undef;
        my $output = <$fh>;
        close $fh;
        
        if ($? == 0) {
            $self->{logger}->info("docs.db aktualisiert");
            return 1;
        } else {
            $self->{logger}->error("DB-Update fehlgeschlagen: $?");
            return 0;
        }
    };
    if ($@) {
        $self->{logger}->error("DB-Update Exception: $@");
        return 0;
    }
}

sub update_tree_db_v2 {
    my ($self) = @_;
    eval {
        my $script = File::Spec->catfile($::WORKSPACE, "scripts", "tree_indexer_v2.py");
        my $cmd = "python3 " . quotemeta($script);
        open my $fh, '-|', $cmd or die "Konnte tree_indexer_v2.py nicht starten: $!";
        local $/ = undef;
        my $output = <$fh>;
        close $fh;
        
        if ($? == 0) {
            $self->{logger}->info("tree.db v2 aktualisiert");
            return 1;
        } else {
            $self->{logger}->error("Tree-DB v2 fehlgeschlagen: $?");
            return 0;
        }
    };
    if ($@) {
        $self->{logger}->error("Tree-DB v2 Exception: $@");
        return 0;
    }
}

sub create_backup {
    my ($self) = @_;
    my $timestamp = Time::Piece->new->strftime('%Y-%m-%d_%H-%M');
    
    for my $db_name ('docs.db', 'tree.db') {
        my $source = File::Spec->catfile($::DB_DIR, $db_name);
        if (-e $source) {
            my $backup_name = "${timestamp}_${db_name}.bak";
            my $backup_path = File::Spec->catfile($::BACKUP_DIR, $backup_name);
            copy($source, $backup_path) or die "Konnte Backup nicht erstellen: $!";
            $self->{logger}->info("Backup erstellt: $backup_name");
        }
    }
    
    return $timestamp;
}

sub cleanup_old_backups {
    my ($self) = @_;
    my $cutoff_time = time() - ($self->{retention_days} * 86400);
    my $deleted = 0;
    
    for my $db_name ('docs.db', 'tree.db') {
        my $pattern = File::Spec->catfile($::BACKUP_DIR, "*_${db_name}.bak");
        my @backups = bsd_glob($pattern);
        
        for my $backup (@backups) {
            my $basename = basename($backup);
            my @parts = split /_/, $basename;
            next unless @parts >= 2;
            
            my $date_str = $parts[0];
            my $time_str = $parts[1];
            $time_str =~ s/\.bak$//;
            
            eval {
                my ($year, $month, $day) = split /-/, $date_str;
                my ($hour, $min) = split /-/, $time_str;
                my $backup_epoch = timelocal(0, $min, $hour, $day, $month - 1, $year - 1900);
                
                if ($backup_epoch < $cutoff_time) {
                    unlink $backup or die "Konnte Backup nicht löschen: $!";
                    $deleted++;
                    $self->{logger}->info("Altes Backup gelöscht: $basename");
                }
            };
            if ($@) {
                $self->{logger}->warn("Konnte Backup-Datum nicht parsen: $basename");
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
    my ($self) = @_;
    $self->{logger}->info("=" x 60);
    $self->{logger}->info("DB MAINTAINER CYCLE START");
    $self->{logger}->info("=" x 60);
    
    my $state = $self->load_state();
    
    # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
    $self->{logger}->info("Führe tree -a -L 8 aus...");
    my $tree_output = $self->run_tree_command();
    if (defined $tree_output && length($tree_output) > 0) {
        $self->update_tree_file($tree_output);
        $state->{last_tree_update} = Time::Piece->new->isoformat;
    }
    
    # 2. tree.db aktualisieren (intern v2)
    $self->{logger}->info("Aktualisiere tree.db v2...");
    $self->update_tree_db_v2();
    
    # 3. Änderungen prüfen
    $self->{logger}->info("Prüfe auf Dokumentations-Änderungen...");
    my ($changes, $current_hashes) = $self->check_for_changes();
    
    if (@$changes) {
        $self->{logger}->info(scalar(@$changes) . " Änderungen gefunden:");
        for my $i (0 .. $#{$changes}) {
            last if $i >= 10;
            $self->{logger}->info("  - " . $changes->[$i]);
        }
        if (@$changes > 10) {
            $self->{logger}->info("  ... und " . (@$changes - 10) . " weitere");
        }
        
        # 4. docs.db aktualisieren
        $self->{logger}->info("Aktualisiere docs.db...");
        if ($self->update_databases()) {
            $state->{last_check} = Time::Piece->new->isoformat;
            $state->{file_hashes} = $current_hashes;
        }
    } else {
        $self->{logger}->info("Keine Dokumentations-Änderungen gefunden");
    }
    
    # 5. Prüfe ob Backup fällig (stündlich)
    my $last_backup = $state->{last_backup};
    my $do_backup = 0;
    
    if (defined $last_backup) {
        my $last_backup_time = Time::Piece->new($last_backup);
        my $diff = time() - $last_backup_time->epoch;
        $do_backup = ($diff >= 3600);
    } else {
        $do_backup = 1;
    }
    
    if ($do_backup) {
        $self->{logger}->info("Erstelle stündliches Backup...");
        my $timestamp = $self->create_backup();
        $state->{last_backup} = Time::Piece->new->isoformat;
        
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

# Hauptprogramm
package main;

my $maintainer = DatabaseMaintainer->new();

eval {
    $maintainer->run_cycle();
};
if ($@) {
    $maintainer->{logger}->error("CRITICAL ERROR: $@");
    exit 1;
}
