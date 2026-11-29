#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "1773a333e95861f6ef132f96b2702f0cfe50dc8a796d16458b108d66aca59d45", "source_sha256": "5425378c778f4ef6ac0e8404ecffe774c2d3aea6bad539b4fd772554e566f469", "target_language": "perl5"}
# run-tsgo.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/run-tsgo.mjs
# Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(abs_path getcwd);
use File::Basename qw(dirname);
use File::Path qw(make_path);
use File::Spec::Functions qw(catfile);
use IPC::Run3 qw(run3);

# Simulate importing functions from local-heavy-check-runtime.mjs
# These would need to be implemented or properly imported in Perl
# For now we'll assume they exist as Perl subroutines

sub applyLocalTsgoPolicy {
    my ($args, $env) = @_;
    # Placeholder implementation - adjust according to actual logic
    return (
        args => $args,
        env  => $env
    );
}

sub acquireLocalHeavyCheckLockSync {
    my ($params) = @_;
    # Placeholder implementation - adjust according to actual logic
    return sub {}; # Return a no-op subroutine as lock release
}

# Apply policy to arguments and environment
my @finalArgs = @{$ARGV[0] // []};
my %env = %ENV;

my $policyResult = applyLocalTsgoPolicy(\@finalArgs, \%env);
@finalArgs = @{$policyResult->{args}};
%env = %{$policyResult->{env}};

# Determine tsgo path
my $tsgoPath = catfile('node_modules', '.bin', 'tsgo');
$tsgoPath = abs_path($tsgoPath) if -e $tsgoPath;

# Read --tsBuildInfoFile flag value
my $tsBuildInfoFile = readFlagValue(\@finalArgs, '--tsBuildInfoFile');
if (defined $tsBuildInfoFile) {
    my $dir = dirname(abs_path($tsBuildInfoFile));
    make_path($dir, { verbose => 0 }) unless -d $dir;
}

# Acquire lock
my $releaseLock = acquireLocalHeavyCheckLockSync({
    cwd      => getcwd(),
    env      => \%env,
    toolName => 'tsgo',
});

# Execute tsgo command
eval {
    my @cmd = ($tsgoPath, @finalArgs);
    
    # On Windows, use shell
    my $shell = ($^O eq 'MSWin32') ? 1 : 0;
    
    run3(\@cmd, \%env, \*STDIN, \*STDOUT, \*STDERR, { shell => $shell });
    
    if ($?) {
        exit($? >> 8);
    }
};

if ($@) {
    die $@;
}

# Release lock
$releaseLock->();

sub readFlagValue {
    my ($args_ref, $name) = @_;
    my @args = @$args_ref;
    
    for my $index (0 .. $#args) {
        my $arg = $args[$index];
        if ($arg eq $name) {
            return $args[$index + 1] if exists $args[$index + 1];
        }
        if ($arg =~ /^\Q$name\E=(.*)/) {
            return $1;
        }
    }
    return undef;
}
