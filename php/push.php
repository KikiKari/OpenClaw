<?php
// abstraction-provenance: {"artifact_sha256": "99b6750f562123bfb8bb6ace0a597f9f38761edd259309ff58277dd135851579", "source_sha256": "fde26dcd603ac650a610d1fcacab8e1a0e329f4dc886be42c70dd72d735ee30e", "target_language": "php"}
// push.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/pr-lib/push.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function push_run_process(array $arguments, ?string $stdin = null): array
{
    $descriptors = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];

    $process = proc_open($arguments, $descriptors, $pipes);
    if (!is_resource($process)) {
        return ['stdout' => '', 'stderr' => 'Unable to start process.', 'status' => 127];
    }

    if ($stdin !== null && $stdin !== '') {
        fwrite($pipes[0], $stdin);
    }
    fclose($pipes[0]);

    stream_set_blocking($pipes[1], false);
    stream_set_blocking($pipes[2], false);

    $stdout = '';
    $stderr = '';

    while (true) {
        $read = [];
        if (!feof($pipes[1])) {
            $read[] = $pipes[1];
        }
        if (!feof($pipes[2])) {
            $read[] = $pipes[2];
        }

        if (!$read) {
            break;
        }

        $write = null;
        $except = null;
        $selected = @stream_select($read, $write, $except, 1);

        if ($selected === false) {
            $stdout .= stream_get_contents($pipes[1]);
            $stderr .= stream_get_contents($pipes[2]);
            break;
        }

        foreach ($read as $stream) {
            $chunk = fread($stream, 8192);
            if ($chunk !== false && $chunk !== '') {
                if ($stream === $pipes[1]) {
                    $stdout .= $chunk;
                } else {
                    $stderr .= $chunk;
                }
            }
        }
    }

    $stdout .= stream_get_contents($pipes[1]);
    $stderr .= stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);

    $status = proc_close($process);

    return ['stdout' => $stdout, 'stderr' => $stderr, 'status' => $status];
}

function push_trim_command_output(string $value): string
{
    return rtrim($value, "\n");
}

function push_load_pr_meta(): array
{
    $script = 'source "$1"; printf "%s\\0%s\\0%s\\0" "${PR_HEAD_OWNER-}" "${PR_HEAD_REPO_NAME-}" "${PR_HEAD_REPO_URL-}"';
    $result = push_run_process(['bash', '-c', $script, 'push-pr-meta', '.local/pr-meta.env']);
    $values = explode("\0", $result['stdout']);
    $values = array_pad($values, 3, '');

    $meta = [
        'PR_HEAD_OWNER' => $values[0],
        'PR_HEAD_REPO_NAME' => $values[1],
        'PR_HEAD_REPO_URL' => $values[2],
    ];

    foreach ($meta as $name => $value) {
        $GLOBALS[$name] = $value;
        $_ENV[$name] = $value;
        putenv($name . '=' . $value);
    }

    return $meta;
}

function push_get_meta_value(string $name): string
{
    if (array_key_exists($name, $GLOBALS)) {
        return (string) $GLOBALS[$name];
    }

    $value = getenv($name);
    return $value === false ? '' : $value;
}

function resolve_head_push_url(): int
{
    $meta = push_load_pr_meta();

    if ($meta['PR_HEAD_OWNER'] !== '' && $meta['PR_HEAD_REPO_NAME'] !== '') {
        echo 'https://github.com/' . $meta['PR_HEAD_OWNER'] . '/' . $meta['PR_HEAD_REPO_NAME'] . ".git\n";
        return 0;
    }

    if ($meta['PR_HEAD_REPO_URL'] !== '' && $meta['PR_HEAD_REPO_URL'] !== 'null') {
        $url = $meta['PR_HEAD_REPO_URL'];
        echo (str_ends_with($url, '.git') ? $url : $url . '.git') . "\n";
        return 0;
    }

    return 1;
}

/**
 * Push to a fork PR branch via GitHub GraphQL createCommitOnBranch.
 * This uses the same permission model as the GitHub web editor, bypassing
 * the git-protocol 403 that occurs even when maintainer_can_modify is true.
 * Pushes the diff between expected_head_oid and local HEAD as file additions/deletions.
 * File bytes are read from git objects (not the working tree) to avoid
 * symlink/special-file dereference risks from untrusted fork content.
 */
