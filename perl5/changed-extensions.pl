#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "e2eca98322daf94ee664c13c523b4abd824789ae9258aa7bdd121bf28e40e172", "source_sha256": "d97d27f12d9366bc18a828ca10d87d4ac159681dec9d4b6606e4827761c6ea72", "target_language": "perl5"}
# changed-extensions.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/changed-extensions.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;
use File::Spec;
use File::Find;
use Cwd qw(abs_path);
use IPC::Run3 qw(run3);

# Emulating module imports and constants
my $repo_root = get_repo_root();
my $BUNDLED_PLUGIN_ROOT_DIR = "extensions"; # Assuming default value as it's not provided

# Helper functions
sub run_git {
    my ($args_ref, $options_ref) = @_;
    $options_ref //= {};

    my @cmd = ('git', @$args_ref);
    my ($stdout, $stderr);
    my $result = run3(\@cmd, \undef, \$stdout, \$stderr);

    if (!$result) {
        die "Git command failed: $stderr\n";
    }

    return $stdout // '';
}

sub normalize_relative {
    my ($input_path) = @_;
    $input_path =~ s/\\/\//g;
    return $input_path;
}

sub has_git_commit {
    my ($ref) = @_;
    return 0 unless defined $ref && $ref !~ /^0+$/;

    eval {
        run_git(['rev-parse', '--verify', "${ref}^{commit}"]);
    };
    return !$@;
}

sub resolve_changed_paths_base {
    my ($params_ref) = @_;
    my $base = $params_ref->{base};
    my $head = $params_ref->{head} // 'HEAD';
    my $fallback_base_ref = $params_ref->{fallbackBaseRef};

    if (has_git_commit($base)) {
        return $base;
    }

    if ($fallback_base_ref) {
        my $remote_base_ref = $fallback_base_ref =~ /^origin\// ? $fallback_base_ref : "origin/$fallback_base_ref";
        if (has_git_commit($remote_base_ref)) {
            my $merge_base = run_git(['merge-base', $remote_base_ref, $head]);
            chomp($merge_base);
            if (has_git_commit($merge_base)) {
                return $merge_base;
            }
        }
    }

    if (!$base) {
        die "A git base revision is required to list changed extensions.";
    }

    die "Git base revision is unavailable locally: $base";
}

sub list_changed_paths {
    my ($base, $head) = @_;
    $head //= 'HEAD';

    if (!$base) {
        die "A git base revision is required to list changed extensions.";
    }

    my $output = run_git(['diff', '--name-only', $base, $head]);
    my @lines = split(/\n/, $output);
    @lines = map { s/^\s+|\s+$//gr } @lines; # trim each line
    @lines = grep { length($_) > 0 } @lines; # filter out empty lines
    return @lines;
}

sub has_extension_package {
    my ($extension_id) = @_;
    my $package_json_path = File::Spec->catfile($repo_root, $BUNDLED_PLUGIN_ROOT_DIR, $extension_id, 'package.json');
    return -f $package_json_path;
}

sub list_available_extension_ids {
    my $extensions_dir = File::Spec->catdir($repo_root, $BUNDLED_PLUGIN_ROOT_DIR);
    return () unless -d $extensions_dir;

    opendir(my $dh, $extensions_dir) or die "Cannot open directory '$extensions_dir': $!";
    my @entries = readdir($dh);
    closedir($dh);

    my @dirs = grep { -d File::Spec->catdir($extensions_dir, $_) && $_ ne '.' && $_ ne '..' } @entries;
    my @valid_extensions = grep { has_extension_package($_) } @dirs;
    
    # Sort alphabetically like JavaScript's toSorted()
    @valid_extensions = sort { $a cmp $b } @valid_extensions;
    
    return @valid_extensions;
}

sub detect_changed_extension_ids {
    my (@changed_paths) = @_;
    my %extension_ids;

    for my $raw_path (@changed_paths) {
        my $relative_path = normalize_relative($raw_path);
        next unless $relative_path;

        # Match bundled plugin paths (assuming prefix is 'extensions/')
        if ($relative_path =~ m{^extensions/([^/]+)(?:/|$)}) {
            my $extension_id = $1;
            if (has_extension_package($extension_id)) {
                $extension_ids{$extension_id} = 1;
            }
            next;
        }

        # Match src paths for paired core extensions
        if ($relative_path =~ m{^src/([^/]+)(?:/|$)}) {
            my $core_match = $1;
            if (has_extension_package($core_match)) {
                $extension_ids{$core_match} = 1;
            }
        }
    }

    # Return sorted array like JavaScript's toSorted()
    return sort { $a cmp $b } keys %extension_ids;
}

sub list_changed_extension_ids {
    my ($params_ref) = @_;
    $params_ref //= {};
    my $head = $params_ref->{head} // 'HEAD';
    my $unavailable_base_behavior = $params_ref->{unavailableBaseBehavior} // 'error';

    eval {
        my $base = resolve_changed_paths_base($params_ref);
        my @changed_paths = list_changed_paths($base, $head);
        return detect_changed_extension_ids(@changed_paths);
    };

    if ($@) {
        if ($unavailable_base_behavior eq 'all') {
            return list_available_extension_ids();
        }
        if ($unavailable_base_behavior eq 'empty') {
            return ();
        }
        die $@;
    }
}

# Helper to determine repository root
sub get_repo_root {
    my $script_path = abs_path(__FILE__);
    my @parts = File::Spec->splitdir($script_path);
    
    # Remove script filename and two parent directories to reach repo root
    pop @parts;          # remove script name
    pop @parts;          # go up one level
    pop @parts;          # go up another level
    
    return File::Spec->catdir(@parts);
}

# Exported functions would be called directly in Perl context
# Example usage:
# my @ids = list_changed_extension_ids({ base => 'abc123' });

1; # Module return true
