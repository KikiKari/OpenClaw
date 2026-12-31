#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "32b28fee863f05af8b9317f23dbcbbf1771eec225a1bf0416403c9265f5cb106", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "perl5"}
# git_source_inventory.py — portiert nach perl5
# Quelle: python, Manager: git_source_inventory.py
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use bytes;

package GitSourceInventory;

use Exporter 'import';
use File::Basename qw(basename dirname);
use File::Spec;
use File::Path qw(make_path);
use File::Temp qw(tempfile);
use Fcntl qw(O_CREAT O_EXCL O_WRONLY);
use Digest::SHA qw(sha256_hex);
use Time::HiRes qw(time sleep);
use POSIX qw(_exit);

our @EXPORT_OK = qw(write_private snapshot prepare_git_sources);

sub _get {
    my ($object, $key) = @_;
    return $object->{$key};
}

sub _path_suffix {
    my ($path) = @_;
    my $name = basename($path);
    return '' if $name eq '' || $name !~ /\./ || $name =~ /^\.[^.]+$/;
    $name =~ /\.([^.]*)\z/;
    return defined($1) ? ".$1" : '';
}

sub _path_stem {
    my ($path) = @_;
    my $name = basename($path);
    my $suffix = _path_suffix($path);
    return $suffix eq '' ? $name : substr($name, 0, length($name) - length($suffix));
}

sub _run_command {
    my ($args, $input, $timeout) = @_;
    $input = '' unless defined $input;

    my ($in_fh, $in_path) = tempfile();
    binmode $in_fh;
    print {$in_fh} $input or die "failed to write command input: $!";
    close $in_fh or die "failed to close command input: $!";

    my ($out_fh, $out_path) = tempfile();
    close $out_fh or die "failed to close command output: $!";
    my ($err_fh, $err_path) = tempfile();
    close $err_fh or die "failed to close command error output: $!";

    my $pid = fork();
    die "failed to fork command: $!" unless defined $pid;

    if ($pid == 0) {
        open STDIN, '<', $in_path or _exit(126);
        open STDOUT, '>', $out_path or _exit(126);
        open STDERR, '>', $err_path or _exit(126);
        exec { $args->[0] } @$args;
        _exit(127);
    }

    my $started = time();
    my $status;
    while (1) {
        my $result = waitpid($pid, 1);
        if ($result == $pid) {
            $status = $?;
            last;
        }
        if (time() - $started > $timeout) {
            kill 'TERM', $pid;
            sleep 0.2;
            kill 'KILL', $pid;
            waitpid($pid, 0);
            die "command timed out";
        }
        sleep 0.05;
    }

    open my $read_out, '<', $out_path or die "failed to read command output: $!";
    binmode $read_out;
    local $/;
    my $stdout = <$read_out>;
    close $read_out;
    $stdout = '' unless defined $stdout;

    open my $read_err, '<', $err_path or die "failed to read command error output: $!";
    binmode $read_err;
    my $stderr = <$read_err>;
    close $read_err;
    $stderr = '' unless defined $stderr;

    return ($stdout, $stderr, $status);
}

sub _git {
    my ($mirror, $input, @args) = @_;
    my ($stdout, $stderr, $status) =
        _run_command(['git', '-C', "$mirror", @args], $input, 1800);
    if ($status != 0) {
        die "git command failed: $stderr";
    }
    return $stdout;
}

sub write_private {
    my ($path, $data) = @_;
    sysopen my $file, $path, O_CREAT | O_EXCL | O_WRONLY, 0600
        or die "cannot create $path: $!";
    binmode $file;
    my $offset = 0;
    while ($offset < length($data)) {
        my $written = syswrite($file, $data, length($data) - $offset, $offset);
        die "cannot write $path: $!" unless defined($written) && $written > 0;
        $offset += $written;
    }
    close $file or die "cannot close $path: $!";
}

