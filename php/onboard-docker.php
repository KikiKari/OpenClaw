<?php
// abstraction-provenance: {"artifact_sha256": "3914f35e447f6d503bbcfc797d7382d814c4f2c22e6894055fef5e129a22add3", "source_sha256": "33a336a27b296d5770741b927982403d541ec95cf57424439f56191e271f3d8c", "target_language": "php"}
// onboard-docker.sh — portiert nach php
// Quelle: shell, workspace@local:skills/github-clones/openclaw/scripts/e2e/onboard-docker.sh
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// Emulate bash script behavior
$rootDir = dirname(__FILE__, 3);
$scriptDir = $rootDir . '/scripts';
$e2eDir = $scriptDir . '/e2e';

// Simulate sourcing lib/docker-e2e-logs.sh
// Since we don't have the actual file, we define minimal stubs for required functions
function run_logged(string $label, string $command): void {
    echo "[$label] Running: $command\n";
    $output = [];
    $returnVar = 0;
    exec($command, $output, $returnVar);
    if ($returnVar !== 0) {
        throw new RuntimeException("Command failed with code $returnVar: $command");
    }
}

// Constants
$IMAGE_NAME = "openclaw-onboard-e2e";

echo "Building Docker image...\n";
run_logged(
    'onboard-build',
    "docker build -t '$IMAGE_NAME' -f '$e2eDir/Dockerfile' '$rootDir'"
);

echo "Running onboarding E2E...\n";

// Build the full command to run inside the container
$containerCommand = <<< 'CONTAINER_SCRIPT'
#!/usr/bin/env php
<?php

declare(strict_types=1);

// Helper functions
function wait_for_log(string $needle, int $timeout_s = 45, bool $quiet_on_timeout = false): bool {
    $needle_compact = preg_replace('/[^a-zA-Z]/', '', $needle);
    $start_s = time();
    while (true) {
        $log_path = getenv('WIZARD_LOG_PATH');
        if ($log_path && file_exists($log_path)) {
            $content = file_get_contents($log_path);
            if (strpos($content, $needle) !== false) {
                return true;
            }
            // Node.js fallback
            $nodeScript = <<< 'NODE_SCRIPT'
import fs from "node:fs";
const file = process.env.WIZARD_LOG_PATH;
const needle = process.env.NEEDLE ?? "";
let text = "";
try { text = fs.readFileSync(file, "utf8"); } catch { process.exit(1); }
// Clack/script output can include lots of control sequences; keep a larger tail and strip ANSI more robustly.
if (text.length > 120000) text = text.slice(-120000);
const normalizeScriptOutput = (value) =>
  value
    // util-linux script can emit each byte on its own CRLF-delimited line.
    // Collapse those first so ANSI/control stripping works on real sequences.
    .replace(/\r?\n/g, "")
    .replace(/\r/g, "");
const stripAnsi = (value) =>
  normalizeScriptOutput(value)
    // OSC: ESC ] ... BEL or ESC \\
    .replace(/\x1b\][^\x07]*(?:\x07|\x1b\\)/g, "")
    // CSI: ESC [ ... cmd
    .replace(/\x1b\[[0-?]*[ -/]*[@-~]/g, "");
// Letters-only: script output sometimes fragments ANSI sequences into digits/letters that
// can otherwise break substring matching.
const compact = (value) => stripAnsi(value).toLowerCase().replace(/[^a-z]+/g, "");
const haystack = compact(text);
const compactNeedle = compact(needle);
if (!compactNeedle) process.exit(1);
process.exit(haystack.includes(compactNeedle) ? 0 : 1);
NODE_SCRIPT;

            $env = [
                'WIZARD_LOG_PATH' => $log_path,
                'NEEDLE' => $needle_compact,
            ];
            $cmd = "node --input-type=module -e '" . str_replace("'", "'\"'\"'", $nodeScript) . "'";
            $descriptorspec = [
                1 => ['pipe', 'w'],
                2 => ['pipe', 'w'],
            ];
            $process = proc_open($cmd, $descriptorspec, $pipes, null, $env);
            if (is_resource($process)) {
                fclose($pipes[1]); // stderr
                $stdout = stream_get_contents($pipes[0]);
                fclose($pipes[0]);
                $return = proc_close($process);
                if ($return === 0) {
                    return true;
                }
            }
        }
        if (time() - $start_s >= $timeout_s) {
            if ($quiet_on_timeout) {
                return false;
            }
            echo "Timeout waiting for log: $needle\n";
            if ($log_path && file_exists($log_path)) {
                echo "Last 140 lines:\n";
                echo implode("\n", array_slice(explode("\n", file_get_contents($log_path)), -140));
            }
            return false;
        }
        usleep(200000);
    }
}

