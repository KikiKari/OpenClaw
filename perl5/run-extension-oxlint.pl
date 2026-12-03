#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "631c27f0b8061f4288410b48a9dc9d0ba06266a2053065bf1fef6d334f6a405a", "source_sha256": "12dffdae6f3576ff268694787ca9415cbb1e307cb0b7cb39a0784412c35e1318", "target_language": "perl5"}
# run-extension-oxlint.mjs — portiert nach perl5
# Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/run-extension-oxlint.mjs
# Erzeugt: 2026-12-03 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use Cwd qw(abs_path getcwd);
use File::Find;
use File::Spec;
use File::Temp qw(tempdir);
use JSON;
use IPC::Run3;

# Simulating the functionality of acquireLocalHeavyCheckLockSync and applyLocalOxlintPolicy
# These are placeholders as their actual implementation isn't provided

sub acquire_local_heavy_check_lock_sync {
    my ($params) = @_;
    # Placeholder for lock acquisition logic
    return sub {}; # Return a no-op release function
}

sub apply_local_oxlint_policy {
    my ($args, $env) = @_;
    # Placeholder for policy application logic
    return { args => $args, env => $env };
}

sub run_extension_oxlint {
    my ($params) = @_;
    my $repo_root = getcwd();
    my $oxlint_path = File::Spec->catfile('node_modules', '.bin', 'oxlint');
    my $release_lock = acquire_local_heavy_check_lock_sync({
        cwd => $repo_root,
        env => \%ENV,
        tool_name => $params->{toolName},
        lock_name => $params->{lockName},
    });
    
    my $temp_dir = tempdir($params->{tempDirPrefix} . "XXXXXX", TMPDIR => 1, CLEANUP => 1);
    my $temp_config_path = File::Spec->catfile($temp_dir, 'oxlint.json');
    my $exit_code = 0;

    eval {
        prepare_extension_package_boundary_artifacts($repo_root);

        my @extension_files = map { collect_typescript_files(File::Spec->catdir($repo_root, $_)) } @{$params->{roots}};
        @extension_files = map @$_, @extension_files; # Flatten array

        if (@extension_files == 0) {
            print STDERR $params->{emptyMessage} . "\n";
            exit 1;
        }

        write_temp_oxlint_config($repo_root, $temp_config_path);

        my @base_args = ('-c', $temp_config_path, @ARGV[2..$#ARGV], @extension_files);
        my $policy_result = apply_local_oxlint_policy(\@base_args, \%ENV);
        my @final_args = @{$policy_result->{args}};
        my %env_vars = %{$policy_result->{env}};

        my $cmd = [$oxlint_path, @final_args];
        run3($cmd, \%env_vars, \undef, \*STDOUT, \*STDERR);

        if ($?) {
            $exit_code = $? >> 8;
        } else {
            $exit_code = 0;
        }
    };

    if ($@) {
        warn "Error occurred: $@\n";
        $exit_code = 1;
    }

    &$release_lock();
    exit $exit_code;
}

sub prepare_extension_package_boundary_artifacts {
    my ($repo_root) = @_;
    my $release_lock = acquire_local_heavy_check_lock_sync({
        cwd => $repo_root,
        env => \%ENV,
        tool_name => "extension-package-boundary-artifacts",
        lock_name => "extension-package-boundary-artifacts",
    });
    
    my $exit_code = 0;
    eval {
        my $script_path = File::Spec->catfile($repo_root, 'scripts', 'prepare-extension-package-boundary-artifacts.mjs');
        my $cmd = [$^X, $script_path];
        run3($cmd, \%ENV, \undef, \*STDOUT, \*STDERR);

        if ($?) {
            $exit_code = $? >> 8;
        } else {
            $exit_code = 0;
        }
    };

    if ($@) {
        warn "Error occurred: $@\n";
        $exit_code = 1;
    }

    &$release_lock();

    if ($exit_code != 0) {
        exit $exit_code;
    }
}

sub write_temp_oxlint_config {
    my ($repo_root, $config_path) = @_;
    my $config_file = File::Spec->catfile($repo_root, '.oxlintrc.json');
    open my $fh, '<', $config_file or die "Cannot read $config_file: $!";
    my $json_text = do { local $/; <$fh> };
    close $fh;

    my $config = decode_json($json_text);
    delete $config->{'$schema'};

    if (exists $config->{ignorePatterns} && ref($config->{ignorePatterns}) eq 'ARRAY') {
        for my $pattern (@{$config->{ignorePatterns}}) {
            if (is_top_level_extensions_ignore_pattern($pattern)) {
                die "Refusing to run extension oxlint with .oxlintrc.json ignore pattern \"$pattern\". Remove the top-level extensions ignore so root and focused lint agree.";
            }
        }
    }

    open my $out_fh, '>', $config_path or die "Cannot write to $config_path: $!";
    print $out_fh encode_json($config) . "\n";
    close $out_fh;
}

sub is_top_level_extensions_ignore_pattern {
    my ($pattern) = @_;
    $pattern =~ s/^\.?\///g;
    $pattern =~ s/\\/\//g;
    return ($pattern eq 'extensions' || $pattern eq 'extensions/' || $pattern eq 'extensions/**');
}

sub collect_typescript_files {
    my ($directory_path) = @_;
    my @files;
    find(sub {
        return unless -f $_;
        return unless /\.tsx?$/;
        my $relative_path = File::Spec->abs2rel($File::Find::name, getcwd());
        $relative_path =~ s/\\/\//g;
        push @files, $relative_path;
    }, $directory_path);
    return @files;
}

# Example usage (uncomment and adjust according to your needs)
# run_extension_oxlint({
#     toolName => 'oxlint',
#     lockName => 'oxlint-lock',
#     tempDirPrefix => 'oxlint-temp-',
#     roots => ['src'],
#     emptyMessage => 'No TypeScript files found'
# });
