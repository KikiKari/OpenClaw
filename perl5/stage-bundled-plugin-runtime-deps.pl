#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "9f0912e5a73a1bb9c5287c54d25a6985b09a35a69da0d2f923707d2dba33ee79", "source_sha256": "481f90055fd746cf4af45da5765d09d2a9289bac2b7aa0b2fecc8558803339d5", "target_language": "perl5"}
# stage-bundled-plugin-runtime-deps.mjs — portiert nach perl5
# Quelle: javascript, Manager: stage-bundled-plugin-runtime-deps.mjs
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

use Cwd qw(abs_path getcwd);
use Digest::SHA qw(sha256_hex);
use Errno qw(EXDEV);
use File::Basename qw(basename dirname);
use File::Find ();
use File::Path qw(make_path remove_tree);
use File::Spec;
use File::Temp qw(tempdir tempfile);
use JSON::PP ();
use POSIX qw(strftime);

sub read_json {
    my ($file_path) = @_;
    open my $fh, '<:encoding(UTF-8)', $file_path
        or die "Cannot read $file_path: $!";
    local $/;
    my $content = <$fh>;
    close $fh or die "Cannot close $file_path: $!";
    return JSON::PP->new->decode($content);
}

sub write_json {
    my ($file_path, $value) = @_;
    open my $fh, '>:encoding(UTF-8)', $file_path
        or die "Cannot write $file_path: $!";
    print {$fh} JSON::PP->new->pretty->canonical->encode($value), "\n"
        or die "Cannot write $file_path: $!";
    close $fh or die "Cannot close $file_path: $!";
}

sub remove_path_if_exists {
    my ($target_path) = @_;
    return unless defined $target_path && (-e $target_path || -l $target_path);
    if (-d $target_path && !-l $target_path) {
        remove_tree($target_path, { error => \my $errors });
        die "Cannot remove $target_path" if @$errors;
    } else {
        unlink $target_path or die "Cannot remove $target_path: $!";
    }
}

sub make_temp_dir {
    my ($parent_dir, $prefix) = @_;
    return tempdir($prefix . 'XXXXXXXX', DIR => $parent_dir, CLEANUP => 0);
}

sub sanitize_temp_prefix_segment {
    my ($value) = @_;
    $value =~ s/[^A-Za-z0-9._-]+/-/g;
    $value =~ s/-+/-/g;
    return length($value) ? $value : 'plugin';
}

sub copy_path {
    my ($source, $target, $seen) = @_;
    my @stat = lstat($source);
    die "Cannot stat $source: $!" unless @stat;

    if (-l _) {
        my $resolved = abs_path($source);
        die "Cannot resolve symlink $source" unless defined $resolved;
        die "Symlink cycle while copying $source" if $seen->{$resolved};
        local $seen->{$resolved} = 1;
        return copy_path($resolved, $target, $seen);
    }

    if (-d _) {
        make_path($target) unless -d $target;
        opendir my $dh, $source or die "Cannot open directory $source: $!";
        while (my $name = readdir $dh) {
            next if $name eq '.' || $name eq '..';
            copy_path(
                File::Spec->catfile($source, $name),
                File::Spec->catfile($target, $name),
                $seen,
            );
        }
        closedir $dh or die "Cannot close directory $source: $!";
        return;
    }

    make_path(dirname($target)) unless -d dirname($target);
    open my $in, '<', $source or die "Cannot open $source: $!";
    open my $out, '>', $target or die "Cannot write $target: $!";
    binmode $in;
    binmode $out;
    while (1) {
        my $read = read($in, my $buffer, 64 * 1024);
        die "Cannot read $source: $!" unless defined $read;
        last if $read == 0;
        print {$out} $buffer or die "Cannot write $target: $!";
    }
    close $in or die "Cannot close $source: $!";
    close $out or die "Cannot close $target: $!";
}

sub replace_dir {
    my ($target_path, $source_path) = @_;
    remove_path_if_exists($target_path);
    if (rename($source_path, $target_path)) {
        return;
    }
    my $error = 0 + $!;
    die "Cannot rename $source_path to $target_path: $!" if $error != EXDEV;
    copy_path($source_path, $target_path, {});
    remove_path_if_exists($source_path);
}

