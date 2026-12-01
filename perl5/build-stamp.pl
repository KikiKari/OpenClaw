#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "fba9139d289fe20bbafd86d719697a344a17ce070f86abd0a1196d6c585f18d3", "source_sha256": "8537e4253cc6ca148bc7b8cee5f458bfd0843576263cad8e98ca2c46fa47f2f1", "target_language": "perl5"}
# build-stamp.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/build-stamp.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(getcwd);
use File::Path qw(make_path);
use File::Spec;
use JSON;

sub resolve_git_head {
    my ($params) = @_;
    $params //= {};
    my $cwd = $params->{cwd} // getcwd();
    
    eval {
        my @cmd = ('git', 'rev-parse', 'HEAD');
        my $output = `cd "$cwd" && git rev-parse HEAD 2>/dev/null`;
        my $exit_code = $? >> 8;
        
        if ($exit_code == 0) {
            chomp($output);
            return $output if length($output) > 0;
        }
    };
    
    return undef;
}

sub write_build_stamp {
    my ($params) = @_;
    $params //= {};
    my $cwd = $params->{cwd} // getcwd();
    my $now_sub = $params->{now} // sub { time() };
    
    my @dist_root_parts = ($cwd, 'dist');
    my $dist_root = File::Spec->catdir(@dist_root_parts);
    my @build_stamp_parts = ($dist_root, '.buildstamp');
    my $build_stamp_path = File::Spec->catfile(@build_stamp_parts);
    
    my $head = resolve_git_head({
        cwd => $cwd
    });
    
    make_path($dist_root) or die "Failed to create directory $dist_root: $!" unless -d $dist_root;
    
    my $built_at = $now_sub->();
    my $data = {
        builtAt => $built_at,
        head => $head
    };
    
    open(my $fh, '>', $build_stamp_path) or die "Cannot open file '$build_stamp_path': $!";
    print $fh encode_json($data) . "\n";
    close($fh);
    
    return $build_stamp_path;
}

# Prüfen, ob das Skript direkt ausgeführt wird
if (!caller) {
    eval {
        write_build_stamp();
    };
    if ($@) {
        warn $@;
        exit 1;
    }
}

1;
