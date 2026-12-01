#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "837c3c7af716ffa11d39452d6cdd9b7138dbeffe9926061f07e388ac55b9e03b", "source_sha256": "8780fd3b730020944ddee0cfabb1d6dde324ba0be8de46b91510150d0b3f4e96", "target_language": "perl6"}
# sync_git_to_clawhub.py — portiert nach perl6
# Quelle: python, OpenClaw@gateway2:scripts/sync_git_to_clawhub.py
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use v6;

# Sync die 4 Git-Repos zu ClawHub

# Add workspace/scripts to @*INC (like sys.path.append)
@*INC.push: '/home/openclaw/.openclaw/workspace/scripts';

# Import sync_to_clawhub and log from sync_clawhub_git
require sync_clawhub_git;

# Die 4 Git-Repos die zu ClawHub müssen
my @git-repos = <
    abstractions-utils
    sub-agents-utils
    multi-nodes-utils
    Abstraktionen
>;

# Check if in git/
my $git-path = "/home/openclaw/.openclaw/workspace/git";
for @git-repos -> $repo {
    my $repo-path = "$git-path/$repo";
    if $repo-path.IO.e {
        sync_clawhub_git::log("Syncing $repo from Git to ClawHub...");
        # Skip - ist kein Skill
        next if $repo eq 'Abstraktionen';
        sync_clawhub_git::sync_to_clawhub($repo, :!dry-run);
        sync_clawhub_git::log("✅ $repo synced to ClawHub");
    }
}