sub snapshot {
    my ($manager, $run_id, $run_attempt, $workflow_sha) = @_;

    my %repositories;
    for my $source (@{ _get($manager, 'QUELLEN') }) {
        my $name = "$source->{repo}";
        my $mirror = File::Spec->catfile(_get($manager, 'QUELLEN_DIR'), "$name.git");

        my $refs = _git($mirror, undef, 'for-each-ref',
            '--format=%(refname:strip=2)%00%(objectname)', 'refs/heads');
        my @selected;
        for my $line (split /\n/, $refs) {
            next unless length $line;
            my ($branch_bytes, $commit) = split /\0/, $line, 2;
            next unless defined $commit;
            my $branch = $branch_bytes;
            my $allowed = $source->{branches};
            if ($allowed eq 'alle' || grep { $_ eq $branch } @$allowed) {
                push @selected, [$branch, $commit];
            }
        }

        my %branches;
        for my $entry (@selected) {
            my ($branch, $commit) = @$entry;
            my $tree = _git($mirror, undef, 'ls-tree', '-r', '-z',
                '--full-tree', $commit);
            my @paths;
            for my $record (split /\0/, $tree) {
                next unless length $record;
                my ($meta, $path) = split /\t/, $record, 2;
                next unless defined $path;
                my @fields = split / /, $meta;
                next unless @fields >= 2 && $fields[1] eq 'blob';
                next if basename($path) eq 'test-skill-contract.py';
                my $suffix = lc _path_suffix($path);
                my $languages = _get($manager, 'QUELLSPRACHEN');
                push @paths, $path if exists $languages->{$suffix};
            }
            $branches{$branch} = { commit => $commit, paths => \@paths };
        }

        my $allowed = $source->{branches};
        if (!keys(%branches)
            || ($allowed ne 'alle'
                && (keys(%branches) != @$allowed
                    || grep { !exists $branches{$_} } @$allowed))) {
            die "incomplete source branches";
        }
        $repositories{$name} = \%branches;
    }

    return {
        version       => 1,
        run_id        => $run_id,
        run_attempt   => $run_attempt,
        workflow_sha  => $workflow_sha,
        repositories  => \%repositories,
    };
}

