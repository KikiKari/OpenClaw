#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "43a1365ae508c93a0ece265331a7296b030c58bd9222e79cd6867991c0da29e2", "source_sha256": "3ee904e4ee842489bd9bef8522f5a93fc06583e6cb1c3c5243afae19a4e2ed5f", "target_language": "perl5"}
# db_maintainer.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway1:skills/db-maintainer/scripts/db_maintainer.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use JSON::PP;
use Digest::MD5 qw(md5_hex);
use File::Copy qw(copy);
use File::Path qw(make_path);
use File::Find qw(find);
use File::Spec;
use File::Basename;
use Cwd qw(abs_path);
use POSIX qw(strftime);

=head1 NAME

Database Maintainer Sub-Agent

=head1 DESCRIPTION

Automated database maintenance with 30min checks, hourly backups (3 days retention),
band tree command execution for important/openclaw-tree.txt

=cut

my $WORKSPACE = "/home/openclaw/.openclaw/workspace";
my $DB_DIR = "$WORKSPACE/db";
my $BACKUP_DIR = "$DB_DIR/backups";
my $LOG_DIR = "$WORKSPACE/logs/db-maintainer";
my $IMPORTANT_DIR = "$WORKSPACE/important";

# Verzeichnisse erstellen
make_path($BACKUP_DIR, { verbose => 0 });
make_path($LOG_DIR, { verbose => 0 });

