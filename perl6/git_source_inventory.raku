#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "cd8aea91efad2f869c0433efbcd16d5f32cd8727be62880f6d031161d243ed02", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "perl6"}
# git_source_inventory.py — portiert nach perl6
# Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

use v6;

sub bytes-split(Buf:D $data, Str:D $separator) {
    $data.decode('utf8').split($separator, :skip-empty).Array
}

sub path-name(Str:D $path --> Str) {
    $path.split('/').[*-1]
}

sub path-extension(Str:D $path --> Str) {
    my $name = path-name($path);
    $name ~~ /(\.[^.]*)$/ ?? ~$0 !! ''
}

sub path-stem(Str:D $path --> Str) {
    my $name = path-name($path);
    my $extension = path-extension($path);
    $extension ?? $name.substr(0, $name.chars - $extension.chars) !! $name
}

sub get-value($object, Str:D $name) {
    if $object ~~ Associative {
        return $object{$name};
    }
    return $object."$name"();
}

sub write-private(IO::Path:D $path, Buf:D $data) {
    my $file = open $path, :w, :x, :bin;
    $file.write($data);
    $file.close;
    $path.chmod(0o600);
}

sub run-git(IO::Path:D $mirror, *@args, :$data) {
    my @command = 'git', '-C', $mirror.Str, |@args;
    my $proc = run |@command, :out, :err, :in, :bin;

    if $data.defined {
        $proc.in.write($data);
    }
    $proc.in.close;

    my $stdout = $proc.out.slurp(:bin);
    my $stderr = $proc.err.slurp(:bin);
    $proc.wait;

    die "git command failed: {$stderr.decode('utf8')}"
        unless $proc.exitcode == 0;

    $stdout;
}

sub snapshot($manager, $run-id, $run-attempt, $workflow-sha) {
    my $sources-dir = get-value($manager, 'QUELLEN_DIR');
    my %repositories;

    for get-value($manager, 'QUELLEN').list -> $source {
        my $name = $source{'repo'}.Str;
        my $mirror = $sources-dir.add($name ~ '.git');

        my @refs = run-git(
            $mirror,
            'for-each-ref',
            '--format=%(refname:strip=2)%00%(objectname)',
            'refs/heads'
        ).decode('utf8').split("\n", :skip-empty);

        my @selected;
        for @refs -> $line {
            my ($branch, $commit) = $line.split("\0", 2);
            next unless $branch.defined && $commit.defined;

            my $wanted = $source{'branches'};
            if $wanted eq 'alle' || $wanted.list.first(* eq $branch).defined {
                @selected.push([$branch, $commit]);
            }
        }

        my %branches;
        for @selected -> $entry {
            my ($branch, $commit) = $entry.list;
            my @paths;

            for run-git($mirror, 'ls-tree', '-r', '-z', '--full-tree', $commit)
                    .decode('utf8').split("\0", :skip-empty) -> $tree-entry {
                my $tab = $tree-entry.index("\t");
                next unless $tab.defined;

                my $metadata = $tree-entry.substr(0, $tab);
                my $path = $tree-entry.substr($tab + 1);
                my @fields = $metadata.split(' ', :skip-empty);
                next unless @fields.elems >= 2 && @fields[1] eq 'blob';
                next if path-name($path) eq 'test-skill-contract.py';

                my $extension = path-extension($path).lc;
                my $languages = get-value($manager, 'QUELLSPRACHEN');
                @paths.push($path) if $languages{$extension}:exists;
            }

            %branches{$branch} = { commit => $commit, paths => @paths };
        }

        my $wanted = $source{'branches'};
        die 'incomplete source branches'
            unless %branches.elems
                && ($wanted eq 'alle'
                    || (%branches.keys.sort eqv $wanted.list.sort));

        %repositories{$name} = %branches;
    }

    {
        version => 1,
        run_id => $run-id,
        run_attempt => $run-attempt,
        workflow_sha => $workflow-sha,
        repositories => %repositories
    }
}

