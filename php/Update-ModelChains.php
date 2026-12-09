<?php
// abstraction-provenance: {"artifact_sha256": "cad3de41de94eb0a07bd90baa3bb65065c66e39a2483ccd35208f8e5ad639a09", "source_sha256": "78c6b303733834ed5779c14a6e4cfb695efe1c572bc07ebb58f9b654f9916e12", "target_language": "php"}
// Update-ModelChains.ps1 — portiert nach php
// Quelle: powershell, OpenClaw@gateway1:abstraction-manager/container/Update-ModelChains.ps1
// Erzeugt: 2026-12-09 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

// Run in an administrative shell on the Windows Docker host.
// Updates both running containers.

error_reporting(E_ALL);
ini_set('display_errors', '1');
set_exception_handler(function ($e) {
    fwrite(STDERR, "Error: " . $e->getMessage() . "\n");
    exit(1);
});

$revision = 'b75cb5653e29c7af7532473274d024e3f095a616';
$expected = 'ee4e993a507eab9251d0daa7855adbaaf24e62a9636abf4dc78b1ccb4cca33ea';
$directory = getenv('LOCALAPPDATA') . DIRECTORY_SEPARATOR . 'AbstractionManager' . DIRECTORY_SEPARATOR . 'model-chains';

// Create directory if it doesn't exist
if (!is_dir($directory)) {
    if (!mkdir($directory, 0755, true)) {
        throw new RuntimeException("Failed to create directory: $directory");
    }
}

$updater = $directory . DIRECTORY_SEPARATOR . 'update-model-chains.py';

// Download updater script
$updaterUrl = "https://raw.githubusercontent.com/KikiKari/OpenClaw/$revision/abstraction-manager/container/update-model-chains.py";
$ch = curl_init();
curl_setopt($ch, CURLOPT_URL, $updaterUrl);
curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
curl_setopt($ch, CURLOPT_FOLLOWLOCATION, true);
curl_setopt($ch, CURLOPT_TIMEOUT, 60);
$content = curl_exec($ch);
if (curl_errno($ch)) {
    throw new RuntimeException("Failed to download updater: " . curl_error($ch));
}
curl_close($ch);

file_put_contents($updater, $content);

// Verify checksum
$actualHash = hash_file('sha256', $updater);
if (strtolower($actualHash) !== strtolower($expected)) {
    throw new RuntimeException('Updater checksum mismatch.');
}

// Helper function to run docker commands
function docker(array $args): string {
    $cmd = 'docker ' . implode(' ', array_map('escapeshellarg', $args));
    $descriptorspec = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w']
    ];
    $process = proc_open($cmd, $descriptorspec, $pipes);
    if (!is_resource($process)) {
        throw new RuntimeException("Failed to start docker process: $cmd");
    }
    fclose($pipes[0]);
    $stdout = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    $stderr = stream_get_contents($pipes[2]);
    fclose($pipes[2]);
    $exitCode = proc_close($process);
    if ($exitCode !== 0) {
        throw new RuntimeException("Docker failed: " . implode(' ', $args) . "\n" . $stderr);
    }
    return $stdout;
}

// Targets
$targets = ['openclaw-node', 'abstractions-manager'];
$containers = [];

foreach ($targets as $name) {
    $inspectOutput = docker(['inspect', $name]);
    $info = json_decode($inspectOutput, true)[0];
    if (!$info['State']['Running']) {
        throw new RuntimeException("$name is not running. Start the existing container and rerun.");
    }

    // Find python executable in container
    $pythonPath = trim(docker(['exec', $name, 'sh', '-c', 'command -v python3 || command -v python']));
    if (empty($pythonPath)) {
        throw new RuntimeException("No Python in $name; nothing has been changed.");
    }

    $containers[$name] = [
        'info' => $info,
        'python' => $pythonPath
    ];

    // Copy updater to container
    docker(['cp', $updater, "$name:/tmp/update-model-chains.py"]);

    // Validate both containers before changing either one.
    fwrite(STDOUT, docker(['exec', '--user', '0', $name, $containers[$name]['python'], '/tmp/update-model-chains.py']));
}