package Logger {
    sub new {
        my ($class) = @_;
        my $self = {};
        bless $self, $class;
        my $today = strftime('%Y-%m-%d', localtime);
        $self->{log_file} = "$LOG_DIR/$today.log";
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
}

package DatabaseMaintainer {
    sub new {
        my ($class) = @_;
        my $self = {
            logger => Logger->new(),
            state_file => "$DB_DIR/maintainer_state.json",
            retention_days => 3,
        };
        bless $self, $class;
        return $self;
    }
    
    sub load_state {
        my ($self) = @_;
        if (-f $self->{state_file}) {
            open(my $fh, '<', $self->{state_file}) or die "Cannot open state file: $!";
            my $json_text = do { local $/; <$fh> };
            close($fh);
            my $data = eval { decode_json($json_text) };
            return $data if $data;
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
        open(my $fh, '>', $self->{state_file}) or die "Cannot write to state file: $!";
        print $fh encode_json($state);
        close($fh);
    }
    
    sub get_file_hash {
        my ($self, $filepath) = @_;
        if (!-f $filepath) {
            return undef;
        }
        open(my $fh, '<', $filepath) or return undef;
        binmode($fh);
        my $digest = md5_hex(<$fh>);
        close($fh);
        return $digest;
    }
    
    sub run_tree_command {
        my ($self) = @_;
        eval {
            local $SIG{ALRM} = sub { die "timeout\n" };
            alarm(60);
            my $output = `tree -a -L 8 '$WORKSPACE' 2>/dev/null`;
            alarm(0);
            if ($? == 0) {
                $self->{logger}->info("tree -a -L 8 erfolgreich ausgeführt");
                return $output;
            } else {
                $self->{logger}->error("tree command fehlgeschlagen: $!");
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
        return 0 unless defined $tree_output;
        
        my $tree_file = "$IMPORTANT_DIR/openclaw-tree.txt";
        my $timestamp = strftime('%Y-%m-%dT%H:%M:%S', localtime);
        my $header = "# OpenClaw Workspace Tree\n# Generiert: $timestamp\n# Befehl: tree -a -L 8 $WORKSPACE\n# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";
        
        eval {
            open(my $fh, '>', $tree_file) or die "Cannot write to tree file: $!";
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
    }
    
    sub scan_documentations {
        my ($self) = @_;
        my @docs;
        my @files;
        
        find(sub {
            return unless /\.md$/ && -f $_ && !-l $_;
            my $full_path = $File::Find::name;
            return if $full_path =~ m{/db/backups/} || $full_path =~ m{/node_modules/};
            push @files, $full_path;
        }, $WORKSPACE);
        
        for my $file (@files) {
            my $rel_path = $file;
            $rel_path =~ s/^$WORKSPACE\/?//;
            my $hash = $self->get_file_hash($file);
            my @stat = stat($file);
            push @docs, {
                path => $rel_path,
                hash => $hash,
                mtime => $stat[9],
            };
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
            local $SIG{ALRM} = sub { die "timeout\n" };
            alarm(60);
            system("python3 $WORKSPACE/scripts/update_docs_db.py >/dev/null 2>&1");
            alarm(0);
            if ($? == 0) {
                $self->{logger}->info("docs.db aktualisiert");
                return 1;
            } else {
                $self->{logger}->error("DB-Update fehlgeschlagen: $!");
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
            local $SIG{ALRM} = sub { die "timeout\n" };
            alarm(120);
            system("python3 $WORKSPACE/scripts/tree_indexer_v2.py >/dev/null 2>&1");
            alarm(0);
            if ($? == 0) {
                $self->{logger}->info("tree.db v2 aktualisiert");
                return 1;
            } else {
                $self->{logger}->error("Tree-DB v2 fehlgeschlagen: $!");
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
        my $timestamp = strftime('%Y-%m-%d_%H-%M', localtime);
        
        for my $db_name ('docs.db', 'tree.db') {
            my $source = "$DB_DIR/$db_name";
            if (-f $source) {
                my $backup_name = "${timestamp}_${db_name}.bak";
                my $backup_path = "$BACKUP_DIR/$backup_name";
                copy($source, $backup_path) or $self->{logger}->error("Failed to copy $source to $backup_path: $!");
                $self->{logger}->info("Backup erstellt: $backup_name");
            }
        }
        return $timestamp;
    }
    
    sub cleanup_old_backups {
        my ($self) = @_;
        my $cutoff = time() - ($self->{retention_days} * 24 * 60 * 60);
        my $deleted = 0;
        
        for my $db_name ('docs.db', 'tree.db') {
            opendir(my $dh, $BACKUP_DIR) or next;
            my @backups = grep { /\.${db_name}\.bak$/ } readdir($dh);
            closedir($dh);
            
            for my $backup (@backups) {
                my $backup_path = "$BACKUP_DIR/$backup";
                # Extrahiere Datum aus filename (Format: YYYY-MM-DD_HH-MM)
                if ($backup =~ /^(\d{4}-\d{2}-\d{2})_(\d{2}-\d{2})_/) {
                    my $date_part = $1;
                    my $time_part = $2;
                    my $backup_time_str = "${date_part}_${time_part}";
                    my $backup_time = eval {
                        require Time::Piece;
                        Time::Piece->strptime($backup_time_str, '%Y-%m-%d_%H-%M');
                    };
                    if (!$@ && $backup_time && $backup_time->epoch < $cutoff) {
                        unlink($backup_path) or $self->{logger}->warn("Could not delete old backup: $backup_path");
                        $deleted++;
                        $self->{logger}->info("Altes Backup gelöscht: $backup");
                    }
                } else {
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
        my ($self) = @_;
        $self->{logger}->info("=" x 60);
        $self->{logger}->info("DB MAINTAINER CYCLE START");
        $self->{logger}->info("=" x 60);
        
        my $state = $self->load_state();
        
        # 1. Tree-Befehl ausführen und in openclaw-tree.txt schreiben
        $self->{logger}->info("Führe tree -a -L 8 aus...");
        my $tree_output = $self->run_tree_command();
        if ($tree_output) {
            $self->update_tree_file($tree_output);
            $state->{last_tree_update} = strftime('%Y-%m-%dT%H:%M:%S', localtime);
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
                $self->{logger}->info("  ... und " . (@changes - 10) . " weitere");
            }
            
            # 4. docs.db aktualisieren
            $self->{logger}->info("Aktualisiere docs.db...");
            if ($self->update_databases()) {
                $state->{last_check} = strftime('%Y-%m-%dT%H:%M:%S', localtime);
                $state->{file_hashes} = $current_hashes_ref;
            }
        } else {
            $self->{logger}->info("Keine Dokumentations-Änderungen gefunden");
        }
        
        # 5. Prüfe ob Backup fällig (stündlich)
        my $do_backup = 1;
        if ($state->{last_backup}) {
            my $last_backup_time = eval {
                require Time::Piece;
                Time::Piece->strptime($state->{last_backup}, '%Y-%m-%dT%H:%M:%S');
            };
            if (!$@ && $last_backup_time) {
                my $diff_seconds = time() - $last_backup_time->epoch;
                $do_backup = ($diff_seconds >= 3600); # 1 hour in seconds
            }
        }
        
        if ($do_backup) {
            $self->{logger}->info("Erstelle stündliches Backup...");
            my $timestamp = $self->create_backup();
            $state->{last_backup} = strftime('%Y-%m-%dT%H:%M:%S', localtime);
            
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
}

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

main() if !caller;

1;
