#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "ffff436e5c11d1cd0ead3c80f352f54af95831e51bcbb091d037e5be94df3e0f", "source_sha256": "e86a7b42e9bd3c3d2f9321883c9d29b0e6b2774e4eb99056dd5093ca64b5b5c8", "target_language": "perl6"}
# sync_bulk.py — portiert nach perl6
# Quelle: python, Manager: sync_bulk.py
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use v6;

my $CLAWHUB_DIR = "/home/openclaw/.openclaw/workspace/skills".IO;
my $GIT_DIR = "/home/openclaw/.openclaw/workspace/git/skills".IO;

my $PYTHON_BRIDGE = q:to/PYTHON/;
import sys
sys.path.append('/home/openclaw/.openclaw/workspace/scripts')
from sync_clawhub_git import sync_to_git, sync_to_clawhub, log, validate_skill

operation = sys.argv[1]
if operation == 'log':
    log(sys.argv[2], sys.argv[3])
    result = True
elif operation == 'validate':
    result = validate_skill(sys.argv[2])
elif operation == 'sync_to_git':
    result = sync_to_git(sys.argv[2], sys.argv[3] == 'True')
elif operation == 'sync_to_clawhub':
    result = sync_to_clawhub(sys.argv[2], sys.argv[3] == 'True')
else:
    raise ValueError('Unknown operation: ' + operation)

print('__SYNC_RESULT__' + str(bool(result)))
PYTHON

sub call-python-helper(Str $operation, *@parameters) {
    my $proc = run(
        'python3',
        '-c',
        $PYTHON_BRIDGE,
        $operation,
        |@parameters,
        :out,
        :err
    );

    my $stdout = $proc.out.slurp;
    my $stderr = $proc.err.slurp;
    my $exitcode = $proc.exitcode;

    die "Python helper failed: {$stderr.trim}" if $exitcode != 0;

    my @lines = $stdout.lines;
    my $result-line = @lines.first(*.starts-with('__SYNC_RESULT__'), :end);
    die "Python helper returned no result" unless $result-line.defined;

    for @lines -> $line {
        say $line unless $line.starts-with('__SYNC_RESULT__');
    }

    $result-line.substr('__SYNC_RESULT__'.chars) eq 'True'
}

sub log(Str $message, Str $level = 'INFO') {
    call-python-helper('log', $message, $level);
}

sub validate-skill(IO::Path $path --> Bool) {
    call-python-helper('validate', $path.Str);
}

sub sync-to-git(Str $skill, Bool $dry-run --> Bool) {
    call-python-helper('sync_to_git', $skill, $dry-run ?? 'True' !! 'False');
}

sub sync-to-clawhub(Str $skill, Bool $dry-run --> Bool) {
    call-python-helper('sync_to_clawhub', $skill, $dry-run ?? 'True' !! 'False');
}

sub skill-files(IO::Path $path, Bool :$exclude-git = False --> Array) {
    my @files;

    sub walk(IO::Path $directory) {
        for $directory.dir -> $entry {
            if $entry.d {
                walk($entry) unless $exclude-git && $entry.Str.contains('.git');
            }
            elsif $entry.f && !($exclude-git && $entry.Str.contains('.git')) {
                @files.push($entry);
            }
        }
    }

    walk($path);
    @files
}

sub newest-mtime(IO::Path $path, Bool :$exclude-git = False --> Numeric) {
    my @files = skill-files($path, :$exclude-git);
    die "max() arg is an empty sequence" unless @files;
    @files.map({ .modified.to-posix }).max
}

