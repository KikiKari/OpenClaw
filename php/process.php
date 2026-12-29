<?php
// abstraction-provenance: {"artifact_sha256": "8b3f870b2d48060f9436389c1c544104bb97b34d90d0612ec0bf701f76619393", "source_sha256": "d00d873eeab51d166892e3bc7f2dd08b6f535b2c11988d1bb7bc0c123b76e82d", "target_language": "php"}
// process.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/process.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function processFile($ctx, $translator, $tm, string $docsRoot, string $filePath, string $srcLang, string $tgtLang): array
{
    try {
        $resolved = resolveDocsPath($docsRoot, $filePath);
        if (!is_array($resolved) || count($resolved) < 2) {
            throw new RuntimeException('resolveDocsPath returned an invalid result');
        }

        if (count($resolved) >= 3 && $resolved[2] !== null) {
            throw $resolved[2] instanceof Throwable
                ? $resolved[2]
                : new RuntimeException((string) $resolved[2]);
        }

        [$absPath, $relPath] = $resolved;

        $content = @file_get_contents($absPath);
        if ($content === false) {
            throw new RuntimeException("failed to read file: {$absPath}");
        }

        [$frontMatter, $body] = splitFrontMatter($content);
        $frontData = [];

        if ($frontMatter !== '') {
            try {
                $frontData = processYamlParse($frontMatter);
            } catch (Throwable $e) {
                throw new RuntimeException("frontmatter parse failed for {$relPath}: {$e->getMessage()}", 0, $e);
            }
        }

        translateFrontMatter($ctx, $translator, $tm, $frontData, $relPath, $srcLang, $tgtLang);

        $body = translateHTMLBlocks($ctx, $translator, $body, $srcLang, $tgtLang);

        $segments = extractSegments($body, $relPath);
        $namespace = cacheNamespace();

        foreach ($segments as $i => &$segment) {
            $segmentId = processGet($segment, 'SegmentID');
            $textHash = processGet($segment, 'TextHash');
            $text = processGet($segment, 'Text');
            $cacheKey = cacheKey($namespace, $srcLang, $tgtLang, $segmentId, $textHash);
            processSet($segment, 'CacheKey', $cacheKey);

            [$entry, $found] = processTmGet($tm, $cacheKey);
            if ($found) {
                processSet($segment, 'Translated', processGet($entry, 'Translated'));
                continue;
            }

            try {
                $translated = $translator->Translate($ctx, $text, $srcLang, $tgtLang);
            } catch (Throwable $e) {
                throw new RuntimeException("translate failed ({$relPath}): {$e->getMessage()}", 0, $e);
            }

            processSet($segment, 'Translated', $translated);

            $tmEntry = [
                'CacheKey' => $cacheKey,
                'SegmentID' => $segmentId,
                'SourcePath' => $relPath,
                'TextHash' => $textHash,
                'Text' => $text,
                'Translated' => $translated,
                'Provider' => docsPiProvider(),
                'Model' => docsPiModel(),
                'SrcLang' => $srcLang,
                'TgtLang' => $tgtLang,
                'UpdatedAt' => gmdate('Y-m-d\TH:i:s\Z'),
            ];
            $tm->Put($tmEntry);
        }
        unset($segment);

        $translatedBody = applyTranslations($body, $segments);
        $updatedFront = encodeFrontMatter($frontData, $relPath, $content);

        $outputPath = rtrim($docsRoot, DIRECTORY_SEPARATOR)
            . DIRECTORY_SEPARATOR . $tgtLang
            . DIRECTORY_SEPARATOR . $relPath;

        $outputDir = dirname($outputPath);
        if (!is_dir($outputDir) && !@mkdir($outputDir, 0755, true) && !is_dir($outputDir)) {
            throw new RuntimeException("failed to create directory: {$outputDir}");
        }

        $output = $updatedFront . $translatedBody;
        if (@file_put_contents($outputPath, $output) === false) {
            throw new RuntimeException("failed to write file: {$outputPath}");
        }

        return [false, $outputPath, null];
    } catch (Throwable $e) {
        return [false, '', $e];
    }
}

function splitFrontMatter(string $content): array
{
    if (!str_starts_with($content, '---')) {
        return ['', $content];
    }

    $lines = explode("\n", $content);
    if (count($lines) < 2) {
        return ['', $content];
    }

    $endIndex = -1;
    for ($i = 1, $count = count($lines); $i < $count; $i++) {
        if (trim($lines[$i]) === '---') {
            $endIndex = $i;
            break;
        }
    }

    if ($endIndex === -1) {
        return ['', $content];
    }

    $front = implode("\n", array_slice($lines, 1, $endIndex - 1));
    $body = implode("\n", array_slice($lines, $endIndex + 1));

    if (str_starts_with($body, "\n")) {
        $body = substr($body, 1);
    }

    return [$front, $body];
}