sub prepare-git-sources(
    $manager,
    $directory,
    $state,
    $priority,
    $count,
    $run-id,
    $run-attempt,
    $workflow-sha
) {
    my $sources-dir = get-value($manager, 'QUELLEN_DIR');
    $sources-dir.mkdir(:parents) unless $sources-dir.e;

    for get-value($manager, 'QUELLEN').list -> $source {
        my $repo = $source{'repo'}.Str;
        my $mirror = $sources-dir.add($repo ~ '.git');
        my $result;

        if $mirror.e {
            $result = $manager._git(
                'remote', 'update', '--prune',
                :verzeichnis($mirror)
            );
        } else {
            my $url = 'https://github.com/'
                ~ get-value($manager, 'GITHUB_BENUTZER')
                ~ '/' ~ $repo ~ '.git';
            $result = $manager._git(
                'clone', '--mirror', '--filter=blob:none',
                $url, $mirror.Str
            );
        }

        die "$repo: Quellspiegel nicht verfuegbar"
            unless $result.returncode == 0;
    }

    my $index = snapshot($manager, $run-id, $run-attempt, $workflow-sha);
    my @sources;
    my $languages = get-value($manager, 'QUELLSPRACHEN');
    my @exclusions = get-value($manager, 'AUSSCHLUSS').list;

    for $index<repositories>.kv -> $repo, $repository {
        my $mirror = $sources-dir.add($repo ~ '.git');

        for $repository.kv -> $branch, $details {
            my $commit = $details<commit>;

            for run-git($mirror, 'ls-tree', '-r', '-z', '--full-tree', $commit)
                    .decode('utf8').split("\0", :skip-empty) -> $tree-entry {
                my $tab = $tree-entry.index("\t");
                next unless $tab.defined;

                my $metadata = $tree-entry.substr(0, $tab);
                my $path = $tree-entry.substr($tab + 1);
                my @fields = $metadata.split(' ', :skip-empty);
                next unless @fields.elems == 3;

                my ($mode, $kind, $oid) = @fields;
                next unless $kind eq 'blob'
                    && ($mode eq '100644' || $mode eq '100755');

                $path = $path.subst("\\\\", "/", :g);
                my $extension = path-extension($path).lc;
                next if path-name($path) eq 'test-skill-contract.py';
                next unless $languages{$extension}:exists;

                my $language = $languages{$extension};
                next if @exclusions.first({ ('/' ~ $path).contains($_.Str) }).defined;
                die 'invalid Git blob identity' unless $oid ~~ /^<[0..9a..f]>**40$/;

                @sources.push({
                    repo => $repo,
                    branch => $branch,
                    commit => $commit,
                    path => $path,
                    language => $language,
                    oid => $oid
                });
            }
        }
    }

    my %grouped;
    for @sources -> $source {
        my $oid = $source<oid>;
        my $item = %grouped{$oid};

        unless $item.defined {
            $item = {
                blob => $oid,
                repo => $source<repo>,
                commit => $source<commit>,
                path => $source<path>,
                sprache => $source<language>,
                herkunft => [],
                prioritaet => $manager._prioritaet(
                    $source<path>, $source<language>
                )
            };
            %grouped{$oid} = $item;
        }

        $item<herkunft>.push(
            $source<repo> ~ '@' ~ $source<branch> ~ ':' ~ $source<path>
        );
    }

    my %rank = high => 0, medium => 1, low => 2;
    my @candidates = %grouped.values.grep({
        $priority eq 'alle' || $_<prioritaet> eq $priority
    }).sort({
        (%rank{$^a<prioritaet>} <=> %rank{$^b<prioritaet>})
            || (path-name($^a<path>) cmp path-name($^b<path>))
    });

    my $cursor = $state{'auswahl_blob_cursor'}{$priority};
    if $cursor {
        my $position = @candidates.first({ $_<blob> eq $cursor }, :k);
        if $position.defined {
            @candidates = |@candidates[$position + 1 .. *],
                          |@candidates[0 .. $position];
        }
    }

    my @selected = @candidates.head($count);
    my %by-repo;
    for @selected -> $item {
        %by-repo{$item<repo>}.push($item);
    }

    my %loaded;
    for %by-repo.kv -> $repo, @items {
        my $mirror = $sources-dir.add($repo ~ '.git');
        my $requested = @items.map({ $_<blob> ~ "\n" }).join.encode('ascii');
        my @checks = run-git(
            $mirror,
            'cat-file',
            '--batch-check=%(objectname) %(objecttype) %(objectsize)',
            :data($requested)
        ).decode('ascii').split("\n", :skip-empty);

        die 'incomplete Git blob metadata' unless @checks.elems == @items.elems;

        my @eligible;
        for @items.kv -> $i, $item {
            my @fields = @checks[$i].split(/\s+/, :skip-empty);
            die 'invalid Git blob metadata'
                unless @fields.elems == 3
                    && @fields[0] eq $item<blob>
                    && @fields[1] eq 'blob';

            my $size = @fields[2].Int;
            @eligible.push([$item, $size])
                if $size <= get-value($manager, 'MAX_BYTES');
        }

        next unless @eligible;

        my $wanted = @eligible.map({ $_[0]<blob> ~ "\n" }).join.encode('ascii');
        my $output = run-git($mirror, 'cat-file', '--batch', :data($wanted));
        my $offset = 0;

        for @eligible -> $pair {
            my ($item, $size) = $pair.list;
            my $remaining = $output.subbuf($offset).decode('utf8');
            my $newline = $remaining.index("\n");
            die 'invalid Git blob response' unless $newline.defined;

            my @header = $remaining.substr(0, $newline).split(/\s+/, :skip-empty);
            die 'invalid Git blob response'
                unless @header.elems == 3
                    && @header[0] eq $item<blob>
                    && @header[1] eq 'blob'
                    && @header[2].Int == $size;

            $offset += $newline + 1;
            die 'incomplete Git blob response'
                if $offset + $size >= $output.bytes;

            my $raw = Buf.new($output.list[$offset ..^ ($offset + $size)]);
            $offset += $size;
            die 'incomplete Git blob response'
                unless $output[$offset] == 10;
            $offset++;

            %loaded{$item<blob>} = $raw;
        }
    }

    my $source-dir = IO::Path.new($directory.Str).add('sources');
    $source-dir.mkdir(:parents, :mode(0o700)) unless $source-dir.e;
    my @inventory;

    for @selected -> $item {
        my $raw = %loaded{$item<blob>};
        next unless $raw.defined && $raw.decode('utf8').trim.chars;
        next if $manager.enthaelt_zugangsdaten($raw);

        my $digest = $raw.sha256.Str;
        my $target = $source-dir.add($digest);
        write-private($target, $raw) unless $target.e;

        my $path = $item<path>;
        @inventory.push({
            hash => $digest.substr(0, 16),
            name => path-name($path),
            stamm => path-stem($path),
            sprache => $item<sprache>,
            bytes => $raw.bytes,
            pfad => $target.Str,
            herkunft => $item<herkunft>,
            prioritaet => $item<prioritaet>,
            css_only => False,
            source_blob => $item<blob>,
            source_repo => $item<repo>,
            source_commit => $item<commit>,
            source_path => $path,
            source_sha256 => $digest
        });
    }

    ($index, @inventory, @selected ?? @selected[*-1]<blob> !! Nil);
}