sub sync-all-skills(Bool $dry-run = True) {
    my %all-skills;

    if $CLAWHUB_DIR.e {
        for $CLAWHUB_DIR.dir -> $entry {
            %all-skills{$entry.basename} = True
                if $entry.d && !$entry.basename.starts-with('.');
        }
    }

    if $GIT_DIR.e {
        for $GIT_DIR.dir -> $entry {
            %all-skills{$entry.basename} = True
                if $entry.d && !$entry.basename.starts-with('.');
        }
    }

    log("Bulk Sync: {%all-skills.elems} Skills gefunden");

    my %results =
        synced  => [],
        skipped => [],
        failed  => [];

    for %all-skills.keys.sort -> $skill {
        my $clawhub-path = "$CLAWHUB_DIR/$skill".IO;
        my $git-path = "$GIT_DIR/$skill".IO;

        my $error;
        {
            CATCH {
                default {
                    $error = $_;
                }
            }

            if $clawhub-path.e && !$git-path.e {
                if validate-skill($clawhub-path) {
                    log("Syncing $skill to Git...");
                    if sync-to-git($skill, $dry-run) {
                        %results<synced>.push("$skill → Git");
                    }
                    else {
                        %results<failed>.push($skill);
                    }
                }
                else {
                    %results<skipped>.push("$skill (validation failed)");
                }
            }
            elsif $git-path.e && !$clawhub-path.e {
                if validate-skill($git-path) {
                    log("Syncing $skill to ClawHub...");
                    if sync-to-clawhub($skill, $dry-run) {
                        %results<synced>.push("$skill → ClawHub");
                    }
                    else {
                        %results<failed>.push($skill);
                    }
                }
                else {
                    %results<skipped>.push("$skill (validation failed)");
                }
            }
            elsif $clawhub-path.e && $git-path.e {
                my $clawhub-mtime = newest-mtime($clawhub-path);
                my $git-mtime = newest-mtime($git-path, :exclude-git);

                if abs($clawhub-mtime - $git-mtime) > 60 {
                    if $clawhub-mtime > $git-mtime {
                        log("Updating $skill in Git...");
                        if sync-to-git($skill, $dry-run) {
                            %results<synced>.push("$skill → Git (update)");
                        }
                        else {
                            %results<failed>.push($skill);
                        }
                    }
                    else {
                        log("Updating $skill in ClawHub...");
                        if sync-to-clawhub($skill, $dry-run) {
                            %results<synced>.push("$skill → ClawHub (update)");
                        }
                        else {
                            %results<failed>.push($skill);
                        }
                    }
                }
                else {
                    %results<skipped>.push("$skill (already synced)");
                }
            }
        }

        if $error.defined {
            log("Error processing $skill: $error", "ERROR");
            %results<failed>.push($skill);
        }
    }

    say "\n" ~ "=" x 60;
    say "Bulk Sync { $dry-run ?? 'DRY-RUN' !! 'EXECUTED' } - Zusammenfassung";
    say "=" x 60;
    say "✅ Synchronisiert: {%results<synced>.elems}";
    say "   - $_" for %results<synced>[];

    say "\n⏭️  Übersprungen: {%results<skipped>.elems}";
    if %results<skipped>.elems <= 10 {
        say "   - $_" for %results<skipped>[];
    }
    else {
        say "   - {%results<skipped>.elems} Skills (bereits synchron oder Validierung fehlgeschlagen)";
    }

    say "\n❌ Fehlgeschlagen: {%results<failed>.elems}";
    say "   - $_" for %results<failed>[];
    say "=" x 60;
}

sub MAIN(*@args) {
    my $dry-run = False;
    my $requested = False;

    for @args -> $arg {
        given $arg {
            when '--dry-run' {
                $dry-run = True;
                $requested = True;
            }
            when '--execute' {
                $requested = True;
            }
            when any('-h', '--help') {
                say 'usage: sync_bulk.raku [-h] [--dry-run] [--execute]';
                say '';
                say 'Bulk Sync für alle Skills';
                say '';
                say 'options:';
                say '  -h, --help   show this help message and exit';
                say '  --dry-run    Nur Änderungen anzeigen';
                say '  --execute    Sync ausführen';
                return;
            }
            default {
                note "usage: sync_bulk.raku [-h] [--dry-run] [--execute]";
                note "sync_bulk.raku: error: unrecognized arguments: $arg";
                exit 2;
            }
        }
    }

    unless $requested {
        say "Bitte --dry-run oder --execute angeben";
        exit 1;
    }

    sync-all-skills($dry-run);
}