function encodeFrontMatter(array &$frontData, string $relPath, string $source): string
{
    $frontData['x-i18n'] = [
        'source_path' => $relPath,
        'source_hash' => hashBytes($source),
        'provider' => docsPiProvider(),
        'model' => docsPiModel(),
        'workflow' => $GLOBALS['workflowVersion'],
        'generated_at' => gmdate('Y-m-d\TH:i:s\Z'),
    ];

    $encoded = processYamlDump($frontData);
    return "---\n{$encoded}---\n\n";
}

function translateFrontMatter($ctx, $translator, $tm, array &$data, string $relPath, string $srcLang, string $tgtLang): void
{
    if (count($data) === 0) {
        return;
    }

    if (isset($data['summary']) && is_string($data['summary'])) {
        $summary = $data['summary'];
        if (docsI18nVerboseLogs()) {
            error_log(sprintf(
                'docs-i18n: frontmatter start %s field=summary bytes=%d',
                $relPath,
                strlen($summary)
            ));
        }

        $translated = translateSnippet(
            $ctx,
            $translator,
            $tm,
            $relPath . ':frontmatter:summary',
            $summary,
            $srcLang,
            $tgtLang
        );

        if (docsI18nVerboseLogs()) {
            error_log(sprintf(
                'docs-i18n: frontmatter done %s field=summary out_bytes=%d',
                $relPath,
                strlen($translated)
            ));
        }
        $data['summary'] = $translated;
    }

    if (isset($data['title']) && is_string($data['title'])) {
        $title = $data['title'];
        if (docsI18nVerboseLogs()) {
            error_log(sprintf(
                'docs-i18n: frontmatter start %s field=title bytes=%d',
                $relPath,
                strlen($title)
            ));
        }

        $translated = translateSnippet(
            $ctx,
            $translator,
            $tm,
            $relPath . ':frontmatter:title',
            $title,
            $srcLang,
            $tgtLang
        );

        if (docsI18nVerboseLogs()) {
            error_log(sprintf(
                'docs-i18n: frontmatter done %s field=title out_bytes=%d',
                $relPath,
                strlen($translated)
            ));
        }
        $data['title'] = $translated;
    }

    if (isset($data['read_when']) && is_array($data['read_when'])) {
        $translatedItems = [];
        foreach ($data['read_when'] as $idx => $item) {
            if (!is_string($item)) {
                $translatedItems[] = $item;
                continue;
            }

            if (docsI18nVerboseLogs()) {
                error_log(sprintf(
                    'docs-i18n: frontmatter start %s field=read_when[%d] bytes=%d',
                    $relPath,
                    $idx,
                    strlen($item)
                ));
            }

            $value = translateSnippet(
                $ctx,
                $translator,
                $tm,
                sprintf('%s:frontmatter:read_when:%d', $relPath, $idx),
                $item,
                $srcLang,
                $tgtLang
            );

            if (docsI18nVerboseLogs()) {
                error_log(sprintf(
                    'docs-i18n: frontmatter done %s field=read_when[%d] out_bytes=%d',
                    $relPath,
                    $idx,
                    strlen($value)
                ));
            }

            $translatedItems[] = $value;
        }
        $data['read_when'] = $translatedItems;
    }
}

function docsI18nVerboseLogs(): bool
{
    $value = trim((string) getenv('OPENCLAW_DOCS_I18N_VERBOSE_LOGS'));
    if ($value === '') {
        return false;
    }

    return in_array(strtolower($value), ['1', 'true', 'yes', 'on', 'debug', 'verbose'], true);
}

function translateSnippet($ctx, $translator, $tm, string $segmentID, string $textValue, string $srcLang, string $tgtLang): string
{
    if (trim($textValue) === '') {
        return $textValue;
    }

    $namespace = cacheNamespace();
    $textHash = hashText($textValue);
    $cacheKey = cacheKey($namespace, $srcLang, $tgtLang, $segmentID, $textHash);
    [$entry, $found] = processTmGet($tm, $cacheKey);

    if ($found) {
        return processGet($entry, 'Translated');
    }

    $translated = $translator->Translate($ctx, $textValue, $srcLang, $tgtLang);
    $shouldCache = true;

    try {
        validateFrontmatterScalarTranslation($textValue, $translated);
    } catch (Throwable $validationError) {
        error_log(sprintf(
            'docs-i18n: frontmatter fallback %s reason=%s',
            $segmentID,
            $validationError->getMessage()
        ));
        $translated = $textValue;
        $shouldCache = false;
    }

    $entry = [
        'CacheKey' => $cacheKey,
        'SegmentID' => $segmentID,
        'SourcePath' => $segmentID,
        'TextHash' => $textHash,
        'Text' => $textValue,
        'Translated' => $translated,
        'Provider' => docsPiProvider(),
        'Model' => docsPiModel(),
        'SrcLang' => $srcLang,
        'TgtLang' => $tgtLang,
        'UpdatedAt' => gmdate('Y-m-d\TH:i:s\Z'),
    ];

    if ($shouldCache) {
        $tm->Put($entry);
    }

    return $translated;
}

