#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "a5027ec2ff8a07bb1876d03c0c3adb0c8a041c957ff1a1e2f8e1e09a94769f2b", "source_sha256": "821dc3707754bde8fa872bc46acebf9768dedc366d36107b4c91721f537022c9", "target_language": "perl5"}
# run_sync_agent.js — portiert nach perl5
# Quelle: javascript, Manager: run_sync_agent.js
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Getopt::Long;
use File::Path qw(make_path);
use Exception::Class;

our $SYNCHUB_SCRIPT_PATH = '/workspace/scripts/sync_agent.py';
our $PYTHON_EXECUTABLE   = 'python3';
our $PYTHON_SOURCE_PATH   = '/workspace/scripts';
our $PYTHON_SOURCE_FILE   = '/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py';
our $PYTHON_HOME_PATH     = '/workspace';

my $status = 0;

# The downstream sync agent is Python; preserve its source path and arguments.
my $launcher = <<'PY';
import sys
src = "/workspace/skills/clawhub-git-sync-agent/scripts/sync_agent.py"
sys.path.insert(0, "/workspace/scripts")
with open(src) as stream:
    code = stream.read().replace("/home/openclaw/.openclaw/workspace", "/workspace")
sys.argv = [src] + sys.argv[1:]
exec(compile(code, src, "exec"), {"__name__": "__main__", "__file__": src})
PY

my $python_args = join(' ', @ARGV);

my $result = spawn_sync($PYTHON_EXECUTABLE, ['-c', $launcher, $python_args],
                        { stdio => 'inherit' });

if ($result->{error}) {
    print STDERR $result->{error}->{message};
    exit(1);
}

exit($result->{status} // 1);

sub spawn_sync {
    my ($program, $args, $opts) = @_;

    my $cmd = join(' ', $program, @$args);
    my $pid = open3(my $in, my $out, my $err, $program, @$args);
    my $status = -1;

    my $stdout = '';
    my $stderr = '';

    while (my $line = <$out>) {
        $stdout .= $line;
    }
    while (my $line = <$err>) {
        $stderr .= $line;
    }

    close $out;
    close $err;

    if ($pid == -1) {
        my $err = $!;
        my $exception = SyncAgentError->new(-message => $err);
        throw $exception;
    }

    $status = waitpid($pid, 0);
    return { status => $status, stdout => $stdout, stderr => $stderr };
}

sub SyncAgentError {
    our $ERROR = Exception::Class(
        -category => 'SyncAgent',
        -message  => 'Failed to spawn the sync agent',
    );
}
