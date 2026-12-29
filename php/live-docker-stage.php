<?php
// abstraction-provenance: {"artifact_sha256": "83b9b3d4fec47c20ff583e149d4b19e9d9988bc7ad30b9d69c9ef7bf5ced6dd5", "source_sha256": "f80a900286765830dfb91de220857506ed88663a8668786b6365aaac97d1846b", "target_language": "php"}
// live-docker-stage.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/lib/live-docker-stage.sh
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function openclaw_live_run_command(string $command, ?string $cwd = null): int
{
    $process = proc_open(
        $command,
        [
            0 => ['file', 'php://stdin', 'r'],
            1 => ['file', 'php://stdout', 'w'],
            2 => ['file', 'php://stderr', 'w'],
        ],
        $pipes,
        $cwd
    );

    if (!is_resource($process)) {
        return 127;
    }

    return proc_close($process);
}

function openclaw_live_shell_command(array $arguments): string
{
    return implode(' ', array_map('escapeshellarg', $arguments));
}

function openclaw_live_stage_source_tree(string $dest_dir): int
{
    if ($dest_dir === '') {
        throw new InvalidArgumentException('destination directory required');
    }

    $sourceTar = [
        'tar',
        '-C',
        '/src',
        '--warning=no-file-changed',
        '--ignore-failed-read',
        '--exclude=.git',
        '--exclude=node_modules',
        '--exclude=dist',
        '--exclude=ui/dist',
        '--exclude=ui/node_modules',
        '--exclude=.pnpm-store',
        '--exclude=.tmp',
        '--exclude=.tmp-precommit-venv',
        '--exclude=.worktrees',
        '--exclude=__openclaw_vitest__',
        '--exclude=relay.sock',
        '--exclude=*.sock',
        '--exclude=*/*.sock',
        '--exclude=apps/*/.build',
        '--exclude=apps/*/*.bun-build',
        '--exclude=apps/*/.gradle',
        '--exclude=apps/*/.kotlin',
        '--exclude=apps/*/build',
        '-cf',
        '-',
        '.',
    ];

    $destTar = [
        'tar',
        '-C',
        $dest_dir,
        '-xf',
        '-',
    ];

    $status = openclaw_live_run_command(
        openclaw_live_shell_command($sourceTar) . ' | ' . openclaw_live_shell_command($destTar)
    );

    return $status > 1 ? $status : 0;
}

function openclaw_live_link_runtime_tree(string $dest_dir): int
{
    if ($dest_dir === '') {
        throw new InvalidArgumentException('destination directory required');
    }

    openclaw_live_run_command(
        openclaw_live_shell_command(['ln', '-s', '/app/node_modules', $dest_dir . '/node_modules'])
    );
    openclaw_live_run_command(
        openclaw_live_shell_command(['ln', '-s', '/app/dist', $dest_dir . '/dist'])
    );

    if (is_dir('/app/dist-runtime/extensions')) {
        putenv('OPENCLAW_BUNDLED_PLUGINS_DIR=/app/dist-runtime/extensions');
        $_ENV['OPENCLAW_BUNDLED_PLUGINS_DIR'] = '/app/dist-runtime/extensions';
    } elseif (is_dir('/app/dist/extensions')) {
        putenv('OPENCLAW_BUNDLED_PLUGINS_DIR=/app/dist/extensions');
        $_ENV['OPENCLAW_BUNDLED_PLUGINS_DIR'] = '/app/dist/extensions';
    }

    return 0;
}

function openclaw_live_stage_state_dir(string $dest_dir): int
{
    if ($dest_dir === '') {
        throw new InvalidArgumentException('destination directory required');
    }

    openclaw_live_run_command(openclaw_live_shell_command(['mkdir', '-p', $dest_dir]));

    $source_dir = rtrim((string) getenv('HOME'), '/') . '/.openclaw';

    if (is_dir($source_dir)) {
        // Sandbox workspaces can accumulate root-owned artifacts from prior Docker
        // runs. They are not needed for live-test auth/config staging and can make
        // temp-dir cleanup fail on exit, so keep them out of the staged state copy.
        $sourceTar = [
            'tar',
            '-C',
            $source_dir,
            '--warning=no-file-changed',
            '--ignore-failed-read',
            '--exclude=workspace',
            '--exclude=sandboxes',
            '--exclude=relay.sock',
            '--exclude=*.sock',
            '--exclude=*/*.sock',
            '-cf',
            '-',
            '.',
        ];

        $destTar = [
            'tar',
            '-C',
            $dest_dir,
            '-xf',
            '-',
        ];

        $status = openclaw_live_run_command(
            openclaw_live_shell_command($sourceTar) . ' | ' . openclaw_live_shell_command($destTar)
        );

        if ($status > 1) {
            return $status;
        }

        openclaw_live_run_command(
            openclaw_live_shell_command(['chmod', '-R', 'u+rwX', $dest_dir]) . ' || true'
        );

        $workspace = $source_dir . '/workspace';
        $stagedWorkspace = $dest_dir . '/workspace';

        if (is_dir($workspace) && !file_exists($stagedWorkspace)) {
            openclaw_live_run_command(
                openclaw_live_shell_command(['ln', '-s', $workspace, $stagedWorkspace])
            );
        }
    }

    putenv('OPENCLAW_STATE_DIR=' . $dest_dir);
    $_ENV['OPENCLAW_STATE_DIR'] = $dest_dir;

    $config_path = $dest_dir . '/openclaw.json';
    putenv('OPENCLAW_CONFIG_PATH=' . $config_path);
    $_ENV['OPENCLAW_CONFIG_PATH'] = $config_path;

    return 0;
}

function openclaw_live_prepare_staged_config(): int
{
    $config_path = (string) (getenv('OPENCLAW_CONFIG_PATH') ?: '');

    if (!is_file($config_path)) {
        return 0;
    }

    return openclaw_live_run_command(
        openclaw_live_shell_command(['node', '--import', 'tsx', '/src/scripts/live-docker-normalize-config.ts']),
        '/app'
    );
}
