#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "3f43fe387c9342ea6253c647caf3a569edad52523d84be0d7abcf458e78f647e", "source_sha256": "1d99e732c8cf55678334e740a059dc0c89a67c6ac733361e0ea1ea7b4e2de14f", "target_language": "perl5"}
# db_maintainer_runner.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway2:db_maintainer_runner.py
# Erzeugt: 2026-12-04 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use File::Spec;
use File::Path qw(make_path);
use File::Copy qw(copy);
use File::Find;
use File::Basename;
use JSON::PP;
use Digest::MD5 qw(md5_hex);
use Time::Piece;
use Time::Seconds;
use POSIX qw(strftime);
use IO::Handle;

# Konstanten
my $WORKSPACE     = "/workspace";
my $DB_DIR        = "$WORKSPACE/db";
my $BACKUP_DIR    = "$DB_DIR/backups";
my $LOG_DIR       = "$WORKSPACE/logs/db-maintainer";
my $IMPORTANT_DIR = "$WORKSPACE/important";

# Verzeichnisse erstellen
make_path($BACKUP_DIR, $LOG_DIR, $IMPORTANT_DIR) unless -d $BACKUP_DIR && -d $LOG_DIR && -d $IMPORTANT_DIR;

sub ensure_dir {
    my $dir = shift;
    make_path($dir) unless -d $dir;
}

package Logger;

sub new {
    my ($class) = @_;
    my $today = strftime("%Y-%m-%d", localtime);
    my $self = {
        log_file => "$LOG_DIR/$today.log",
    };
    return bless $self, $class;
}

sub log {
    my ($self, $level, $message) = @_;
    my $timestamp = strftime("%Y-%m-%d %H:%M:%S", localtime);
    my $line = "[$timestamp] [$level] $message\n";
    print $line;
    
    open(my $fh, '>>', $self->{log_file}) or warn "Konnte Logdatei nicht öffnen: $!";
    if ($fh) {
        print $fh $line;
        close($fh);
    }
}

sub info  { my ($self, $msg) = @_; $self->log('INFO', $msg); }
sub warn  { my ($self, $msg) = @_; $self->log('WARN', $msg); }
sub error { my ($self, $msg) = @_; $self->log('ERROR', $msg); }

package DatabaseMaintainer;

sub new {
    my ($class) = @_;
    my $self = {
        logger        => Logger->new(),
        state_file    => "$DB_DIR/maintainer_state.json",
        retention_days => 3,
    };
    return bless $self, $class;
}

sub load_state {
    my ($self) = @_;
    if (-e $self->{state_file}) {
        open(my $fh, '<', $self->{state_file}) or return $self->_default_state();
        local $/;
        my $json_text = <$fh>;
        close($fh);
        eval { return decode_json($json_text); };
        return $self->_default_state() if $@;
    }
    return $self->_default_state();
}

sub _default_state {
    return {
        last_check       => undef,
        last_backup      => undef,
        last_tree_update => undef,
        file_hashes      => {},
    };
}

sub save_state {
    my ($self, $state) = @_;
    open(my $fh, '>', $self->{state_file}) or die "Konnte State-Datei nicht schreiben: $!";
    print $fh encode_json($state);
    close($fh);
}

sub get_file_hash {
    my ($self, $filepath) = @_;
    return undef unless -f $filepath;
    open(my $fh, '<', $filepath) or return undef;
    local $/;
    my $content = <$fh>;
    close($fh);
    return md5_hex($content);
}

