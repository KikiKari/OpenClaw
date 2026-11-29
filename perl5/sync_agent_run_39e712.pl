#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "efa9a2163ef3ab697d8bfa1c6874332235a7f67619af521fe35ba27ed60a14d1", "source_sha256": "39e712425a2c8c6fe6bad486ac97ef9c9d7f8a52e1abc18d11018d93ddc9d170", "target_language": "perl5"}
# sync_agent_run.py — portiert nach perl5
# Quelle: python, workspace@local:scripts/sync_agent_run.py
# auch in: workspace@local:scripts/sync_agent.py
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use JSON qw(decode_json encode_json);
use File::Path qw(make_path);
use File::Spec;
use File::Copy qw(copy);
use File::Basename;
use Cwd qw(chdir);
use Digest::SHA qw(sha256_hex);
use POSIX qw(strftime);

# Konfiguration
my $CLAWHUB_DIR = "/workspace/skills";
my $GIT_DIR = "/workspace/git/skills";
my $STATE_FILE = "/workspace/db/sync_state.json";
my $BACKUP_ROOT = "/workspace/backups/sync_agent";

# Lade externe Funktionen
require '/workspace/scripts/sync_clawhub_git.pl';

sub load_state {
    my $state = {};
    if (-f $STATE_FILE) {
        open(my $fh, '<', $STATE_FILE) or die "Cannot read state file: $!";
        local $/;
        my $json_text = <$fh>;
        close($fh);
        eval {
            $state = decode_json($json_text);
        };
        if ($@) {
            warn "Invalid JSON in state file: $@";
            $state = {};
        }
    }
    $state->{sync_history} //= [];
    $state->{pending} //= [];
    return $state;
}

sub save_state {
    my ($state) = @_;
    my $dir = dirname($STATE_FILE);
    make_path($dir) unless -d $dir;
    open(my $fh, '>', $STATE_FILE) or die "Cannot write state file: $!";
    print $fh encode_json($state);
    close($fh);
}

sub get_all_skills {
    my (%clawhub_skills, %git_skills);
    
    opendir(my $dh, $CLAWHUB_DIR) or die "Cannot open clawhub dir: $!";
    while (readdir($dh)) {
        next if /^\.\.?$/;
        my $path = "$CLAWHUB_DIR/$_";
        if (-d $path && !/^[._]/ && -f "$path/SKILL.md") {
            $clawhub_skills{$_} = 1;
        }
    }
    closedir($dh);
    
    opendir($dh, $GIT_DIR) or die "Cannot open git dir: $!";
    while (readdir($dh)) {
        next if /^\.\.?$/;
        my $path = "$GIT_DIR/$_";
        if (-d $path && !/^[._]/ && -f "$path/SKILL.md") {
            $git_skills{$_} = 1;
        }
    }
    closedir($dh);
    
    my @all_skills = keys %{{map { $_ => 1 } (keys(%clawhub_skills), keys(%git_skills))}};
    return @all_skills;
}

sub init_git_repo {
    my ($skill_path, $skill_name) = @_;
    if (!-d "$skill_path/.git") {
        chdir($skill_path) or die "Cannot change to $skill_path: $!";
        system("git", "init") == 0 or warn "git init failed";
        system("git", "add", ".") == 0 or warn "git add failed";
        system("git", "commit", "-m", "Initial commit: $skill_name skill") == 0 or warn "git commit failed";
        &log("Git initialized for $skill_name");
    }
}

sub backup_skill_dir {
    my ($skill_path, $skill_name) = @_;
    return unless -d $skill_path;
    my $timestamp = strftime("%Y%m%d%H%M%S", localtime);
    my $backup_dir = "$BACKUP_ROOT/$timestamp";
    make_path($backup_dir) unless -d $backup_dir;
    my $archive_name = "${skill_name}_${timestamp}.tar.gz";
    my $archive_path = "$backup_dir/$archive_name";
    system("tar", "-czf", $archive_path, "-C", $skill_path, ".") == 0 
        or warn "Failed to create backup for $skill_name";
    &log("Backup created for $skill_name at $archive_path");
}

sub get_file_hash {
    my ($file_path) = @_;
    return '' unless -f $file_path;
    open(my $fh, '<', $file_path) or return '';
    binmode($fh);
    my $digest = sha256_hex(do { local $/; <$fh> });
    close($fh);
    return $digest;
}

sub get_hashes {
    my ($skill_dir) = @_;
    my %hashes;
    find(\&wanted, $skill_dir);
    sub wanted {
        my $file = $_;
        return if $File::Find::dir =~ /\.git/;
        my $relative_path = substr($File::Find::name, length($skill_dir) + 1);
        $hashes{$relative_path} = get_file_hash($File::Find::name) if -f $file;
    }
    return \%hashes;
}

