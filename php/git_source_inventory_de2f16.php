<?php
// abstraction-provenance: {"artifact_sha256": "74f9bbe7546eb1a686a10f527c9e7e744801635ee6362b914755543d3681a880", "source_sha256": "de2f166b90ba8735efe4ea14c90f4513badc96718620a5ad0ba9a1a9fbc4c1bf", "target_language": "php"}
// git_source_inventory.py — portiert nach php
// Quelle: python, workspace@local:skills/script-abstractions-manager/scripts/git_source_inventory.py
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
/** Git tree inventory and batched selected-blob loading. */

function gsi_path_join($base, $child)
{
    $base = (string) $base;
    if ($base === '' || $base === '.') {
        return $child;
    }
    return rtrim($base, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . $child;
}

function gsi_basename($path)
{
    return basename(str_replace('\\', '/', $path));
}

function gsi_suffix_lower($path)
{
    $name = gsi_basename($path);
    $dot = strrpos($name, '.');
    if ($dot === false || $dot === 0 || $dot === strlen($name) - 1) {
        return '';
    }
    return strtolower(substr($name, $dot));
}

function gsi_stem($path)
{
    $name = gsi_basename($path);
    $dot = strrpos($name, '.');
    if ($dot === false || $dot === 0 || $dot === strlen($name) - 1) {
        return $name;
    }
    return substr($name, 0, $dot);
}

function gsi_split_lines($data)
{
    if ($data === '') {
        return [];
    }
    $lines = preg_split('/\r\n|\n|\r/', $data);
    if (end($lines) === '') {
        array_pop($lines);
    }
    return $lines;
}

function gsi_run_git($mirror, array $args, $data = null)
{
    $command = array_merge(['git', '-C', (string) $mirror], $args);
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($command, $descriptors, $pipes, null, null, ['bypass_shell' => true]);
    if (!is_resource($process)) {
        throw new RuntimeException('could not start git');
    }

    stream_set_blocking($pipes[0], false);
    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    $input = $data === null ? '' : $data;
    $inputOffset = 0;
    if ($input === '') {
        fclose($pipes[0]);
        $pipes[0] = null;
    }

    $stdout = '';
    $stderr = '';
    $exitCode = null;
    $deadline = microtime(true) + 1800;

    while (true) {
        if (microtime(true) >= $deadline) {
            proc_terminate($process);
            foreach ($pipes as $pipe) {
                if (is_resource($pipe)) {
                    fclose($pipe);
                }
            }
            proc_close($process);
            throw new RuntimeException('git command timed out');
        }

        $read = [];
        if (is_resource($pipes[1])) {
            $read[] = $pipes[1];
        }
        if (is_resource($pipes[2])) {
            $read[] = $pipes[2];
        }
        $write = [];
        if (is_resource($pipes[0])) {
            $write[] = $pipes[0];
        }
        $except = null;

        if ($read || $write) {
            $selected = @stream_select($read, $write, $except, 1, 0);
            if ($selected === false) {
                continue;
            }

            foreach ($read as $stream) {
                $chunk = fread($stream, 65536);
                if ($chunk !== false && $chunk !== '') {
                    if ($stream === $pipes[1]) {
                        $stdout .= $chunk;
                    } else {
                        $stderr .= $chunk;
                    }
                }
                if (feof($stream)) {
                    if ($stream === $pipes[1]) {
                        fclose($pipes[1]);
                        $pipes[1] = null;
                    } else {
                        fclose($pipes[2]);
                        $pipes[2] = null;
                    }
                }
            }

            foreach ($write as $stream) {
                $remaining = strlen($input) - $inputOffset;
                if ($remaining > 0) {
                    $written = fwrite($stream, substr($input, $inputOffset, min(65536, $remaining)));
                    if ($written === false) {
                        $written = 0;
                    }
                    $inputOffset += $written;
                }
                if ($inputOffset >= strlen($input)) {
                    fclose($pipes[0]);
                    $pipes[0] = null;
                }
            }
        } else {
            usleep(10000);
        }

        $status = proc_get_status($process);
        if (!$status['running'] && $exitCode === null) {
            $exitCode = $status['exitcode'];
        }

        if (!is_resource($pipes[0]) && !is_resource($pipes[1]) && !is_resource($pipes[2]) && !$status['running']) {
            break;
        }
    }

    $closeCode = proc_close($process);
    if ($exitCode === null || $exitCode < 0) {
        $exitCode = $closeCode;
    }
    if ($exitCode !== 0) {
        throw new RuntimeException('git command failed: ' . trim($stderr));
    }
    return $stdout;
}

function write_private($path, $data)
{
    $oldUmask = umask(0077);
    try {
        $file = @fopen($path, 'x+b');
    } finally {
        umask($oldUmask);
    }
    if ($file === false) {
        throw new RuntimeException('could not create private file: ' . $path);
    }

    try {
        $length = strlen($data);
        $offset = 0;
        while ($offset < $length) {
            $written = fwrite($file, substr($data, $offset));
            if ($written === false || $written === 0) {
                throw new RuntimeException('could not write private file: ' . $path);
            }
            $offset += $written;
        }
    } finally {
        fclose($file);
    }
}

function snapshot($manager, $run_id, $run_attempt, $workflow_sha)
{
    $repositoryIndex = function ($source) use ($manager) {
        $name = (string) $source['repo'];
        $mirror = gsi_path_join($manager->QUELLEN_DIR, $name . '.git');

        $git = function (...$args) use ($mirror) {
            return gsi_run_git($mirror, $args);
        };

        $refs = gsi_split_lines($git(
            'for-each-ref',
            '--format=%(refname:strip=2)%00%(objectname)',
            'refs/heads'
        ));

        $selected = [];
        foreach ($refs as $line) {
            $separator = strpos($line, "\0");
            if ($separator === false) {
                throw new ValueError('invalid Git ref record');
            }
            $branch = substr($line, 0, $separator);
            $commit = substr($line, $separator + 1);
            if ($source['branches'] === 'alle' || in_array($branch, $source['branches'], true)) {
                $selected[] = [$branch, $commit];
            }
        }

        $branches = [];
        foreach ($selected as $entry) {
            [$branch, $commit] = $entry;
            $paths = [];
            $tree = $git('ls-tree', '-r', '-z', '--full-tree', $commit);
            foreach (explode("\0", $tree) as $treeEntry) {
                if ($treeEntry === '') {
                    continue;
                }
                $separator = strpos($treeEntry, "\t");
                if ($separator === false) {
                    throw new ValueError('invalid Git tree entry');
                }
                $metadata = substr($treeEntry, 0, $separator);
                $path = substr($treeEntry, $separator + 1);
                $fields = explode(' ', $metadata);
                if (($fields[1] ?? null) === 'blob'
                    && gsi_basename($path) !== 'test-skill-contract.py'
                    && in_array(gsi_suffix_lower($path), $manager->QUELLSPRACHEN, true)) {
                    $paths[] = $path;
                }
            }
            $branches[$branch] = ['commit' => $commit, 'paths' => $paths];
        }

        if (!$branches || ($source['branches'] !== 'alle'
            && array_diff(array_keys($branches), $source['branches']) === []
            && array_diff($source['branches'], array_keys($branches)) !== [])) {
            throw new ValueError('incomplete source branches');
        }
        if (!$branches || ($source['branches'] !== 'alle'
            && count(array_unique(array_merge(array_keys($branches), $source['branches'])))
                !== count(array_unique($source['branches'])))) {
            throw new ValueError('incomplete source branches');
        }

        return [$name, $branches];
    };

    $repositories = [];
    foreach ($manager->QUELLEN as $source) {
        [$name, $branches] = $repositoryIndex($source);
        $repositories[$name] = $branches;
    }

    return [
        'version' => 1,
        'run_id' => $run_id,
        'run_attempt' => $run_attempt,
        'workflow_sha' => $workflow_sha,
        'repositories' => $repositories,
    ];
}

function prepare_git_sources($manager, $directory, $state, $priority, $count, $run_id, $run_attempt, $workflow_sha)
{
    /** Index pinned Git trees and materialize only selected source blobs. */

    if (!is_dir($manager->QUELLEN_DIR)
        && !@mkdir($manager->QUELLEN_DIR, 0777, true)
        && !is_dir($manager->QUELLEN_DIR)) {
        throw new RuntimeException('could not create source mirror directory');
    }

    foreach ($manager->QUELLEN as $source) {
        $repo = (string) $source['repo'];
        $mirror = gsi_path_join($manager->QUELLEN_DIR, $repo . '.git');
        if (file_exists($mirror)) {
            $result = $manager->_git('remote', 'update', '--prune', verzeichnis: $mirror);
        } else {
            $url = 'https://github.com/' . $manager->GITHUB_BENUTZER . '/' . $repo . '.git';
            $result = $manager->_git('clone', '--mirror', '--filter=blob:none', $url, $mirror);
        }
        if ($result->returncode !== 0) {
            throw new RuntimeException($repo . ': Quellspiegel nicht verfuegbar');
        }
    }

    $index = snapshot($manager, $run_id, $run_attempt, $workflow_sha);
    $sources = [];

    foreach ($index['repositories'] as $repo => $details) {
        foreach ($details as $branch => $branchData) {
            $mirror = gsi_path_join($manager->QUELLEN_DIR, $repo . '.git');
            $tree = gsi_run_git($mirror, ['ls-tree', '-r', '-z', '--full-tree', $branchData['commit']]);
            $records = [];

            foreach (explode("\0", $tree) as $treeEntry) {
                if ($treeEntry === '') {
                    continue;
                }
                $separator = strpos($treeEntry, "\t");
                if ($separator === false) {
                    throw new ValueError('invalid Git tree entry');
                }

                $metadata = substr($treeEntry, 0, $separator);
                $rawPath = substr($treeEntry, $separator + 1);
                $fields = explode(' ', $metadata, 3);
                $mode = $fields[0] ?? '';
                $kind = $fields[1] ?? '';
                $oid = $fields[2] ?? '';

                if ($kind !== 'blob' || ($mode !== '100644' && $mode !== '100755')) {
                    continue;
                }

                $path = str_replace('\\\\', '/', $rawPath);
                $language = $manager->QUELLSPRACHEN[gsi_suffix_lower($path)] ?? null;
                $excluded = false;
                foreach ($manager->AUSSCHLUSS as $pattern) {
                    if (strpos('/' . $path, $pattern) !== false) {
                        $excluded = true;
                        break;
                    }
                }
                if (gsi_basename($path) === 'test-skill-contract.py' || $language === null || $excluded) {
                    continue;
                }

                if (!preg_match('/^[0-9a-f]{40}$/', $oid)) {
                    throw new ValueError('invalid Git blob identity');
                }

                $records[] = [$repo, $branch, $branchData['commit'], $path, $language, $oid];
            }
            foreach ($records as $record) {
                $sources[] = $record;
            }
        }
    }

    $grouped = [];
    foreach ($sources as [$repo, $branch, $commit, $path, $language, $oid]) {
        $origin = $repo . '@' . $branch . ':' . $path;
        if (!isset($grouped[$oid])) {
            $grouped[$oid] = [
                'blob' => $oid,
                'repo' => $repo,
                'commit' => $commit,
                'path' => $path,
                'sprache' => $language,
                'herkunft' => [],
                'prioritaet' => $manager->_prioritaet($path, $language),
            ];
        }
        $grouped[$oid]['herkunft'][] = $origin;
    }

    $rank = ['high' => 0, 'medium' => 1, 'low' => 2];
    $candidates = [];
    foreach ($grouped as $item) {
        if ($priority === 'alle' || $item['prioritaet'] === $priority) {
            $candidates[] = $item;
        }
    }

    usort($candidates, function ($left, $right) use ($rank) {
        $leftRank = $rank[$left['prioritaet']];
        $rightRank = $rank[$right['prioritaet']];
        if ($leftRank !== $rightRank) {
            return $leftRank <=> $rightRank;
        }
        return strcmp(gsi_basename($left['path']), gsi_basename($right['path']));
    });

    $cursor = $state['auswahl_blob_cursor'][$priority] ?? null;
    if ($cursor) {
        $position = null;
        foreach ($candidates as $i => $item) {
            if ($item['blob'] === $cursor) {
                $position = $i;
                break;
            }
        }
        if ($position !== null) {
            $candidates = array_merge(
                array_slice($candidates, $position + 1),
                array_slice($candidates, 0, $position + 1)
            );
        }
    }

    $selected = array_slice($candidates, 0, $count);
    $byRepo = [];
    foreach ($selected as $item) {
        $byRepo[$item['repo']][] = $item;
    }

    $loaded = [];
    foreach ($byRepo as $repo => $items) {
        $mirror = gsi_path_join($manager->QUELLEN_DIR, $repo . '.git');
        $requested = '';
        foreach ($items as $item) {
            $requested .= $item['blob'] . "\n";
        }

        $checks = gsi_split_lines(gsi_run_git(
            $mirror,
            ['cat-file', '--batch-check=%(objectname) %(objecttype) %(objectsize)'],
            $requested
        ));
        if (count($checks) !== count($items)) {
            throw new ValueError('incomplete Git blob metadata');
        }

        $eligible = [];
        foreach ($items as $i => $item) {
            $fields = preg_split('/\s+/', trim($checks[$i]));
            if (count($fields) !== 3 || $fields[0] !== $item['blob'] || $fields[1] !== 'blob') {
                throw new ValueError('invalid Git blob metadata');
            }
            $size = (int) $fields[2];
            if ($size <= $manager->MAX_BYTES) {
                $eligible[] = [$item, $size];
            }
        }

        if (!$eligible) {
            continue;
        }

        $wanted = '';
        foreach ($eligible as [$item, $size]) {
            $wanted .= $item['blob'] . "\n";
        }
        $output = gsi_run_git($mirror, ['cat-file', '--batch'], $wanted);
        $offset = 0;

        foreach ($eligible as [$item, $size]) {
            $newline = strpos($output, "\n", $offset);
            if ($newline === false) {
                throw new ValueError('invalid Git blob response');
            }
            $header = substr($output, $offset, $newline - $offset);
            $fields = preg_split('/\s+/', trim($header));
            if (count($fields) !== 3
                || $fields[0] !== $item['blob']
                || $fields[1] !== 'blob'
                || (int) $fields[2] !== $size) {
                throw new ValueError('invalid Git blob response');
            }

            $offset = $newline + 1;
            $raw = substr($output, $offset, $size);
            if (strlen($raw) !== $size || substr($output, $offset + $size, 1) !== "\n") {
                throw new ValueError('incomplete Git blob response');
            }
            $offset += $size + 1;
            $loaded[$item['blob']] = $raw;
        }
    }

    $sourceDir = gsi_path_join($directory, 'sources');
    if (!is_dir($sourceDir) && !@mkdir($sourceDir, 0700, true) && !is_dir($sourceDir)) {
        throw new RuntimeException('could not create source directory');
    }

    $inventory = [];
    foreach ($selected as $item) {
        $raw = $loaded[$item['blob']] ?? null;
        if ($raw === null || trim($raw, " \t\n\r\v\f") === '' || $manager->enthaelt_zugangsdaten($raw)) {
            continue;
        }

        $digest = hash('sha256', $raw);
        $target = gsi_path_join($sourceDir, $digest);
        if (!file_exists($target)) {
            write_private($target, $raw);
        }

        $inventory[] = [
            'hash' => substr($digest, 0, 16),
            'name' => gsi_basename($item['path']),
            'stamm' => gsi_stem($item['path']),
            'sprache' => $item['sprache'],
            'bytes' => strlen($raw),
            'pfad' => $target,
            'herkunft' => $item['herkunft'],
            'prioritaet' => $item['prioritaet'],
            'css_only' => false,
            'source_blob' => $item['blob'],
            'source_repo' => $item['repo'],
            'source_commit' => $item['commit'],
            'source_path' => $item['path'],
            'source_sha256' => $digest,
        ];
    }

    $lastBlob = $selected ? $selected[count($selected) - 1]['blob'] : null;
    return [$index, $inventory, $lastBlob];
}