sub run_tree_command {
    my ($self) = @_;
    
    # Versuche zuerst tree
    my $tree_cmd = "tree -a -L 6 $WORKSPACE 2>/dev/null";
    my $output = `$tree_cmd`;
    if ($? == 0) {
        $self->{logger}->info("tree -a -L 6 erfolgreich");
        return $output;
    }

    # Fallback: find
    $self->{logger}->info("tree nicht verfuegbar, verwende find-fallback");
    my $find_cmd = "find $WORKSPACE -maxdepth 6 -not -path '*/node_modules/*' -not -path '*/.git/*' -not -path '*/db/backups/*' 2>/dev/null";
    $output = `$find_cmd`;
    
    if ($? == 0) {
        my @lines;
        my @sorted_lines = sort split(/\n/, $output);
        foreach my $line (@sorted_lines) {
            next if $line =~ /^\s*$/;
            my $rel = $line;
            $rel =~ s/^\Q$WORKSPACE\// /; # Ersetze Pfad durch Leerzeichen für Indentation-Logik
            $rel =~ s/^\s//;
            
            next if !$rel;
            
            my $depth = ($rel =~ tr/\///);
            my $indent = "    " x $depth;
            my @parts = split(/\//, $rel);
            my $name = pop @parts;
            my $prefix = $depth > 0 ? "├── " : "";
            push @lines, "${indent}${prefix}${name}";
        }
        return join("\n", @lines);
    }
    
    $self->{logger}->error("find-fallback fehlgeschlagen");
    return undef;
}

sub update_tree_file {
    my ($self, $tree_output) = @_;
    return unless $tree_output;
    
    my $tree_file = "$IMPORTANT_DIR/openclaw-tree.txt";
    my $now = localtime;
    my $header = "# OpenClaw Workspace Tree\n";
    $header .= "# Generiert: " . $now->datetime . "\n";
    $header .= "# Befehl: tree -a -L 6 $WORKSPACE (find-fallback)\n";
    $header .= "# Diese Datei wird automatisch von db-maintainer aktualisiert\n\n";

    if (open(my $fh, '>', $tree_file)) {
        print $fh $header;
        print $fh $tree_output;
        close($fh);
        $self->{logger}->info("openclaw-tree.txt aktualisiert: $tree_file");
        return 1;
    } else {
        $self->{logger}->error("Fehler beim Schreiben von openclaw-tree.txt: $!");
        return 0;
    }
}

sub scan_documentations {
    my ($self) = @_;
    my @docs;
    
    find(sub {
        my $file = $File::Find::name;
        if (-f $file && !-l $file && $File::Find::name =~ /\.md$/) {
            # Filter
            if ($file !~ /db\/backups/ && $file !~ /node_modules/ && $file !~ /\.openclaw\/sandbox-skills/) {
                my $rel_path = $File::Find::name;
                $rel_path =~ s/^\Q$WORKSPACE\///;
                
                push @docs, {
                    path  => $rel_path,
                    hash  => $self->{get_file_hash}->($file),
                    mtime => (stat($file))[9],
                };
            }
        }
    }, $WORKSPACE);
    
    return \@docs;
}

sub check_for_changes {
    my ($self) = @_;
    my $state = $self->{load_state}->();
    my $current_docs = $self->{scan_documentations}->();
    my @changes;
    my %current_hashes;

    foreach my $doc (@$current_docs) {
        my $path = $doc->{path};
        my $hash = $doc->{hash};
        $current_hashes{$path} = $hash;

        if (!exists $state->{file_hashes}->{$path}) {
            push @changes, "NEW: $path";
        } elsif ($state->{file_hashes}->{$path} ne $hash) {
            push @changes, "CHANGED: $path";
        }
    }

    foreach my $old_path (keys %{$state->{file_hashes}}) {
        if (!exists $current_hashes{$old_path}) {
            push @changes, "DELETED: $old_path";
        }
    }

    return (\@changes, \%current_hashes);
}

sub update_databases {
    my ($self) = @_;
    my $update_script = "$WORKSPACE/scripts/update_docs_db.py";
    
    if (!-e $update_script) {
        $self->{logger}->warn("update_docs_db.py nicht gefunden: $update_script");
        return 0;
    }

    my $cmd = "python3 $update_script 2>&1";
    my $output = `$cmd`;
    if ($? == 0) {
        $self->{logger}->info("docs.db aktualisiert");
        return 1;
    } else {
        $self->{logger}->error("DB-Update fehlgeschlagen: $output");
        return 0;
    }
}

sub update_tree_db_v2 {
    my ($self) = @_;
    my $tree_script = "$WORKSPACE/scripts/tree_indexer_v2.py";
    
    if (!-e $tree_script) {
        $self->{logger}->warn("tree_indexer_v2.py nicht gefunden: $tree_script");
        return 0;
    }

    my $cmd = "python3 $tree_script 2>&1";
    my $output = `$cmd`;
    if ($? == 0) {
        $self->{logger}->info("tree.db v2 aktualisiert");
        return 1;
    } else {
        $self->{logger}->error("Tree-DB v2 fehlgeschlagen: $output");
        return 0;
    }
}

sub create_backup {
    my ($self) = @_;
    my $ts = strftime("%Y-%m-%d_%H-%M", localtime);
    my @dbs = ('docs.db', 'tree.db');
    
    foreach my $db_name (@dbs) {
        my $source = "$DB_DIR/$db_name";
        if (-e $source) {
            my $backup_name = "${ts}_$db_name.bak";
            my $backup_path = "$BACKUP_DIR/$backup_name";
            if (copy($source, $backup_path)) {
                $self->{logger}->info("Backup erstellt: $backup_name");
            }
        }
    }
    return $ts;
}

sub cleanup_old_backups {
    my ($self) = @_;
    my $cutoff = time - (3 * 24 * 60 * 60);
    my $deleted = 0;
    my @dbs = ('docs.db', 'tree.db');

    opendir(my $dh, $BACKUP_DIR) or return;
    while (my $file = readdir($dh)) {
        next unless $file =~ /^(\d{4}-\d{2}-\d{2}_\d{2}-\d{2})\.(docs\.db|tree\.db)\.bak$/;
        my $ts_str = $1;
        my $full_path = "$BACKUP_DIR/$file";
        
        # Parse timestamp YYYY-MM-DD_HH-MM
        eval {
            $ts_str =~ s/-/:/g; # Format für Time::Piece anpassen
            $ts_str =~ s/_/:/;
            my $t = Time::Piece->strptime($ts_str, "%Y:%m:%d:%H:%M");
            if ($t->epoch < $cutoff) {
                unlink $full_path;
                $deleted++;
                $self->{logger}->info("Altes Backup geloescht: $file");
            }
        };
        if ($@) {
            $self->{logger}->warn("Konnte Backup-Datum nicht parsen: $file");
        }
    }
    closedir($dh);

    if ($deleted == 0) {
        $self->{logger}->info("Keine alten Backups zum Loeschen");
    } else {
        $self->{logger}->info("$deleted alte Backups geloescht (< 3 Tage)");
    }
}

sub run_cycle {
    my ($self) = @_;
    $self->{logger}->info("=" x 60);
    $self->{logger}->info("DB MAINTAINER CYCLE START");
    $self->{logger}->info("=" x 60);

    my $state = $self->{load_state}->();

    # 1. Tree
    $self->{logger}->info("Fuehre tree/find aus...");
    my $tree_output = $self->{run_tree_command}->();
    if ($tree_output) {
        $self->{update_tree_file}->($tree_output);
        $state->{last_tree_update} = localtime->datetime;
    }

    # 2. tree.db
    $self->{logger}->info("Aktualisiere tree.db v2...");
    $self->{update_tree_db_v2}->();

    # 3. Changes
    $self->{logger}->info("Pruefe auf Dokumentations-Aenderungen...");
    my ($changes, $current_hashes) = $self->{check_for_changes}->();
    if (@$changes) {
        $self->{logger}->info(scalar(@$changes) . " Aenderungen gefunden:");
        my @subset = @$changes[0..9];
        foreach my $change (@subset) {
            $self->{logger}->info("  - $change");
        }
        if (scalar(@$changes) > 10) {
            $self->{logger}->info("  ... und " . (scalar(@$changes) - 10) . " weitere");
        }
        $self->{logger}->info("Aktualisiere docs.db...");
        if ($self->{update_databases}->()) {
            $state->{last_check} = localtime->datetime;
            $state->{file_hashes} = $current_hashes;
        }
    } else {
        $self->{logger}->info("Keine Dokumentations-Aenderungen gefunden");
    }

    # 4. Backup
    my $do_backup = 1;
    if ($state->{last_backup}) {
        eval {
            my $last_t = Time::Piece->strptime($state->{last_backup}, "%Y-%m-%dT%H:%M:%S");
            my $now_t = localtime;
            $do_backup = ($now_t - $last_t) >= 3600;
        };
    }

    if ($do_backup) {
        $self->{logger}->info("Erstelle stuendliches Backup...");
        $self->{create_backup}->();
        $state->{last_backup} = localtime->datetime;
        $self->{logger}->info("Raeume alte Backups auf (3 Tage Retention)...");
        $self->{cleanup_old_backups}->();
    } else {
        $self->{logger}->info("Backup nicht noetig (letztes < 1h)");
    }

    $self->{save_state}->($state);

    $self->{logger}->info("=" x 60);
    $self->{logger}->info("DB MAINTAINER CYCLE END");
    $self->{logger}->info("=" x 60);
}

package main;

my $maintainer = DatabaseMaintainer->new();
eval {
    $maintainer->run_cycle();
};
if ($@) {
    $maintainer->{logger}->error("CRITICAL ERROR: $@");
    exit 1;
}