function send(string $payload, float $delay = 0.4): void {
    usleep((int)($delay * 1000000));
    $fd = @fopen('php://fd/3', 'w');
    if ($fd) {
        fwrite($fd, $payload);
        fclose($fd);
    }
}

function start_gateway(string $openclaw_entry): ?int {
    $log_path = '/tmp/gateway-e2e.log';
    $cmd = "node $openclaw_entry gateway --port 18789 --bind loopback --allow-unconfigured > $log_path 2>&1 &";
    exec($cmd, $output, $returnVar);
    if ($returnVar !== 0) {
        echo "Failed to start gateway\n";
        return null;
    }
    // Extract PID from last background process
    exec('echo $!', $output);
    $pid = (int)trim($output[0]);
    return $pid;
}

function wait_for_gateway(int $pid): bool {
    for ($i = 0; $i < 20; $i++) {
        $socket = @fsockopen('127.0.0.1', 18789, $errno, $errstr, 0.5);
        if ($socket) {
            fclose($socket);
            return true;
        }
        $log_path = '/tmp/gateway-e2e.log';
        if (file_exists($log_path)) {
            $content = file_get_contents($log_path);
            if (preg_match('/listening on ws:\/\/[^ ]+:18789/', $content)) {
                if (posix_kill($pid, 0)) {
                    return true;
                }
            }
        }
        sleep(1);
    }
    echo "Gateway failed to start\n";
    if (file_exists('/tmp/gateway-e2e.log')) {
        echo file_get_contents('/tmp/gateway-e2e.log');
    }
    return false;
}

function stop_gateway(?int $gw_pid): void {
    if ($gw_pid && posix_kill($gw_pid, 0)) {
        posix_kill($gw_pid, SIGTERM);
        sleep(1);
        if (posix_kill($gw_pid, 0)) {
            posix_kill($gw_pid, SIGKILL);
        }
    }
}

function set_isolated_openclaw_env(string $home_dir): void {
    putenv("HOME=$home_dir");
    putenv("OPENCLAW_HOME=$home_dir");
    putenv("OPENCLAW_STATE_DIR=$home_dir/.openclaw");
    putenv("OPENCLAW_CONFIG_PATH=$home_dir/.openclaw/openclaw.json");
    mkdir("$home_dir/.openclaw", 0755, true);
}

function assert_file(string $file_path): void {
    if (!file_exists($file_path)) {
        echo "Missing file: $file_path\n";
        exit(1);
    }
}

function assert_dir(string $dir_path): void {
    if (!is_dir($dir_path)) {
        echo "Missing dir: $dir_path\n";
        exit(1);
    }
}

function run_case_logged(string $label, callable $fn): void {
    $log_path = "/tmp/openclaw-onboard-${label}.log";
    $output = [];
    $returnVar = 0;
    $fn();
    if ($returnVar !== 0) {
        echo file_get_contents($log_path);
        exit(1);
    }
}

function make_home(string $suffix): string {
    $dir = sys_get_temp_dir() . "/openclaw-e2e-${suffix}." . bin2hex(random_bytes(6));
    mkdir($dir, 0755, true);
    return $dir;
}

function validate_local_basic_log(string $log_path): void {
    if (file_exists($log_path) && strpos(file_get_contents($log_path), 'systemctl --user unavailable') !== false) {
        echo "Unexpected log output: systemctl --user unavailable\n";
        exit(1);
    }
}

