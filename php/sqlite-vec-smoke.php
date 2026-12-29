<?php
// abstraction-provenance: {"artifact_sha256": "98e50f673446784968647915579d4aff9bd8df78212bcd256f06b8d24842d704", "source_sha256": "8ec3d801d0245c44e6cd926baa89388c6e541d4fa4c4caa70ff0c0c94f6369d9", "target_language": "php"}
// sqlite-vec-smoke.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/sqlite-vec-smoke.mjs
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function vec(array $values): string
{
    return pack('f*', ...$values);
}

function getLoadablePath(): string
{
    $configuredPath = getenv('SQLITE_VEC_EXTENSION');
    if ($configuredPath !== false && $configuredPath !== '') {
        return $configuredPath;
    }

    $extension = PHP_OS_FAMILY === 'Windows'
        ? 'dll'
        : (PHP_OS_FAMILY === 'Darwin' ? 'dylib' : 'so');

    $architecture = strtolower(php_uname('m'));
    $platformArchitecture = [
        'x86_64' => 'x64',
        'amd64' => 'x64',
        'aarch64' => 'arm64',
        'arm64' => 'arm64',
    ][$architecture] ?? $architecture;

    $platform = PHP_OS_FAMILY === 'Windows'
        ? 'win32'
        : (PHP_OS_FAMILY === 'Darwin' ? 'darwin' : 'linux');

    $searchDirectories = [
        __DIR__ . '/node_modules',
        dirname(__DIR__) . '/node_modules',
    ];

    foreach ($searchDirectories as $directory) {
        foreach (glob($directory . '/sqlite-vec-*/vec0.' . $extension) ?: [] as $path) {
            return $path;
        }

        $packagePath = $directory . '/sqlite-vec/vec0.' . $extension;
        if (is_file($packagePath)) {
            return $packagePath;
        }
    }

    return __DIR__ . '/node_modules/sqlite-vec-' . $platform . '-' . $platformArchitecture
        . '/vec0.' . $extension;
}

function formatErrorMessage(Throwable $error): string
{
    return $error->getMessage();
}

$db = new SQLite3(':memory:');

try {
    $db->enableLoadExtension(true);
    $db->loadExtension(getLoadablePath());
} catch (Throwable $error) {
    fwrite(STDERR, "sqlite-vec load failed:\n");
    fwrite(STDERR, formatErrorMessage($error) . "\n");
    fwrite(STDERR, "expected extension path: " . getLoadablePath() . "\n");
    exit(1);
}

$db->exec("
  CREATE VIRTUAL TABLE v USING vec0(
    id TEXT PRIMARY KEY,
    embedding FLOAT[4]
  );
");

$insert = $db->prepare('INSERT INTO v (id, embedding) VALUES (?, ?)');
$insert->bindValue(1, 'a', SQLITE3_TEXT);
$insert->bindValue(2, vec([1, 0, 0, 0]), SQLITE3_BLOB);
$insert->execute();

$insert->reset();
$insert->clear();
$insert->bindValue(1, 'b', SQLITE3_TEXT);
$insert->bindValue(2, vec([0, 1, 0, 0]), SQLITE3_BLOB);
$insert->execute();

$insert->reset();
$insert->clear();
$insert->bindValue(1, 'c', SQLITE3_TEXT);
$insert->bindValue(2, vec([0.2, 0.2, 0, 0]), SQLITE3_BLOB);
$insert->execute();

$query = vec([1, 0, 0, 0]);
$statement = $db->prepare(
    'SELECT id, vec_distance_cosine(embedding, ?) AS dist FROM v ORDER BY dist ASC'
);
$statement->bindValue(1, $query, SQLITE3_BLOB);

$result = $statement->execute();
$rows = [];

while ($row = $result->fetchArray(SQLITE3_ASSOC)) {
    $rows[] = $row;
}

echo "sqlite-vec ok\n";
echo json_encode($rows, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE) . "\n";