foreach ($targets as $name) {
    $info = $containers[$name]['info'];
    $python = $containers[$name]['python'];

    // Stage atomic file replacements now; loaded Python modules remain in memory.
    // Restart is separately guarded below, so a long manager cycle never blocks installation.
    fwrite(STDOUT, docker(['exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py', '--apply']));

    $reportPath = $directory . DIRECTORY_SEPARATOR . "$name-models.json";
    docker(['cp', "$name:/tmp/abstraction-model-update.json", $reportPath]);

    $report = json_decode(file_get_contents($reportPath), true);
    if (json_last_error() !== JSON_ERROR_NONE) {
        throw new RuntimeException("Failed to decode JSON report from $reportPath: " . json_last_error_msg());
    }

    $build = $directory . DIRECTORY_SEPARATOR . "$name-image";
    if (!is_dir($build)) {
        if (!mkdir($build, 0755, true)) {
            throw new RuntimeException("Failed to create directory: $build");
        }
    }

    $dockerfile = ["FROM {$info['Image']}"];
    $index = 0;

    foreach ($report as $file) {
        if (!empty($file['backup'])) {
            $backupPath = $directory . DIRECTORY_SEPARATOR . "$name-backup-$index.py";
            docker(['cp', "$name:{$file['backup']}", $backupPath]);
        }

        $mounted = false;
        foreach ($info['Mounts'] as $mount) {
            if ($file['path'] === $mount['Destination'] ||
                strpos($file['path'], rtrim($mount['Destination'], '/') . '/') === 0) {
                $mounted = true;
                break;
            }
        }

        if (!$mounted) {
            $localName = "model-$index.py";
            $localPath = $build . DIRECTORY_SEPARATOR . $localName;
            docker(['cp', "$name:{$file['path']}", $localPath]);

            $copyPaths = json_encode([$localName, $file['path']], JSON_UNESCAPED_SLASHES);
            $dockerfile[] = "COPY --chown={$file['uid']}:{$file['gid']} --chmod={$file['mode']} $copyPaths";
        }
        $index++;
    }

    if (count($dockerfile) > 1) {
        $image = "local/${name}:model-chains-" . substr($expected, 0, 12);
        file_put_contents($build . DIRECTORY_SEPARATOR . 'Dockerfile', implode("\n", $dockerfile) . "\n");
        fwrite(STDOUT, docker(['build', '--pull=false', '--tag', $image, $build]));
        fwrite(STDOUT, "Image for future recreation: $image\n");
        fwrite(STDOUT, "Use this image in the existing Compose/start configuration; current volume contents and container files are already updated.\n");
    }

    // Recheck before restart: a scheduler may have started work while the image was built.
    $idleOutput = docker(['exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py', '--idle']);
    $exitCode = $idleOutput === '' ? 0 : 1; // We'll check exit code separately below

    // Actually, we need to capture exit code properly
    $cmd = 'docker exec --user 0 ' . escapeshellarg($name) . ' ' . escapeshellarg($python) . ' /tmp/update-model-chains.py --idle';
    $descriptorspec = [
        0 => ['pipe', 'r'],
        1 => ['pipe', 'w'],
        2 => ['pipe', 'w']
    ];
    $process = proc_open($cmd, $descriptorspec, $pipes);
    if (!is_resource($process)) {
        throw new RuntimeException("Failed to run idle check: $cmd");
    }
    fclose($pipes[0]);
    $idleStdout = stream_get_contents($pipes[1]);
    fclose($pipes[1]);
    $idleStderr = stream_get_contents($pipes[2]);
    fclose($pipes[2]);
    $idleExitCode = proc_close($process);

    if ($idleExitCode === 0) {
        fwrite(STDOUT, docker(['restart', '--timeout', '30', $name]));
    } elseif ($idleExitCode === 3) {
        fwrite(STDOUT, "$name has active work; it will load the updated Python modules on its next worker/manager process. No restart performed.\n");
    } else {
        throw new RuntimeException("Could not recheck $name before restart. Exit code: $idleExitCode. Stderr: $idleStderr");
    }

    fwrite(STDOUT, docker(['exec', '--user', '0', $name, $python, '/tmp/update-model-chains.py']));
}

foreach ($targets as $name) {
    fwrite(STDOUT, docker(['exec', '--user', '0', $name, $containers[$name]['python'], '/tmp/update-model-chains.py', '--smoke']));
}

fwrite(STDOUT, "Reports: $directory\n");
fwrite(STDOUT, "No model weights were removed. The Windows Companion app was not modified.\n");