function run_node_script(string $script, array $env = []): void {
    $cmd = "node --input-type=module -e '" . str_replace("'", "'\"'\"'", $script) . "'";
    $descriptorspec = [
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w'],
    ];
    $process = proc_open($cmd, $descriptorspec, $pipes, null, $env);
    if (!is_resource($process)) {
        throw new RuntimeException("Failed to start node process");
    }
    fclose($pipes[1]); // stderr
    $stdout = stream_get_contents($pipes[0]);
    fclose($pipes[0]);
    $return = proc_close($process);
    if ($return !== 0) {
        echo "Node script failed with code $return\n";
        if ($stdout) {
            echo "Output: $stdout\n";
        }
        exit(1);
    }
}

// Main logic
$openclaw_entry = null;
if (file_exists('dist/index.mjs')) {
    $openclaw_entry = 'dist/index.mjs';
} elseif (file_exists('dist/index.js')) {
    $openclaw_entry = 'dist/index.js';
} else {
    echo "Missing dist/index.(m)js (build output):\n";
    exec('ls -la dist', $output, $ret);
    exit(1);
}

// Trash shim
$trash_dir = getenv('HOME') . '/.Trash';
mkdir($trash_dir, 0755, true);
$trash_bin = '/tmp/openclaw-bin/trash';
mkdir('/tmp/openclaw-bin', 0755, true);
file_put_contents($trash_bin, <<< 'TRASH'
#!/usr/bin/env bash
set -euo pipefail
trash_dir="$HOME/.Trash"
mkdir -p "$trash_dir"
for target in "$@"; do
  [ -e "$target" ] || continue
  base="$(basename "$target")"
  dest="$trash_dir/$base"
  if [ -e "$dest" ]; then
    dest="$trash_dir/${base}-$(date +%s)-$$"
  fi
  mv "$target" "$dest"
done
TRASH
);
chmod($trash_bin, 0755);
putenv('PATH=/tmp/openclaw-bin:' . getenv('PATH'));

