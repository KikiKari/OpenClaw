<?php
// abstraction-provenance: {"artifact_sha256": "1b4fffe39cf16ac6f1ff8b1e5631b7846f27759eb1f0655fd00e672feafe9392", "source_sha256": "5826d57477404d40d10bccd3a144f22f3f46ce4897073fa71d1d3868edfe8719", "target_language": "php"}
// format-generated-module.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/lib/format-generated-module.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function formatGeneratedModule($source, array $options)
{
    $repoRoot = $options['repoRoot'];
    $outputPath = $options['outputPath'];
    $errorLabel = $options['errorLabel'];

    $isWindows = DIRECTORY_SEPARATOR === '\\';
    $resolvePath = static function ($path, $base = null) use ($isWindows) {
        $separator = DIRECTORY_SEPARATOR;
        $isAbsolute = $isWindows
            ? preg_match('/^(?:[A-Za-z]:[\\\\\/]|\\\\\\\\|\/)/', $path) === 1
            : str_starts_with($path, '/');

        if (!$isAbsolute) {
            $path = ($base ?? getcwd()) . $separator . $path;
        }

        if ($isWindows) {
            $path = str_replace(['/', '\\'], $separator, $path);
            if (preg_match('/^([A-Za-z]:)' . preg_quote($separator, '/') . '/', $path, $matches)) {
                $prefix = $matches[1] . $separator;
                $rest = substr($path, strlen($prefix));
            } elseif (str_starts_with($path, $separator . $separator)) {
                $prefix = $separator . $separator;
                $rest = ltrim(substr($path, 2), $separator);
            } else {
                $prefix = $separator;
                $rest = ltrim($path, $separator);
            }
        } else {
            $prefix = $separator;
            $rest = ltrim($path, $separator);
        }

        $parts = [];
        foreach (explode($separator, $rest) as $part) {
            if ($part === '' || $part === '.') {
                continue;
            }
            if ($part === '..') {
                if ($parts !== []) {
                    array_pop($parts);
                }
                continue;
            }
            $parts[] = $part;
        }

        return $prefix . implode($separator, $parts);
    };

    $resolvedRepoRoot = $resolvePath($repoRoot);
    $resolvedOutputPath = $resolvePath($outputPath, $resolvedRepoRoot);
    $directFormatterPath = $resolvedRepoRoot
        . DIRECTORY_SEPARATOR . 'node_modules'
        . DIRECTORY_SEPARATOR . '.bin'
        . DIRECTORY_SEPARATOR . 'oxfmt';

    $useDirectFormatter = !$isWindows && file_exists($directFormatterPath);
    $command = $useDirectFormatter ? $directFormatterPath : 'pnpm';

    $tempBase = sys_get_temp_dir();
    do {
        $tempDir = $tempBase . DIRECTORY_SEPARATOR . 'openclaw-generated-format-' . bin2hex(random_bytes(8));
    } while (file_exists($tempDir));

    if (!mkdir($tempDir, 0700)) {
        throw new RuntimeException('Unable to create temporary directory');
    }

    $tempOutputPath = $tempDir . DIRECTORY_SEPARATOR . basename($resolvedOutputPath);

    try {
        if (file_put_contents($tempOutputPath, $source) === false) {
            throw new RuntimeException('Unable to write temporary output file');
        }

        $args = $useDirectFormatter
            ? ['--write', $tempOutputPath]
            : ['exec', 'oxfmt', '--write', $tempOutputPath];

        if ($isWindows) {
            $commandLine = escapeshellarg($command);
            foreach ($args as $arg) {
                $commandLine .= ' ' . escapeshellarg($arg);
            }
            $processCommand = $commandLine;
        } else {
            $processCommand = array_merge([$command], $args);
        }

        $descriptors = [
            0 => ['pipe', 'r'],
            1 => ['pipe', 'w'],
            2 => ['pipe', 'w'],
        ];

        $spawnError = null;
        $process = @proc_open(
            $processCommand,
            $descriptors,
            $pipes,
            $resolvedRepoRoot
        );

        if (!is_resource($process)) {
            $lastError = error_get_last();
            $spawnError = $lastError['message'] ?? null;
            $status = null;
            $stdout = '';
            $stderr = '';
        } else {
            fclose($pipes[0]);
            $stdout = stream_get_contents($pipes[1]);
            fclose($pipes[1]);
            $stderr = stream_get_contents($pipes[2]);
            fclose($pipes[2]);
            $status = proc_close($process);
        }

        if ($status !== 0) {
            $details = trim($stderr)
                ?: trim($stdout)
                ?: $spawnError
                ?: 'unknown formatter failure';

            throw new RuntimeException("failed to format generated {$errorLabel}: {$details}");
        }

        $formatted = file_get_contents($tempOutputPath);
        if ($formatted === false) {
            throw new RuntimeException('Unable to read formatted output file');
        }

        return $formatted;
    } finally {
        if (is_dir($tempDir)) {
            $items = new RecursiveIteratorIterator(
                new RecursiveDirectoryIterator($tempDir, FilesystemIterator::SKIP_DOTS),
                RecursiveIteratorIterator::CHILD_FIRST
            );

            foreach ($items as $item) {
                if ($item->isDir()) {
                    @rmdir($item->getPathname());
                } else {
                    @unlink($item->getPathname());
                }
            }

            @rmdir($tempDir);
        }
    }
}
