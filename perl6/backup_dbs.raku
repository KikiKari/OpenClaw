#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "144cc380d7aadd5e67d918cdfce9c9c6abd61879f37799c032b2777e9dadbdf1", "source_sha256": "2650544865ea01173e95c95ab46c2656bb0aba4302c38b2eee3c272f18ba937d", "target_language": "perl6"}
# backup_dbs.py — portiert nach perl6
# Quelle: python, OpenClaw@gateway2:tmp/backup_dbs.py
# Erzeugt: 2026-12-02 durch ABSTRACTIONS_MANAGER.py

use v6;

=begin pod
Backup docs.db and tree.db with timestamp into /workspace/db/backups
=end pod

my $workspace = %*ENV<OPENCLAW_WORKSPACE> // '/workspace';
my $backup-dir = "$workspace/db/backups";

# Ensure backup_dir exists
mkdir $backup-dir unless $backup-dir.IO.d;

my $timestamp = DateTime.now.format('%Y-%m-%d_%H-%M');

for <docs.db tree.db> -> $db-name {
    my $src = "$workspace/$db-name";
    if $src.IO.f {
        my $dest = "$backup-dir/{$timestamp}_{$db-name}.bak";
        $src.IO.copy($dest);
        say "Backup created: $dest";
    }
    else {
        say "Source db not found: $src";
    }
}