sub prepare_git_sources {
    my ($manager, $directory, $state, $priority, $count,
        $run_id, $run_attempt, $workflow_sha) = @_;

    my $sources_dir = _get($manager, 'QUELLEN_DIR');
    make_path($sources_dir) unless -d $sources_dir;

    for my $source (@{ _get($manager, 'QUELLEN') }) {
        my $repo = "$source->{repo}";
        my $mirror = File::Spec->catfile($sources_dir, "$repo.git");
        my $result;
        if (-e $mirror) {
            $result = $manager->_git('remote', 'update', '--prune',
                verzeichnis => $mirror);
        } else {
            my $url = 'https://github.com/' . _get($manager, 'GITHUB_BENUTZER')
                . "/$repo.git";
            $result = $manager->_git('clone', '--mirror', '--filter=blob:none',
                $url, $mirror);
        }

        my $returncode = ref($result) eq 'HASH'
            ? $result->{returncode}
            : $result->returncode;
        die "$repo: Quellspiegel nicht verfuegbar"
            unless defined($returncode) && $returncode == 0;
    }

    my $index = snapshot($manager, $run_id, $run_attempt, $workflow_sha);
    my @sources;

    my @branches;
    my $repositories = $index->{repositories};
    for my $repo (sort keys %$repositories) {
        my $details = $repositories->{$repo};
        for my $branch (sort keys %$details) {
            push @branches, [$repo, $branch, $details->{$branch}{commit}];
        }
    }

    for my $branch_info (@branches) {
        my ($repo, $branch, $commit) = @$branch_info;
        my $mirror = File::Spec->catfile($sources_dir, "$repo.git");
        my $tree = _git($mirror, undef, 'ls-tree', '-r', '-z',
            '--full-tree', $commit);

        for my $record (split /\0/, $tree) {
            next unless length $record;
            my ($metadata, $raw_path) = split /\t/, $record, 2;
            next unless defined $raw_path;
            my ($mode, $kind, $oid) = split / /, $metadata, 3;
            next unless defined($oid) && $kind eq 'blob';
            next unless $mode eq '100644' || $mode eq '100755';

            my $path = $raw_path;
            $path =~ s/\\\\/\//g;
            my $suffix = lc _path_suffix($path);
            my $languages = _get($manager, 'QUELLSPRACHEN');
            my $language = $languages->{$suffix};
            next if basename($path) eq 'test-skill-contract.py';
            next unless defined $language;

            my $excluded = 0;
            for my $pattern (@{ _get($manager, 'AUSSCHLUSS') }) {
                if (index("/$path", $pattern) >= 0) {
                    $excluded = 1;
                    last;
                }
            }
            next if $excluded;

            die "invalid Git blob identity" unless $oid =~ /\A[0-9a-f]{40}\z/;
            push @sources, [$repo, $branch, $commit, $path, $language, $oid];
        }
    }

    my %grouped;
    for my $source (@sources) {
        my ($repo, $branch, $commit, $path, $language, $oid) = @$source;
        my $item = $grouped{$oid};
        if (!$item) {
            $item = {
                blob        => $oid,
                repo        => $repo,
                commit      => $commit,
                path        => $path,
                sprache     => $language,
                herkunft    => [],
                prioritaet  => $manager->_prioritaet($path, $language),
            };
            $grouped{$oid} = $item;
        }
        push @{ $item->{herkunft} }, "$repo\@$branch:$path";
    }

    my %rank = (high => 0, medium => 1, low => 2);
    my @candidates = grep {
        $priority eq 'alle' || $_->{prioritaet} eq $priority
    } values %grouped;
    @candidates = sort {
        ($rank{$a->{prioritaet}} // 0) <=> ($rank{$b->{prioritaet}} // 0)
            || basename($a->{path}) cmp basename($b->{path})
    } @candidates;

    my $cursor = $state->{auswahl_blob_cursor}
        ? $state->{auswahl_blob_cursor}{$priority}
        : undef;
    if ($cursor) {
        my $position;
        for my $i (0 .. $#candidates) {
            if ($candidates[$i]{blob} eq $cursor) {
                $position = $i;
                last;
            }
        }
        if (defined $position) {
            @candidates = (@candidates[$position + 1 .. $#candidates],
                           @candidates[0 .. $position]);
        }
    }

    my $limit = $count;
    $limit = 0 if !defined($limit) || $limit < 0;
    my @selected = $limit >= @candidates
        ? @candidates
        : @candidates[0 .. $limit - 1];

    my %by_repo;
    for my $item (@selected) {
        push @{ $by_repo{$item->{repo}} }, $item;
    }

    my %loaded;
    for my $repo (sort keys %by_repo) {
        my $mirror = File::Spec->catfile($sources_dir, "$repo.git");
        my $items = $by_repo{$repo};
        my $requested = join '', map { $_->{blob} . "\n" } @$items;
        my $checks = _git($mirror, $requested, 'cat-file',
            '--batch-check=%(objectname) %(objecttype) %(objectsize)');
        my @checks = split /\n/, $checks, -1;
        pop @checks if @checks && $checks[-1] eq '';
        die "incomplete Git blob metadata" unless @checks == @$items;

        my @eligible;
        for my $i (0 .. $#$items) {
            my @fields = split /\s+/, $checks[$i];
            my $item = $items->[$i];
            die "invalid Git blob metadata"
                unless @fields == 3
                    && $fields[0] eq $item->{blob}
                    && $fields[1] eq 'blob';
            push @eligible, [$item, 0 + $fields[2]]
                if $fields[2] <= _get($manager, 'MAX_BYTES');
        }
        next unless @eligible;

        my $wanted = join '', map { $_->[0]{blob} . "\n" } @eligible;
        my $output = _git($mirror, $wanted, 'cat-file', '--batch');
        my $offset = 0;
        for my $entry (@eligible) {
            my ($item, $size) = @$entry;
            my $newline = index($output, "\n", $offset);
            die "invalid Git blob response" if $newline < 0;
            my $header = substr($output, $offset, $newline - $offset);
            $offset = $newline + 1;
            my @fields = split /\s+/, $header;
            die "invalid Git blob response"
                unless @fields == 3
                    && $fields[0] eq $item->{blob}
                    && $fields[1] eq 'blob'
                    && $fields[2] == $size;

            my $raw = substr($output, $offset, $size);
            die "incomplete Git blob response" unless length($raw) == $size;
            $offset += $size;
            die "incomplete Git blob response"
                unless substr($output, $offset, 1) eq "\n";
            $offset++;
            $loaded{$item->{blob}} = $raw;
        }
    }

    my $source_dir = File::Spec->catdir($directory, 'sources');
    make_path($source_dir, { mode => 0700 }) unless -d $source_dir;

    my @inventory;
    for my $item (@selected) {
        my $raw = $loaded{$item->{blob}};
        next unless defined $raw;
        next unless $raw =~ /\S/;
        next if $manager->enthaelt_zugangsdaten($raw);

        my $digest = sha256_hex($raw);
        my $target = File::Spec->catfile($source_dir, $digest);
        write_private($target, $raw) unless -e $target;

        my $path = $item->{path};
        push @inventory, {
            hash          => substr($digest, 0, 16),
            name          => basename($path),
            stamm         => _path_stem($path),
            sprache       => $item->{sprache},
            bytes         => length($raw),
            pfad          => $target,
            herkunft      => $item->{herkunft},
            prioritaet    => $item->{prioritaet},
            css_only      => 0,
            source_blob   => $item->{blob},
            source_repo   => $item->{repo},
            source_commit => $item->{commit},
            source_path   => $item->{path},
            source_sha256 => $digest,
        };
    }

    return ($index, \@inventory,
        @selected ? $selected[-1]{blob} : undef);
}

1;