sub sync_skill_bidirectional {
    my ($skill_name, $dry_run) = @_;
    my $clawhub_path = "$CLAWHUB_DIR/$skill_name";
    my $git_path = "$GIT_DIR/$skill_name";
    
    # Fall 1: Nur in ClawHub → zu Git
    if (-d $clawhub_path && !-d $git_path) {
        &log("NEW in ClawHub: $skill_name → syncing to Git");
        backup_skill_dir($clawhub_path, "${skill_name}_clawhub") unless $dry_run;
        if (&sync_to_git($skill_name, $dry_run)) {
            init_git_repo($git_path, $skill_name) unless $dry_run;
            return "synced_to_git";
        }
    }
    # Fall 2: Nur in Git → zu ClawHub
    elsif (-d $git_path && !-d $clawhub_path) {
        &log("NEW in Git: $skill_name → syncing to ClawHub");
        backup_skill_dir($git_path, "${skill_name}_git") unless $dry_run;
        if (&sync_to_clawhub($skill_name, $dry_run)) {
            return "synced_to_clawhub";
        }
    }
    # Fall 3: In beiden vorhanden → Vergleiche Timestamps
    elsif (-d $clawhub_path && -d $git_path) {
        # Validierung
        if (!&validate_skill($clawhub_path)) {
            &log("Validation failed for ClawHub skill: $skill_name", "ERROR");
            return "error";
        }
        if (!&validate_skill($git_path)) {
            &log("Validation failed for Git skill: $skill_name", "ERROR");
            return "error";
        }
        
        # Hash-Vergleich
        my $clawhub_hashes = get_hashes($clawhub_path);
        my $git_hashes = get_hashes($git_path);
        
        my $diff = 0;
        for my $key (keys %$clawhub_hashes, keys %$git_hashes) {
            if (!exists $clawhub_hashes->{$key} || !exists $git_hashes->{$key} ||
                $clawhub_hashes->{$key} ne $git_hashes->{$key}) {
                $diff = 1;
                last;
            }
        }
        
        if ($diff) {
            &log("Content difference detected for: $skill_name");
            
            my @clawhub_stat = stat($clawhub_path);
            my @git_stat = stat($git_path);
            my $direction = (@clawhub_stat && @git_stat && $clawhub_stat[9] >= $git_stat[9]) ? "to-git" : "to-clawhub";
            &log("UPDATE: $skill_name → syncing $direction");
            
            backup_skill_dir($clawhub_path, "${skill_name}_clawhub") unless $dry_run;
            backup_skill_dir($git_path, "${skill_name}_git") unless $dry_run;
            
            my $sync_func = $direction eq "to-git" ? \&sync_to_git : \&sync_to_clawhub;
            if ($sync_func->($skill_name, $dry_run)) {
                if (!$dry_run && $direction eq "to-git") {
                    chdir($git_path) or warn "Cannot change to $git_path: $!";
                    system("git", "add", ".") == 0 or warn "git add failed";
                    my $commit_msg = "Sync from ClawHub content diff: " . strftime("%Y-%m-%d %H:%M", localtime);
                    system("git", "commit", "-m", $commit_msg) == 0 or warn "git commit failed";
                }
                return $direction eq "to-git" ? "updated_git" : "updated_clawhub";
            } else {
                &log("Failed to sync $skill_name to Git after content diff", "ERROR");
                return "error";
            }
        } else {
            &log("Content is identical for: $skill_name");
            return "no_change";
        }
    }
    return "no_change";
}

sub main {
    my $dry_run = grep { $_ eq '--dry-run' } @ARGV;
    
    &log("=== ClawHub ↔ Git Sync Agent gestartet ===");
    
    my $state = load_state();
    my @all_skills = get_all_skills();
    &log("Gefundene Skills: " . scalar(@all_skills));
    
    my %results = (
        synced_to_git => [],
        synced_to_clawhub => [],
        updated_git => [],
        updated_clawhub => [],
        no_change => [],
        errors => []
    );
    
    for my $skill (sort @all_skills) {
        eval {
            my $result = sync_skill_bidirectional($skill, $dry_run);
            push @{$results{$result}}, $skill;
        };
        if ($@) {
            &log("ERROR syncing $skill: $@", "ERROR");
            push @{$results{errors}}, $skill;
        }
    }
    
    # Zusammenfassung
    &log("\n=== SYNC ZUSAMMENFASSUNG ===");
    &log("Neu in Git: " . scalar(@{$results{synced_to_git}}) . " - " . join(", ", @{$results{synced_to_git}}));
    &log("Neu in ClawHub: " . scalar(@{$results{synced_to_clawhub}}) . " - " . join(", ", @{$results{synced_to_clawhub}}));
    &log("Git aktualisiert: " . scalar(@{$results{updated_git}}) . " - " . join(", ", @{$results{updated_git}}));
    &log("ClawHub aktualisiert: " . scalar(@{$results{updated_clawhub}}) . " - " . join(", ", @{$results{updated_clawhub}}));
    &log("Keine Änderung: " . scalar(@{$results{no_change}}));
    &log("Fehler: " . scalar(@{$results{errors}}) . " - " . join(", ", @{$results{errors}}));
    
    # Speichern des Zustands
    if (!$dry_run) {
        push @{$state->{sync_history}}, {
            timestamp => strftime("%Y-%m-%dT%H:%M:%S", localtime),
            results => \%results
        };
        # Nur letzte 100 Einträge behalten
        splice(@{$state->{sync_history}}, 0, @{$state->{sync_history}} - 100) if @{$state->{sync_history}} > 100;
        save_state($state);
    }
    
    &log("=== Sync Agent beendet ===\n");
}

main() unless caller;
