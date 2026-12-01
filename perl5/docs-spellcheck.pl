#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "1f83ff3ed14dcfa98a76c16b7c2b2f4f915cfca6ab92f05ad7478d9440722d73", "source_sha256": "d563770ee41496760efbfdbb5c3e2c054ecf84de1c5e8eb2fc7cd2ad260b16ce", "target_language": "perl5"}
# docs-spellcheck.sh — portiert nach perl5
# Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/docs-spellcheck.sh
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Which qw(which);
use IPC::Run3 qw(run3);

my $mode = $ARGV[0] // '';
my @write_flag = ();
if ($mode eq '--write') {
    @write_flag = ('-w');
}

my @args = (
    'README.md',
    'docs',
    '--skip=*.png,*.jpg,*.jpeg,*.gif,*.svg',
    '-D',
    '-',
    '-D',
    'scripts/codespell-dictionary.txt',
    '-I',
    'scripts/codespell-ignore.txt',
    @write_flag
);

if (which('codespell')) {
    system('codespell', @args) == 0 or die "codespell failed: $?";
    exit 0;
}

if (which('python3')) {
    my @pip_args1 = ('python3', '-m', 'pip', 'install', '--user', '--disable-pip-version-check', '--break-system-packages', 'codespell');
    my @pip_args2 = ('python3', '-m', 'pip', 'install', '--user', '--disable-pip-version-check', 'codespell');
    
    # Try installing with --break-system-packages first
    my $result = system(@pip_args1);
    if ($result != 0) {
        # If that fails, try without --break-system-packages
        $result = system(@pip_args2);
        if ($result != 0) {
            die "Failed to install codespell via pip";
        }
    }

    # Get user bin directory using Python
    my $python_code = <<'PYTHON';
import site
print(f"{site.USER_BASE}/bin")
PYTHON

    my $stdout;
    my $stderr;
    run3(['python3', '-'], \$python_code, \$stdout, \$stderr);
    
    if ($stderr) {
        die "Python error: $stderr";
    }
    
    chomp $stdout;
    my $user_bin = $stdout;
    
    my $codespell_path = "$user_bin/codespell";
    if (-x $codespell_path) {
        system($codespell_path, @args) == 0 or die "codespell failed: $?";
        exit 0;
    }
}

die "codespell unavailable: install codespell or python3\n";