sub dependency_node_modules_path {
    my ($node_modules_dir, $dep_name) = @_;
    my @parts = split m{/}, $dep_name;
    return File::Spec->catfile($node_modules_dir, @parts);
}

sub read_installed_dependency_version {
    my ($node_modules_dir, $dep_name) = @_;
    my $package_json_path = File::Spec->catfile(
        dependency_node_modules_path($node_modules_dir, $dep_name),
        'package.json',
    );
    return undef unless -f $package_json_path;
    my $version = read_json($package_json_path)->{version};
    return ref($version) ? undef : $version;
}

sub parse_semver {
    my ($version) = @_;
    return unless defined $version && !ref($version);
    return unless $version =~ /^v?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/;
    my ($major, $minor, $patch, $pre) = ($1, $2, $3, $4);
    my @pre = defined($pre) ? split(/\./, $pre) : ();
    return {
        major => 0 + $major,
        minor => 0 + $minor,
        patch => 0 + $patch,
        pre   => \@pre,
    };
}

sub compare_semver {
    my ($a, $b) = @_;
    for my $field (qw(major minor patch)) {
        return $a->{$field} <=> $b->{$field} if $a->{$field} != $b->{$field};
    }

    my $ap = $a->{pre};
    my $bp = $b->{pre};
    return 0 if !@$ap && !@$bp;
    return 1 if !@$ap;
    return -1 if !@$bp;

    my $count = @$ap < @$bp ? @$ap : @$bp;
    for my $i (0 .. $count - 1) {
        my ($av, $bv) = ($ap->[$i], $bp->[$i]);
        next if $av eq $bv;
        my ($an, $bn) = ($av =~ /^\d+$/ ? 1 : 0, $bv =~ /^\d+$/ ? 1 : 0);
        return ($av <=> $bv) if $an && $bn;
        return -1 if $an && !$bn;
        return 1 if !$an && $bn;
        return $av cmp $bv;
    }
    return @$ap <=> @$bp;
}

