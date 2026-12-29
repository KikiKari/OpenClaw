<?php
// abstraction-provenance: {"artifact_sha256": "543ef8ba3babfdd40013c68e4f5f6421df9fb0be5589109140943e608f50069e", "source_sha256": "35076a5fe68683dcad28e14e21a10a4541844cfd8db1b67abfe35c6d94bf126b", "target_language": "php"}
// order.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/order.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function orderPathClean(string $path): string
{
    $isWindows = DIRECTORY_SEPARATOR === '\\';

    if ($isWindows) {
        $path = str_replace('/', '\\', $path);
        $absolute = preg_match('/^(?:[A-Za-z]:\\\\|\\\\\\\\|\\\\)/', $path) === 1;
        $volume = '';
        if (preg_match('/^[A-Za-z]:/', $path, $matches) === 1) {
            $volume = $matches[0];
            $path = substr($path, 2);
            $absolute = str_starts_with($path, '\\');
        }
        $separator = '\\';
    } else {
        $absolute = str_starts_with($path, '/');
        $volume = '';
        $separator = '/';
    }

    $parts = preg_split('/' . preg_quote($separator, '/') . '+/', $path, -1, PREG_SPLIT_NO_EMPTY);
    $clean = [];

    foreach ($parts as $part) {
        if ($part === '.') {
            continue;
        }
        if ($part === '..') {
            if ($clean !== [] && end($clean) !== '..') {
                array_pop($clean);
            } elseif (!$absolute) {
                $clean[] = '..';
            }
            continue;
        }
        $clean[] = $part;
    }

    $result = implode($separator, $clean);
    if ($absolute) {
        $result = $separator . $result;
    }
    if ($volume !== '') {
        $result = $volume . $result;
    }

    if ($result === '') {
        return $absolute ? $separator : '.';
    }

    return $result;
}

function orderPathIsAbsolute(string $path): bool
{
    if (DIRECTORY_SEPARATOR === '\\') {
        return preg_match('/^(?:[A-Za-z]:\\\\|\\\\\\\\|\\\\)/', str_replace('/', '\\', $path)) === 1;
    }

    return str_starts_with($path, '/');
}

function orderPathRelative(string $base, string $target): string
{
    $isWindows = DIRECTORY_SEPARATOR === '\\';
    $base = orderPathClean($base);
    $target = orderPathClean($target);

    if (orderPathIsAbsolute($base) !== orderPathIsAbsolute($target)) {
        throw new RuntimeException('base and target paths must both be absolute or both be relative');
    }

    if ($isWindows) {
        $baseVolume = '';
        $targetVolume = '';
        if (preg_match('/^[A-Za-z]:/', $base, $matches) === 1) {
            $baseVolume = strtolower($matches[0]);
        }
        if (preg_match('/^[A-Za-z]:/', $target, $matches) === 1) {
            $targetVolume = strtolower($matches[0]);
        }
        if ($baseVolume !== $targetVolume) {
            throw new RuntimeException('paths are on different volumes');
        }
        $base = preg_replace('/^[A-Za-z]:/', '', $base);
        $target = preg_replace('/^[A-Za-z]:/', '', $target);
    }

    $separator = DIRECTORY_SEPARATOR;
    $baseParts = array_values(array_filter(explode($separator, $base), static fn($part) => $part !== ''));
    $targetParts = array_values(array_filter(explode($separator, $target), static fn($part) => $part !== ''));

    $common = 0;
    $limit = min(count($baseParts), count($targetParts));
    while ($common < $limit) {
        $equal = $isWindows
            ? strcasecmp($baseParts[$common], $targetParts[$common]) === 0
            : $baseParts[$common] === $targetParts[$common];
        if (!$equal) {
            break;
        }
        $common++;
    }

    $relative = array_fill(0, count($baseParts) - $common, '..');
    $relative = array_merge($relative, array_slice($targetParts, $common));

    return $relative === [] ? '.' : implode($separator, $relative);
}

function orderFiles(string $docsRoot, array $files): array
{
    $entries = [];

    try {
        foreach ($files as $file) {
            $file = (string) $file;
            if (orderPathIsAbsolute($file)) {
                $absolute = orderPathClean($file);
            } else {
                $cwd = getcwd();
                if ($cwd === false) {
                    throw new RuntimeException('could not determine current working directory');
                }
                $absolute = orderPathClean($cwd . DIRECTORY_SEPARATOR . $file);
            }

            try {
                $relative = orderPathRelative($docsRoot, $absolute);
            } catch (Throwable $error) {
                $relative = $absolute;
            }

            $entries[] = ['path' => $file, 'rel' => $relative];
        }
    } catch (Throwable $error) {
        return [null, $error];
    }

    if ($entries === []) {
        return [null, null];
    }

    usort($entries, static fn($a, $b) => strcmp($a['rel'], $b['rel']));

    $ordered = [];
    foreach ($entries as $entry) {
        $ordered[] = $entry['path'];
    }

    return [$ordered, null];
}