// Run test cases
$cases = [
    'local-basic' => function () use ($openclaw_entry, &$cases) {
        $home_dir = make_home('local-basic');
        set_isolated_openclaw_env($home_dir);
        $cmd = "node $openclaw_entry onboard --non-interactive --accept-risk --flow quickstart --mode local --skip-channels --skip-skills --skip-daemon --skip-ui --skip-health";
        exec($cmd, $output, $returnVar);
        if ($returnVar !== 0) {
            echo "Local basic case failed\n";
            exit(1);
        }

        $workspace_dir = getenv('OPENCLAW_STATE_DIR') . '/workspace';
        $config_path = getenv('OPENCLAW_CONFIG_PATH');
        $sessions_dir = getenv('OPENCLAW_STATE_DIR') . '/agents/main/sessions';

        assert_file($config_path);
        assert_dir($sessions_dir);
        foreach (['AGENTS.md', 'BOOTSTRAP.md', 'IDENTITY.md', 'SOUL.md', 'TOOLS.md', 'USER.md'] as $file) {
            assert_file("$workspace_dir/$file");
        }

        $cfg = json5_decode(file_get_contents($config_path));
        $errors = [];

        if ($cfg['agents']['defaults']['workspace'] ?? null !== $workspace_dir) {
            $errors[] = "agents.defaults.workspace mismatch (got " . ($cfg['agents']['defaults']['workspace'] ?? 'unset') . ")";
        }
        if (($cfg['gateway']['mode'] ?? null) !== 'local') {
            $errors[] = "gateway.mode mismatch (got " . ($cfg['gateway']['mode'] ?? 'unset') . ")";
        }
        if (($cfg['gateway']['bind'] ?? null) !== 'loopback') {
            $errors[] = "gateway.bind mismatch (got " . ($cfg['gateway']['bind'] ?? 'unset') . ")";
        }
        if (($cfg['gateway']['tailscale']['mode'] ?? 'off') !== 'off') {
            $errors[] = "gateway.tailscale.mode mismatch (got " . ($cfg['gateway']['tailscale']['mode'] ?? 'unset') . ")";
        }
        if (!isset($cfg['wizard']['lastRunAt'])) {
            $errors[] = "wizard.lastRunAt missing";
        }
        if (!isset($cfg['wizard']['lastRunVersion'])) {
            $errors[] = "wizard.lastRunVersion missing";
        }
        if (($cfg['wizard']['lastRunCommand'] ?? null) !== 'onboard') {
            $errors[] = "wizard.lastRunCommand mismatch (got " . ($cfg['wizard']['lastRunCommand'] ?? 'unset') . ")";
        }
        if (($cfg['wizard']['lastRunMode'] ?? null) !== 'local') {
            $errors[] = "wizard.lastRunMode mismatch (got " . ($cfg['wizard']['lastRunMode'] ?? 'unset') . ")";
        }

        if ($errors) {
            echo implode("\n", $errors) . "\n";
            exit(1);
        }
    },

    'remote-non-interactive' => function () use ($openclaw_entry) {
        $home_dir = make_home('remote-non-interactive');
        set_isolated_openclaw_env($home_dir);
        $cmd = "node $openclaw_entry onboard --non-interactive --accept-risk --mode remote --remote-url ws://gateway.local:18789 --remote-token remote-token --skip-skills --skip-health";
        exec($cmd, $output, $returnVar);
        if ($returnVar !== 0) {
            echo "Remote non-interactive case failed\n";
            exit(1);
        }

        $config_path = getenv('OPENCLAW_CONFIG_PATH');
        assert_file($config_path);

        $cfg = json5_decode(file_get_contents($config_path));
        $errors = [];

        if (($cfg['gateway']['mode'] ?? null) !== 'remote') {
            $errors[] = "gateway.mode mismatch (got " . ($cfg['gateway']['mode'] ?? 'unset') . ")";
        }
        if (($cfg['gateway']['remote']['url'] ?? null) !== 'ws://gateway.local:18789') {
            $errors[] = "gateway.remote.url mismatch (got " . ($cfg['gateway']['remote']['url'] ?? 'unset') . ")";
        }
        if (($cfg['gateway']['remote']['token'] ?? null) !== 'remote-token') {
            $errors[] = "gateway.remote.token mismatch (got " . ($cfg['gateway']['remote']['token'] ?? 'unset') . ")";
        }
        if (($cfg['wizard']['lastRunMode'] ?? null) !== 'remote') {
            $errors[] = "wizard.lastRunMode mismatch (got " . ($cfg['wizard']['lastRunMode'] ?? 'unset') . ")";
        }

        if ($errors) {
            echo implode("\n", $errors) . "\n";
            exit(1);
        }
    },

    'reset-config' => function () use ($openclaw_entry) {
        $home_dir = make_home('reset-config');
        set_isolated_openclaw_env($home_dir);
        $config_path = getenv('OPENCLAW_CONFIG_PATH');
        mkdir(dirname($config_path), 0755, true);
        file_put_contents($config_path, <<< 'JSON'
{
  "meta": {},
  "agents": { "defaults": { "workspace": "/root/old" } },
  "gateway": {
    "mode": "remote",
    "remote": { "url": "ws://old.example:18789", "token": "old-token" }
  }
}
JSON
);

        $cmd = "node $openclaw_entry onboard --non-interactive --accept-risk --flow quickstart --mode local --reset --skip-channels --skip-skills --skip-daemon --skip-ui --skip-health";
        exec($cmd, $output, $returnVar);
        if ($returnVar !== 0) {
            echo "Reset config case failed\n";
            exit(1);
        }

        assert_file($config_path);

        $cfg = json5_decode(file_get_contents($config_path));
        $errors = [];

        if (($cfg['gateway']['mode'] ?? null) !== 'local') {
            $errors[] = "gateway.mode mismatch (got " . ($cfg['gateway']['mode'] ?? 'unset') . ")";
        }
        if (isset($cfg['gateway']['remote']['url'])) {
            $errors[] = "gateway.remote.url should be cleared (got " . $cfg['gateway']['remote']['url'] . ")";
        }
        if (($cfg['wizard']['lastRunMode'] ?? null) !== 'local') {
            $errors[] = "wizard.lastRunMode mismatch (got " . ($cfg['wizard']['lastRunMode'] ?? 'unset') . ")";
        }

        if ($errors) {
            echo implode("\n", $errors) . "\n";
            exit(1);
        }
    },

    'channels' => function () use ($openclaw_entry) {
        $home_dir = make_home('channels');
        set_isolated_openclaw_env($home_dir);
        $cmd = "node $openclaw_entry configure --section channels";
        exec($cmd, $output, $returnVar);
        if ($returnVar !== 0) {
            echo "Channels case failed\n";
            exit(1);
        }

        $config_path = getenv('OPENCLAW_CONFIG_PATH');
        assert_file($config_path);

        $cfg = json5_decode(file_get_contents($config_path));
        $errors = [];

        if (isset($cfg['telegram']['botToken'])) {
            $errors[] = "telegram.botToken should be unset (got " . $cfg['telegram']['botToken'] . ")";
        }
        if (isset($cfg['discord']['token'])) {
            $errors[] = "discord.token should be unset (got " . $cfg['discord']['token'] . ")";
        }
        if (isset($cfg['slack']['botToken']) || isset($cfg['slack']['appToken'])) {
            $errors[] = "slack tokens should be unset (got bot=" . ($cfg['slack']['botToken'] ?? 'unset') . ", app=" . ($cfg['slack']['appToken'] ?? 'unset') . ")";
        }
        if (($cfg['wizard']['lastRunCommand'] ?? null) !== 'configure') {
            $errors[] = "wizard.lastRunCommand mismatch (got " . ($cfg['wizard']['lastRunCommand'] ?? 'unset') . ")";
        }

        if ($errors) {
            echo implode("\n", $errors) . "\n";
            exit(1);
        }
    },

    'skills' => function () use ($openclaw_entry) {
        $home_dir = make_home('skills');
        set_isolated_openclaw_env($home_dir);
        $config_path = getenv('OPENCLAW_CONFIG_PATH');
        mkdir(dirname($config_path), 0755, true);
        file_put_contents($config_path, <<< 'JSON'
{
  "meta": {},
  "skills": {
    "allowBundled": ["__none__"],
    "install": { "nodeManager": "bun" }
  }
}
JSON
);

        $cmd = "node $openclaw_entry configure --section skills";
        exec($cmd, $output, $returnVar);
        if ($returnVar !== 0) {
            echo "Skills case failed\n";
            exit(1);
        }

        assert_file($config_path);

        $cfg = json5_decode(file_get_contents($config_path));
        $errors = [];

        if (($cfg['skills']['install']['nodeManager'] ?? null) !== 'bun') {
            $errors[] = "skills.install.nodeManager mismatch (got " . ($cfg['skills']['install']['nodeManager'] ?? 'unset') . ")";
        }
        if (!is_array($cfg['skills']['allowBundled'] ?? null) || $cfg['skills']['allowBundled'][0] !== '__none__') {
            $errors[] = "skills.allowBundled missing";
        }
        if (($cfg['wizard']['lastRunMode'] ?? null) !== 'local') {
            $errors[] = "wizard.lastRunMode mismatch (got " . ($cfg['wizard']['lastRunMode'] ?? 'unset') . ")";
        }

        if ($errors) {
            echo implode("\n", $errors) . "\n";
            exit(1);
        }
    },
];

foreach ($cases as $name => $fn) {
    echo "Running case: $name\n";
    $fn();
}

echo "E2E complete.\n";

// JSON5 decode helper
function json5_decode(string $json, bool $assoc = true): mixed {
    // Simple JSON5 parser for known structure
    // Replace single quotes with double quotes, remove trailing commas, etc.
    $json = preg_replace("/'([^'\\\\]*(?:\\\\.[^'\\\\]*)*)'/", '"$1"', $json);
    $json = preg_replace('/,(\s*[\]}])/', '$1', $json);
    return json_decode($json, $assoc, 512, JSON_THROW_ON_ERROR);
}
CONTAINER_SCRIPT;

// Write container command to temp file and execute via docker
$tempFile = tempnam(sys_get_temp_dir(), 'openclaw-container-');
file_put_contents($tempFile, $containerCommand);
chmod($tempFile, 0755);

$dockerCmd = "docker run --rm -t '$IMAGE_NAME' bash -lc 'php $tempFile'";
exec($dockerCmd, $output, $returnVar);
unlink($tempFile);

if ($returnVar !== 0) {
    echo "Container execution failed with code $returnVar\n";
    exit(1);
}

echo "E2E complete.\n";