sub parse_partial_version {
    my ($text) = @_;
    return unless defined $text && $text =~ /^v?([0-9]+|[xX*])(?:\.([0-9]+|[xX*]))?(?:\.([0-9]+|[xX*]))?(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$/;
    my @raw = ($1, $2, $3);
    my @values;
    my $wild = 0;
    for my $i (0 .. 2) {
        if (!defined($raw[$i]) || $raw[$i] =~ /^[xX*]$/) {
            $wild = 1;
            push @values, 0;
        } else {
            return if $wild;
            push @values, 0 + $raw[$i];
        }
    }
    return {
        major => $values[0],
        minor => $values[1],
        patch => $values[2],
        pre   => defined($4) ? [split(/\./, $4)] : [],
        count => $wild ? (defined($raw[2]) && $raw[2] =~ /^[xX*]$/ ? 2
                       : defined($raw[1]) && $raw[1] =~ /^[xX*]$/ ? 1
                       : defined($raw[0]) && $raw[0] =~ /^[xX*]$/ ? 0
                       : defined($raw[2]) ? 3
                       : defined($raw[1]) ? 2 : 1) : 3,
    };
}

sub increment_version {
    my ($version, $part) = @_;
    my %next = %$version;
    $next{pre} = [];
    if ($part eq 'major') {
        $next{major}++;
        $next{minor} = 0;
        $next{patch} = 0;
    } elsif ($part eq 'minor') {
        $next{minor}++;
        $next{patch} = 0;
    } else {
        $next{patch}++;
    }
    return \%next;
}

sub semver_satisfies {
    my ($version_text, $range) = @_;
    my $version = parse_semver($version_text);
    return 0 unless $version;
    return 0 unless defined $range && !ref($range);

    for my $alternative (split(/\s*\|\|\s*/, $range)) {
        my $candidate = $alternative;
        $candidate =~ s/^\s+|\s+$//g;
        next if $candidate eq '';

        my @comparators;
        my $valid = 1;
        if ($candidate =~ /^(.+?)\s+-\s+(.+)$/) {
            my ($low, $high) = (parse_partial_version($1), parse_partial_version($2));
            if (!$low || !$high) {
                $valid = 0;
            } else {
                push @comparators, ['>=', $low];
                if ($high->{count} < 3) {
                    my $upper = $high->{count} == 0
                        ? increment_version($high, 'major')
                        : $high->{count} == 1
                            ? increment_version($high, 'major')
                            : increment_version($high, 'minor');
                    push @comparators, ['<', $upper];
                } else {
                    push @comparators, ['<=', $high];
                }
            }
        } else {
            my @tokens = grep { length } split(/\s+|(?=[<>~=^])/, $candidate);
            for my $token (@tokens) {
                $token =~ s/^\s+|\s+$//g;
                next unless length $token;
                my ($op, $value) = ('', $token);
                if ($token =~ /^(>=|<=|>|<|=|~|\^)?(.*)$/) {
                    $op = defined($1) ? $1 : '';
                    $value = $2;
                }
                my $partial = parse_partial_version($value);
                if (!$partial) {
                    $valid = 0;
                    last;
                }

                if ($op eq '^' || $op eq '~') {
                    push @comparators, ['>=', $partial];
                    my $upper;
                    if ($op eq '~') {
                        $upper = $partial->{count} <= 1
                            ? increment_version($partial, 'major')
                            : increment_version($partial, 'minor');
                    } elsif ($partial->{major} > 0) {
                        $upper = increment_version($partial, 'major');
                    } elsif ($partial->{count} == 1) {
                        $upper = increment_version($partial, 'major');
                    } elsif ($partial->{minor} > 0) {
                        $upper = increment_version($partial, 'minor');
                    } elsif ($partial->{count} == 2) {
                        $upper = increment_version($partial, 'minor');
                    } else {
                        $upper = increment_version($partial, 'patch');
                    }
                    push @comparators, ['<', $upper];
                    next;
                }

                if ($partial->{count} < 3) {
                    if ($op eq '' || $op eq '=') {
                        push @comparators, ['>=', $partial];
                        my $upper = $partial->{count} <= 1
                            ? increment_version($partial, 'major')
                            : increment_version($partial, 'minor');
                        push @comparators, ['<', $upper];
                    } elsif ($op eq '>=' || $op eq '>') {
                        my $lower = $op eq '>'
                            ? ($partial->{count} <= 1
                                ? increment_version($partial, 'major')
                                : increment_version($partial, 'minor'))
                            : $partial;
                        push @comparators, ['>=', $lower];
                    } elsif ($op eq '<') {
                        push @comparators, ['<', $partial];
                    } elsif ($op eq '<=') {
                        my $upper = $partial->{count} <= 1
                            ? increment_version($partial, 'major')
                            : increment_version($partial, 'minor');
                        push @comparators, ['<', $upper];
                    } else {
                        $valid = 0;
                        last;
                    }
                } else {
                    push @comparators, [$op eq '=' ? '' : $op, $partial];
                }
            }
        }

        next unless $valid;
        my $matches = 1;
        for my $comparator (@comparators) {
            my ($op, $target) = @$comparator;
            my $cmp = compare_semver($version, $target);
            if (($op eq '>'  && $cmp <= 0)
                || ($op eq '>=' && $cmp < 0)
                || ($op eq '<'  && $cmp >= 0)
                || ($op eq '<=' && $cmp > 0)
                || ($op eq ''   && $cmp != 0)) {
                $matches = 0;
                last;
            }
        }
        next unless $matches;

        if (@{$version->{pre}}) {
            my $allows_prerelease = 0;
            for my $comparator (@comparators) {
                my $target = $comparator->[1];
                if (@{$target->{pre}}
                    && $target->{major} == $version->{major}
                    && $target->{minor} == $version->{minor}
                    && $target->{patch} == $version->{patch}) {
                    $allows_prerelease = 1;
                    last;
                }
            }
            next unless $allows_prerelease;
        }
        return 1;
    }
    return 0;
}

my %staged_runtime_dep_prune_rules = (
    '@larksuiteoapi/node-sdk' => ['types'],
);
my $runtime_deps_staging_version = 2;

sub collect_installed_runtime_closure {
    my ($root_node_modules_dir, $dependency_specs) = @_;
    my %package_cache;
    my %closure;
    my @queue = map { [$_, $dependency_specs->{$_}] } keys %$dependency_specs;

    while (@queue) {
        my ($dep_name, $spec) = @{shift @queue};
        my $installed_version = read_installed_dependency_version($root_node_modules_dir, $dep_name);
        return undef
            if !defined($installed_version)
            || !semver_satisfies($installed_version, $spec);
        next if $closure{$dep_name};

        my $package_json_path = File::Spec->catfile(
            dependency_node_modules_path($root_node_modules_dir, $dep_name),
            'package.json',
        );
        my $package_json = $package_cache{$dep_name} //= read_json($package_json_path);
        $closure{$dep_name} = 1;

        for my $field (qw(dependencies optionalDependencies)) {
            my $children = $package_json->{$field};
            next unless ref($children) eq 'HASH';
            push @queue, map { [$_, $children->{$_}] } keys %$children;
        }
    }

    return [keys %closure];
}

sub prune_staged_installed_dependency_cargo {
    my ($node_modules_dir, $dep_name) = @_;
    my $prune_paths = $staged_runtime_dep_prune_rules{$dep_name};
    return unless $prune_paths;
    my $dep_root = dependency_node_modules_path($node_modules_dir, $dep_name);
    remove_path_if_exists(File::Spec->catfile($dep_root, $_)) for @$prune_paths;
}

sub prune_staged_runtime_dependency_cargo {
    my ($node_modules_dir) = @_;
    prune_staged_installed_dependency_cargo($node_modules_dir, $_)
        for keys %staged_runtime_dep_prune_rules;
}

sub list_bundled_plugin_runtime_dirs {
    my ($repo_root) = @_;
    my $extensions_root = File::Spec->catdir($repo_root, 'dist', 'extensions');
    return [] unless -d $extensions_root;

    opendir my $dh, $extensions_root or die "Cannot open $extensions_root: $!";
    my @plugins;
    while (my $name = readdir $dh) {
        next if $name eq '.' || $name eq '..';
        my $plugin_dir = File::Spec->catdir($extensions_root, $name);
        my @stat = lstat($plugin_dir);
        next unless @stat && -d _ && !-l _;
        push @plugins, $plugin_dir
            if -f File::Spec->catfile($plugin_dir, 'package.json');
    }
    closedir $dh or die "Cannot close $extensions_root: $!";
    return \@plugins;
}

sub has_runtime_deps {
    my ($package_json) = @_;
    for my $field (qw(dependencies optionalDependencies)) {
        my $deps = $package_json->{$field};
        return 1 if ref($deps) eq 'HASH' && keys %$deps;
    }
    return 0;
}

sub should_stage_runtime_deps {
    my ($package_json) = @_;
    my $bundle = ref($package_json->{openclaw}) eq 'HASH'
        ? $package_json->{openclaw}{bundle}
        : undef;
    return ref($bundle) eq 'HASH'
        && JSON::PP::is_bool($bundle->{stageRuntimeDependencies})
        && $bundle->{stageRuntimeDependencies};
}

sub sanitize_bundled_manifest_for_runtime_install {
    my ($plugin_dir) = @_;
    my $manifest_path = File::Spec->catfile($plugin_dir, 'package.json');
    my $package_json = read_json($manifest_path);
    my $changed = 0;

    for my $field (qw(peerDependencies peerDependenciesMeta devDependencies)) {
        if (exists $package_json->{$field}) {
            delete $package_json->{$field};
            $changed = 1;
        }
    }

    write_json($manifest_path, $package_json) if $changed;
    return $package_json;
}

sub resolve_runtime_deps_stamp_path {
    my ($plugin_dir) = @_;
    return File::Spec->catfile($plugin_dir, '.openclaw-runtime-deps-stamp.json');
}

sub create_runtime_deps_fingerprint {
    my ($package_json) = @_;
    my $rules = [
        map { [$_, $staged_runtime_dep_prune_rules{$_}] }
            sort keys %staged_runtime_dep_prune_rules
    ];
    my $value = {
        packageJson => $package_json,
        pruneRules  => $rules,
        version     => $runtime_deps_staging_version,
    };
    my $encoded = JSON::PP->new->canonical->encode($value);
    return sha256_hex($encoded);
}

sub read_runtime_deps_stamp {
    my ($stamp_path) = @_;
    return undef unless -e $stamp_path;
    my $stamp;
    eval { $stamp = read_json($stamp_path); 1 } or return undef;
    return $stamp;
}

sub stage_installed_root_runtime_deps {
    my ($params) = @_;
    my ($fingerprint, $package_json, $plugin_dir, $repo_root) =
        @{$params}{qw(fingerprint packageJson pluginDir repoRoot)};

    my %dependency_specs;
    for my $field (qw(dependencies optionalDependencies)) {
        my $deps = $package_json->{$field};
        @dependency_specs{keys %$deps} = values %$deps if ref($deps) eq 'HASH';
    }

    my $root_node_modules_dir = File::Spec->catdir($repo_root, 'node_modules');
    return 0 unless keys(%dependency_specs) && -d $root_node_modules_dir;

    my $dependency_names = collect_installed_runtime_closure(
        $root_node_modules_dir,
        \%dependency_specs,
    );
    return 0 unless defined $dependency_names;

    my $node_modules_dir = File::Spec->catdir($plugin_dir, 'node_modules');
    my $stamp_path = resolve_runtime_deps_stamp_path($plugin_dir);
    my $temp_root = make_temp_dir(
        File::Spec->tmpdir,
        'openclaw-runtime-deps-' . sanitize_temp_prefix_segment(basename($plugin_dir)) . '-',
    );
    my $staged_node_modules_dir = File::Spec->catdir($temp_root, 'node_modules');

    eval {
        for my $dep_name (@$dependency_names) {
            my $source_path = dependency_node_modules_path($root_node_modules_dir, $dep_name);
            my $target_path = dependency_node_modules_path($staged_node_modules_dir, $dep_name);
            make_path(dirname($target_path));
            copy_path($source_path, $target_path, {});
        }
        prune_staged_runtime_dependency_cargo($staged_node_modules_dir);
        replace_dir($node_modules_dir, $staged_node_modules_dir);
        write_json($stamp_path, {
            fingerprint => $fingerprint,
            generatedAt => strftime('%Y-%m-%dT%H:%M:%S.000Z', gmtime()),
        });
        1;
    } or do {
        my $error = $@ || 'Unknown error';
        remove_path_if_exists($temp_root);
        die $error;
    };

    remove_path_if_exists($temp_root);
    return 1;
}

sub run_npm_install {
    my ($temp_install_dir) = @_;
    my ($stdout_fh, $stdout_path) = tempfile();
    my ($stderr_fh, $stderr_path) = tempfile();
    close $stdout_fh;
    close $stderr_fh;

    my @args = (
        'install',
        '--omit=dev',
        '--silent',
        '--ignore-scripts',
        '--legacy-peer-deps',
        '--package-lock=false',
    );
    my $command = $ENV{NPM_COMMAND} || 'npm';
    my $pid = fork();
    die "Cannot fork to run npm: $!" unless defined $pid;

    if ($pid == 0) {
        open STDOUT, '>', $stdout_path or exit 127;
        open STDERR, '>', $stderr_path or exit 127;
        chdir $temp_install_dir or exit 127;
        exec {$command} $command, @args;
        exit 127;
    }

    waitpid($pid, 0);
    my $status = $?;
    my $stdout = '';
    my $stderr = '';
    if (open my $out, '<:encoding(UTF-8)', $stdout_path) {
        local $/;
        $stdout = <$out> // '';
        close $out;
    }
    if (open my $err, '<:encoding(UTF-8)', $stderr_path) {
        local $/;
        $stderr = <$err> // '';
        close $err;
    }
    unlink $stdout_path;
    unlink $stderr_path;

    return {
        status => ($status == -1 ? 127 : $status >> 8),
        stdout => $stdout,
        stderr => $stderr,
    };
}

sub install_plugin_runtime_deps {
    my ($params) = @_;
    my ($fingerprint, $package_json, $plugin_dir, $plugin_id, $repo_root) =
        @{$params}{qw(fingerprint packageJson pluginDir pluginId repoRoot)};

    if (defined($repo_root)
        && stage_installed_root_runtime_deps({
            fingerprint => $fingerprint,
            packageJson => $package_json,
            pluginDir  => $plugin_dir,
            repoRoot   => $repo_root,
        })) {
        return;
    }

    my $node_modules_dir = File::Spec->catdir($plugin_dir, 'node_modules');
    my $stamp_path = resolve_runtime_deps_stamp_path($plugin_dir);
    my $temp_install_dir = make_temp_dir(
        File::Spec->tmpdir,
        'openclaw-runtime-deps-' . sanitize_temp_prefix_segment($plugin_id) . '-',
    );

    eval {
        write_json(File::Spec->catfile($temp_install_dir, 'package.json'), $package_json);
        my $result = run_npm_install($temp_install_dir);
        if ($result->{status} != 0) {
            my $output = join "\n", grep { length } ($result->{stderr}, $result->{stdout});
            $output =~ s/^\s+|\s+$//g;
            die "failed to stage bundled runtime deps for $plugin_id: "
                . ($output || 'npm install failed');
        }

        my $staged_node_modules_dir = File::Spec->catdir($temp_install_dir, 'node_modules');
        die "failed to stage bundled runtime deps for $plugin_id: "
            . 'npm install produced no node_modules directory'
            unless -d $staged_node_modules_dir;

        prune_staged_runtime_dependency_cargo($staged_node_modules_dir);
        replace_dir($node_modules_dir, $staged_node_modules_dir);
        write_json($stamp_path, {
            fingerprint => $fingerprint,
            generatedAt => strftime('%Y-%m-%dT%H:%M:%S.000Z', gmtime()),
        });
        1;
    } or do {
        my $error = $@ || 'Unknown error';
        remove_path_if_exists($temp_install_dir);
        die $error;
    };

    remove_path_if_exists($temp_install_dir);
}

sub install_plugin_runtime_deps_with_retries {
    my ($params) = @_;
    my $attempts = defined($params->{attempts}) ? $params->{attempts} : 3;
    my $install = $params->{install};
    my $last_error;

    for my $attempt (1 .. $attempts) {
        eval {
            my %install_params = (%{$params->{installParams}}, attempt => $attempt);
            $install->(\%install_params);
            1;
        } and return;

        $last_error = $@;
        last if $attempt == $attempts;
    }
    die $last_error;
}

sub stage_bundled_plugin_runtime_deps {
    my ($params) = @_;
    $params ||= {};
    my $repo_root = defined($params->{cwd}) ? $params->{cwd}
                  : defined($params->{repoRoot}) ? $params->{repoRoot}
                  : getcwd();
    my $install_impl = $params->{installPluginRuntimeDepsImpl}
        || \&install_plugin_runtime_deps;
    my $install_attempts = defined($params->{installAttempts})
        ? $params->{installAttempts} : 3;

    for my $plugin_dir (@{list_bundled_plugin_runtime_dirs($repo_root)}) {
        my $plugin_id = basename($plugin_dir);
        my $package_json = sanitize_bundled_manifest_for_runtime_install($plugin_dir);
        my $node_modules_dir = File::Spec->catdir($plugin_dir, 'node_modules');
        my $stamp_path = resolve_runtime_deps_stamp_path($plugin_dir);

        if (!has_runtime_deps($package_json) || !should_stage_runtime_deps($package_json)) {
            remove_path_if_exists($node_modules_dir);
            remove_path_if_exists($stamp_path);
            next;
        }

        my $fingerprint = create_runtime_deps_fingerprint($package_json);
        my $stamp = read_runtime_deps_stamp($stamp_path);
        next if -d $node_modules_dir
            && ref($stamp) eq 'HASH'
            && defined($stamp->{fingerprint})
            && $stamp->{fingerprint} eq $fingerprint;

        install_plugin_runtime_deps_with_retries({
            attempts => $install_attempts,
            install => $install_impl,
            installParams => {
                fingerprint => $fingerprint,
                packageJson => $package_json,
                pluginDir   => $plugin_dir,
                pluginId    => $plugin_id,
                repoRoot    => $repo_root,
            },
        });
    }
}

stage_bundled_plugin_runtime_deps()
    unless caller;
