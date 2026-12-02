#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "706b803c05182e55421d66e07ad2de90521f39c92780260732fa3e1fdd99756a", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "perl5"}
# backup_dbs.py — portiert nach perl5
# Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Copy qw(copy);
use File::Path qw(make_path);
use File::Spec;
use POSIX qw(strftime);

# Backup docs.db and tree.db with timestamp into /workspace/db/backups
my $workspace = $ENV{'OPENCLAW_WORKSPACE'} // '/workspace';
my $backup_dir = File::Spec->catdir($workspace, 'db', 'backups');

# Ensure backup_dir exists
make_path($backup_dir) unless -d $backup_dir;

my $timestamp = strftime('%Y-%m-%d_%H-%M', localtime);
foreach my $db_name (qw(docs.db tree.db)) {
    my $src = File::Spec->catfile($workspace, $db_name);
    if (-f $src) {
        my $dest = File::Spec->catfile($backup_dir, "${timestamp}_${db_name}.bak");
        copy($src, $dest) or die "Copy failed: $!";
        print "Backup created: $dest\n";
    } else {
        print "Source db not found: $src\n";
    }
}
