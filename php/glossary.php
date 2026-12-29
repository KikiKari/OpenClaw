<?php
// abstraction-provenance: {"artifact_sha256": "553343c5c72de5e35c3d3d2210c0266190754dc06c553743cc619b069b615cc4", "source_sha256": "969958657b3b071c8b5067af0ac0287ac68f3fbc6c5832a0339555e3a87d3357", "target_language": "php"}
// glossary.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/glossary.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
function LoadGlossary(string $path): ?array
{
    $data = @file_get_contents($path);

    if ($data === false) {
        if (!file_exists($path) && !is_link($path)) {
            return null;
        }

        $error = error_get_last();
        throw new RuntimeException(
            $error !== null ? $error['message'] : 'failed to read glossary file'
        );
    }

    try {
        $decoded = json_decode($data, false, 512, JSON_THROW_ON_ERROR);
    } catch (JsonException $error) {
        throw new RuntimeException('glossary parse failed: ' . $error->getMessage(), 0, $error);
    }

    if ($decoded === null) {
        return null;
    }

    if (!is_array($decoded)) {
        throw new RuntimeException('glossary parse failed: expected a JSON array');
    }

    $entries = [];

    foreach ($decoded as $item) {
        if ($item === null) {
            $entries[] = ['source' => '', 'target' => ''];
            continue;
        }

        if (!$item instanceof stdClass) {
            throw new RuntimeException('glossary parse failed: expected a JSON object for glossary entry');
        }

        $entry = ['source' => '', 'target' => ''];

        foreach (get_object_vars($item) as $key => $value) {
            $field = strtolower($key);

            if ($field !== 'source' && $field !== 'target') {
                continue;
            }

            if ($value === null) {
                continue;
            }

            if (!is_string($value)) {
                throw new RuntimeException(
                    'glossary parse failed: expected a string for field "' . $field . '"'
                );
            }

            $entry[$field] = $value;
        }

        $entries[] = $entry;
    }

    return $entries;
}