function graphql_push_to_fork(string $repo_nwo, string $branch, string $expected_oid): int
{
    $max_blob_bytes = 5 * 1024 * 1024;
    $additions = [];
    $deletions = [];

    $diff = push_run_process([
        'git',
        'diff',
        '--no-renames',
        '--name-only',
        '--diff-filter=AM',
        $expected_oid,
        'HEAD',
    ]);
    $added_files = push_trim_command_output($diff['stdout']);

    if ($added_files !== '') {
        foreach (explode("\n", $added_files) as $fpath) {
            if ($fpath === '') {
                continue;
            }

            $tree = push_run_process(['git', 'ls-tree', 'HEAD', '--', $fpath]);
            $tree_entry = push_trim_command_output($tree['stdout']);
            if ($tree_entry === '') {
                fwrite(STDERR, "GraphQL push could not resolve path in HEAD tree: {$fpath}\n");
                return 1;
            }

            $fields = preg_split('/\s+/', $tree_entry, 4);
            $file_mode = $fields[0] ?? '';
            $file_type = $fields[1] ?? '';
            $file_oid = $fields[2] ?? '';

            if ($file_type !== 'blob' || $file_mode === '160000') {
                fwrite(STDERR, "GraphQL push only supports blob files; refusing {$fpath} (mode={$file_mode} type={$file_type})\n");
                return 1;
            }

            $size_result = push_run_process(['git', 'cat-file', '-s', $file_oid]);
            $blob_size = (int) push_trim_command_output($size_result['stdout']);
            if ($blob_size > $max_blob_bytes) {
                fwrite(STDERR, "GraphQL push refused large file {$fpath} ({$blob_size} bytes > {$max_blob_bytes})\n");
                return 1;
            }

            $blob = push_run_process(['git', 'cat-file', '-p', $file_oid]);
            $additions[] = [
                'path' => $fpath,
                'contents' => base64_encode($blob['stdout']),
            ];
        }
    }

    $diff = push_run_process([
        'git',
        'diff',
        '--no-renames',
        '--name-only',
        '--diff-filter=D',
        $expected_oid,
        'HEAD',
    ]);
    $deleted_files = push_trim_command_output($diff['stdout']);

    if ($deleted_files !== '') {
        foreach (explode("\n", $deleted_files) as $fpath) {
            if ($fpath !== '') {
                $deletions[] = ['path' => $fpath];
            }
        }
    }

    $headline_result = push_run_process(['git', 'log', '-1', '--format=%s', 'HEAD']);
    $commit_headline = push_trim_command_output($headline_result['stdout']);

    $query = <<<'GRAPHQL'
mutation($input: CreateCommitOnBranchInput!) {
  createCommitOnBranch(input: $input) {
    commit { oid url }
  }
}
GRAPHQL;

    $variables = [
        'input' => [
            'branch' => [
                'repositoryNameWithOwner' => $repo_nwo,
                'branchName' => $branch,
            ],
            'message' => ['headline' => $commit_headline],
            'fileChanges' => [
                'additions' => $additions,
                'deletions' => $deletions,
            ],
            'expectedHeadOid' => $expected_oid,
        ],
    ];

    $variables_json = json_encode($variables, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    $result = push_run_process(
        ['gh', 'api', 'graphql', '-f', 'query=' . $query, '--input', '-'],
        $variables_json === false ? '{}' : $variables_json
    );

    if ($result['status'] !== 0) {
        $message = $result['stdout'] . $result['stderr'];
        fwrite(STDERR, "GraphQL push failed: " . push_trim_command_output($message) . "\n");
        return 1;
    }

    $decoded = json_decode($result['stdout'], true);
    $new_oid = $decoded['data']['createCommitOnBranch']['commit']['oid'] ?? '';

    if (!is_string($new_oid) || $new_oid === '') {
        fwrite(STDERR, "GraphQL push returned no commit OID: " . push_trim_command_output($result['stdout']) . "\n");
        return 1;
    }

    fwrite(STDERR, "GraphQL push succeeded: {$new_oid}\n");
    echo $new_oid . "\n";
    return 0;
}

function resolve_head_push_url_https(): int
{
    $meta = push_load_pr_meta();

    if ($meta['PR_HEAD_OWNER'] !== '' && $meta['PR_HEAD_REPO_NAME'] !== '') {
        echo 'https://github.com/' . $meta['PR_HEAD_OWNER'] . '/' . $meta['PR_HEAD_REPO_NAME'] . ".git\n";
        return 0;
    }

    if ($meta['PR_HEAD_REPO_URL'] !== '' && $meta['PR_HEAD_REPO_URL'] !== 'null') {
        $url = $meta['PR_HEAD_REPO_URL'];
        echo (str_ends_with($url, '.git') ? $url : $url . '.git') . "\n";
        return 0;
    }

    return 1;
}

function verify_pr_head_branch_matches_expected(string $pr, string $expected_head): void
{
    $result = push_run_process([
        'gh',
        'pr',
        'view',
        $pr,
        '--json',
        'headRefName',
        '--jq',
        '.headRefName',
    ]);
    $current_head = push_trim_command_output($result['stdout']);

    if ($current_head !== $expected_head) {
        echo "PR head branch changed from {$expected_head} to {$current_head}. Re-run prepare-init.\n";
        exit(1);
    }
}

function setup_prhead_remote(): void
{
    ob_start();
    $url_status = resolve_head_push_url();
    $push_url = push_trim_command_output(ob_get_clean());

    if ($url_status !== 0) {
        echo "Unable to resolve PR head repo push URL.\n";
        exit(1);
    }

    push_run_process(['git', 'remote', 'remove', 'prhead']);
    push_run_process(['git', 'remote', 'add', 'prhead', $push_url]);
}

function resolve_prhead_remote_sha(string $pr_head): string
{
    $ref = 'refs/heads/' . $pr_head;
    $result = push_run_process(['git', 'ls-remote', 'prhead', $ref]);
    $lines = preg_split('/\r?\n/', trim($result['stdout']));
    $remote_sha = '';

    if (!empty($lines[0])) {
        $fields = preg_split('/\s+/', $lines[0]);
        $remote_sha = $fields[0] ?? '';
    }

    if ($remote_sha === '') {
        ob_start();
        $https_status = resolve_head_push_url_https();
        $https_url = push_trim_command_output(ob_get_clean());

        $current_result = push_run_process(['git', 'remote', 'get-url', 'prhead']);
        $current_push_url = push_trim_command_output($current_result['stdout']);

        if ($https_status === 0 && $https_url !== '' && $https_url !== $current_push_url) {
            fwrite(STDERR, "SSH remote failed; falling back to HTTPS...\n");
            push_run_process(['git', 'remote', 'set-url', 'prhead', $https_url]);
            push_run_process(['git', 'remote', 'set-url', '--push', 'prhead', $https_url]);

            $result = push_run_process(['git', 'ls-remote', 'prhead', $ref]);
            $lines = preg_split('/\r?\n/', trim($result['stdout']));
            if (!empty($lines[0])) {
                $fields = preg_split('/\s+/', $lines[0]);
                $remote_sha = $fields[0] ?? '';
            }
        }

        if ($remote_sha === '') {
            fwrite(STDERR, "Remote branch {$ref} not found on prhead\n");
            exit(1);
        }
    }

    return $remote_sha;
}

function push_gh_pr_value(string $pr, string $field): string
{
    $result = push_run_process([
        'gh',
        'pr',
        'view',
        $pr,
        '--json',
        $field,
        '--jq',
        '.' . $field,
    ]);

    return push_trim_command_output($result['stdout']);
}

function push_prep_head_to_pr_branch(
    string $pr,
    string $pr_head,
    string $prep_head_sha,
    string $lease_sha,
    string $rerun_gates_on_lease_retry = 'false',
    string $docs_only = 'false',
    string $result_env_path = '.local/push-result.env'
): void {
    setup_prhead_remote();

    $remote_sha = resolve_prhead_remote_sha($pr_head);
    $pushed_from_sha = $remote_sha;

    if ($remote_sha === $prep_head_sha) {
        echo "Remote branch already at local prep HEAD; skipping push.\n";
    } else {
        if ($remote_sha !== $lease_sha) {
            echo "Remote SHA {$remote_sha} differs from PR head SHA {$lease_sha}. Refreshing lease SHA from remote.\n";
            $lease_sha = $remote_sha;
        }

        $pushed_from_sha = $lease_sha;
        $push = push_run_process([
            'git',
            'push',
            '--force-with-lease=refs/heads/' . $pr_head . ':' . $lease_sha,
            'prhead',
            'HEAD:' . $pr_head,
        ]);
        $push_output = $push['stdout'] . $push['stderr'];

        if ($push['status'] !== 0) {
            echo "Push failed: " . push_trim_command_output($push_output) . "\n";

            if (preg_match('/(permission|denied|403|forbidden)/i', $push_output)) {
                echo "Permission denied on git push; trying GraphQL createCommitOnBranch fallback...\n";

                $owner = push_get_meta_value('PR_HEAD_OWNER');
                $repo_name = push_get_meta_value('PR_HEAD_REPO_NAME');

                if ($owner !== '' && $repo_name !== '') {
                    ob_start();
                    $graphql_status = graphql_push_to_fork($owner . '/' . $repo_name, $pr_head, $lease_sha);
                    $graphql_oid = push_trim_command_output(ob_get_clean());

                    if ($graphql_status !== 0) {
                        exit(1);
                    }
                    $prep_head_sha = $graphql_oid;
                } else {
                    echo "Git push permission denied and no fork owner/repo info for GraphQL fallback.\n";
                    exit(1);
                }
            } else {
                echo "Lease push failed, retrying once with fresh PR head...\n";
                $lease_sha = push_gh_pr_value($pr, 'headRefOid');
                $pushed_from_sha = $lease_sha;

                if ($rerun_gates_on_lease_retry === 'true') {
                    push_run_process([
                        'git',
                        'fetch',
                        'origin',
                        'pull/' . $pr . '/head:pr-' . $pr . '-latest',
                        '--force',
                    ]);
                    push_run_process(['git', 'rebase', 'pr-' . $pr . '-latest']);

                    $head_result = push_run_process(['git', 'rev-parse', 'HEAD']);
                    $prep_head_sha = push_trim_command_output($head_result['stdout']);

                    run_prepare_push_retry_gates($docs_only);
                }

                $retry = push_run_process([
                    'git',
                    'push',
                    '--force-with-lease=refs/heads/' . $pr_head . ':' . $lease_sha,
                    'prhead',
                    'HEAD:' . $pr_head,
                ]);

                if ($retry['status'] !== 0) {
                    $retry_output = $retry['stdout'] . $retry['stderr'];
                    echo "Retry push failed: " . push_trim_command_output($retry_output) . "\n";

                    $owner = push_get_meta_value('PR_HEAD_OWNER');
                    $repo_name = push_get_meta_value('PR_HEAD_REPO_NAME');

                    if ($owner !== '' && $repo_name !== '') {
                        echo "Retry failed; trying GraphQL createCommitOnBranch fallback...\n";
                        ob_start();
                        $graphql_status = graphql_push_to_fork($owner . '/' . $repo_name, $pr_head, $lease_sha);
                        $graphql_oid = push_trim_command_output(ob_get_clean());

                        if ($graphql_status !== 0) {
                            exit(1);
                        }
                        $prep_head_sha = $graphql_oid;
                    } else {
                        echo "Git push failed and no fork owner/repo info for GraphQL fallback.\n";
                        exit(1);
                    }
                }
            }
        }
    }

    if (!wait_for_pr_head_sha($pr, $prep_head_sha, 8, 3)) {
        $observed_sha = push_gh_pr_value($pr, 'headRefOid');
        echo "Pushed head SHA propagation timed out. expected={$prep_head_sha} observed={$observed_sha}\n";
        exit(1);
    }

    $pr_head_sha_after = push_gh_pr_value($pr, 'headRefOid');

    push_run_process(['git', 'fetch', 'origin', 'main']);
    push_run_process([
        'git',
        'fetch',
        'origin',
        'pull/' . $pr . '/head:pr-' . $pr . '-verify',
        '--force',
    ]);

    $ancestor = push_run_process([
        'git',
        'merge-base',
        '--is-ancestor',
        'origin/main',
        'pr-' . $pr . '-verify',
    ]);

    if ($ancestor['status'] !== 0) {
        echo "PR branch is behind main after push.\n";
        exit(1);
    }

    push_run_process(['git', 'branch', '-D', 'pr-' . $pr . '-verify']);

    $result = sprintf(
        "PUSH_PREP_HEAD_SHA=%s\nPUSHED_FROM_SHA=%s\nPR_HEAD_SHA_AFTER_PUSH=%s\n",
        $prep_head_sha,
        $pushed_from_sha,
        $pr_head_sha_after
    );

    file_put_contents($result_env_path, $result);
}