function validateFrontmatterScalarTranslation(string $source, string $translated): void
{
    $trimmed = trim($translated);
    if ($trimmed === '') {
        throw new RuntimeException('empty translation');
    }

    $lower = strtolower($trimmed);
    foreach (['<frontmatter>', '</frontmatter>', '<body>', '</body>'] as $tag) {
        if (str_contains($lower, $tag)) {
            throw new RuntimeException('tagged document wrapper detected');
        }
    }

    if (str_contains($trimmed, '[[[FM_')) {
        throw new RuntimeException('frontmatter marker leaked into scalar translation');
    }

    if (str_contains($trimmed, "\n---\n") || str_starts_with($trimmed, "---\n")) {
        throw new RuntimeException('yaml document boundary detected');
    }

    if (!str_contains($source, "\n") && substr_count($trimmed, "\n") >= 3) {
        throw new RuntimeException('unexpected multiline expansion');
    }

    $sourceLen = strlen(trim($source));
    $translatedLen = strlen($trimmed);
    if ($sourceLen > 0) {
        $limit = max($sourceLen * 8 + 256, 512);
        if ($translatedLen > $limit) {
            throw new RuntimeException(
                sprintf('unexpected size expansion source=%d translated=%d', $sourceLen, $translatedLen)
            );
        }
    }

    foreach (['title:', 'summary:', 'read_when:'] as $key) {
        if (str_contains($lower, "\n" . $key) || str_starts_with($lower, $key)) {
            throw new RuntimeException('frontmatter key leaked into scalar translation');
        }
    }
}

function processYamlParse(string $yaml): array
{
    if (class_exists(\Symfony\Component\Yaml\Yaml::class)) {
        $parsed = \Symfony\Component\Yaml\Yaml::parse($yaml);
    } elseif (function_exists('yaml_parse')) {
        $parsed = yaml_parse($yaml);
    } else {
        throw new RuntimeException('YAML support requires Symfony YAML or the PHP YAML extension');
    }

    if ($parsed === null) {
        return [];
    }
    if (!is_array($parsed)) {
        throw new RuntimeException('frontmatter must be a YAML mapping');
    }

    return $parsed;
}

function processYamlDump(array $data): string
{
    if (class_exists(\Symfony\Component\Yaml\Yaml::class)) {
        return \Symfony\Component\Yaml\Yaml::dump($data, 4, 2);
    }
    if (function_exists('yaml_emit')) {
        $encoded = yaml_emit($data);
        if ($encoded === false) {
            throw new RuntimeException('failed to encode YAML frontmatter');
        }
        return $encoded;
    }

    throw new RuntimeException('YAML support requires Symfony YAML or the PHP YAML extension');
}

function processTmGet($tm, string $cacheKey): array
{
    $result = $tm->Get($cacheKey);

    if (is_array($result) && array_key_exists('entry', $result) && array_key_exists('ok', $result)) {
        return [$result['entry'], (bool) $result['ok']];
    }

    if (is_array($result) && array_is_list($result) && count($result) === 2 && is_bool($result[1])) {
        return [$result[0], $result[1]];
    }

    return [$result, $result !== null && $result !== false];
}

function processGet($value, string $key)
{
    if (is_array($value)) {
        if (array_key_exists($key, $value)) {
            return $value[$key];
        }
        $snakeKey = strtolower(preg_replace('/(?<!^)[A-Z]/', '_$0', $key));
        return $value[$snakeKey] ?? null;
    }

    if (is_object($value)) {
        if (isset($value->{$key}) || property_exists($value, $key)) {
            return $value->{$key};
        }
        $snakeKey = strtolower(preg_replace('/(?<!^)[A-Z]/', '_$0', $key));
        if (isset($value->{$snakeKey}) || property_exists($value, $snakeKey)) {
            return $value->{$snakeKey};
        }
    }

    return null;
}

function processSet(&$value, string $key, $newValue): void
{
    if (is_array($value)) {
        $value[$key] = $newValue;
        return;
    }

    if (is_object($value)) {
        $value->{$key} = $newValue;
        return;
    }

    throw new RuntimeException("cannot set {$key} on segment");
}
