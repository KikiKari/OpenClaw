<?php
// abstraction-provenance: {"artifact_sha256": "68e6b9e2abf61e72b1b2514967414cb8de85fa722fee62540a4a7956940a215a", "source_sha256": "51ab4d0a9d189c9eda9b410805bf753ea3df4406b70d58c8757e52b4551325b6", "target_language": "php"}
// docs-sync-publish.mjs — portiert nach php
// Quelle: javascript, workspace@local:skills/github-clones/openclaw/scripts/docs-sync-publish.mjs
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
$HERE = __DIR__;
$ROOT = dirname($HERE);
$SOURCE_DOCS_DIR = $ROOT . DIRECTORY_SEPARATOR . 'docs';
$SOURCE_CONFIG_PATH = $SOURCE_DOCS_DIR . DIRECTORY_SEPARATOR . 'docs.json';

$GENERATED_LOCALES = [
    [
        'language' => 'zh-Hans',
        'dir' => 'zh-CN',
        'navFile' => 'zh-Hans-navigation.json',
        'tmFile' => 'zh-CN.tm.jsonl',
        'navMode' => 'overlay',
    ],
    [
        'language' => 'ja',
        'dir' => 'ja-JP',
        'navFile' => 'ja-navigation.json',
        'tmFile' => 'ja-JP.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'es',
        'dir' => 'es',
        'navFile' => 'es-navigation.json',
        'tmFile' => 'es.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'pt-BR',
        'dir' => 'pt-BR',
        'navFile' => 'pt-BR-navigation.json',
        'tmFile' => 'pt-BR.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'ko',
        'dir' => 'ko',
        'navFile' => 'ko-navigation.json',
        'tmFile' => 'ko.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'de',
        'dir' => 'de',
        'navFile' => 'de-navigation.json',
        'tmFile' => 'de.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'fr',
        'dir' => 'fr',
        'navFile' => 'fr-navigation.json',
        'tmFile' => 'fr.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'ar',
        'dir' => 'ar',
        'navFile' => 'ar-navigation.json',
        'tmFile' => 'ar.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'it',
        'dir' => 'it',
        'navFile' => 'it-navigation.json',
        'tmFile' => 'it.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'tr',
        'dir' => 'tr',
        'navFile' => 'tr-navigation.json',
        'tmFile' => 'tr.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'uk',
        'dir' => 'uk',
        'navFile' => 'uk-navigation.json',
        'tmFile' => 'uk.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'id',
        'dir' => 'id',
        'navFile' => 'id-navigation.json',
        'tmFile' => 'id.tm.jsonl',
        'navMode' => 'clone-en',
    ],
    [
        'language' => 'pl',
        'dir' => 'pl',
        'navFile' => 'pl-navigation.json',
        'tmFile' => 'pl.tm.jsonl',
        'navMode' => 'clone-en',
    ],
];

function parseArgs(array $argv): array
{
    $args = [
        'target' => '',
        'sourceRepo' => '',
        'sourceSha' => '',
    ];

    for ($index = 0; $index < count($argv); $index++) {
        $part = $argv[$index];
        switch ($part) {
            case '--target':
                $args['target'] = $argv[$index + 1] ?? '';
                $index++;
                break;
            case '--source-repo':
                $args['sourceRepo'] = $argv[$index + 1] ?? '';
                $index++;
                break;
            case '--source-sha':
                $args['sourceSha'] = $argv[$index + 1] ?? '';
                $index++;
                break;
            default:
                throw new RuntimeException("unknown arg: {$part}");
        }
    }

    if (!$args['target']) {
        throw new RuntimeException('missing --target');
    }

    return $args;
}

function resolvePath(string $path, string $base): string
{
    if ($path !== '' && $path[0] === DIRECTORY_SEPARATOR) {
        $combined = $path;
    } else {
        $combined = $base . DIRECTORY_SEPARATOR . $path;
    }

    $parts = [];
    foreach (explode(DIRECTORY_SEPARATOR, $combined) as $part) {
        if ($part === '' || $part === '.') {
            continue;
        }
        if ($part === '..') {
            if (count($parts) > 0) {
                array_pop($parts);
            }
        } else {
            $parts[] = $part;
        }
    }

    return DIRECTORY_SEPARATOR . implode(DIRECTORY_SEPARATOR, $parts);
}

function runCommand(string $command, array $args, string $cwd): void
{
    $process = proc_open(
        array_merge([$command], $args),
        [
            0 => STDIN,
            1 => STDOUT,
            2 => STDERR,
        ],
        $pipes,
        $cwd
    );

    if (!is_resource($process)) {
        throw new RuntimeException("failed to start command: {$command}");
    }

    $status = proc_close($process);
    if ($status !== 0) {
        throw new RuntimeException("command failed with exit code {$status}: {$command}");
    }
}

function ensureDir(string $dirPath): void
{
    if (!is_dir($dirPath) && !mkdir($dirPath, 0777, true) && !is_dir($dirPath)) {
        throw new RuntimeException("failed to create directory: {$dirPath}");
    }
}

function readJson(string $filePath)
{
    $contents = file_get_contents($filePath);
    if ($contents === false) {
        throw new RuntimeException("failed to read file: {$filePath}");
    }

    return json_decode($contents, false, 512, JSON_THROW_ON_ERROR);
}

function writeJson(string $filePath, $value): void
{
    ensureDir(dirname($filePath));

    $json = json_encode(
        $value,
        JSON_PRETTY_PRINT | JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR
    );
    $json = preg_replace_callback(
        '/^( +)/m',
        static fn(array $match): string => str_repeat(' ', intdiv(strlen($match[1]), 2)),
        $json
    );

    if (file_put_contents($filePath, $json . "\n") === false) {
        throw new RuntimeException("failed to write file: {$filePath}");
    }
}

function prefixLocalePage($entry, string $localeDir)
{
    if (is_string($entry)) {
        return $localeDir . '/' . $entry;
    }
    if (is_array($entry)) {
        return array_map(
            static fn($item) => prefixLocalePage($item, $localeDir),
            $entry
        );
    }
    if ($entry === null || (!is_object($entry) && !is_array($entry))) {
        return $entry;
    }

    $clone = clone $entry;
    if (isset($clone->page) && is_string($clone->page)) {
        $clone->page = $localeDir . '/' . $clone->page;
    }
    if (isset($clone->pages) && is_array($clone->pages)) {
        $clone->pages = array_map(
            static fn($item) => prefixLocalePage($item, $localeDir),
            $clone->pages
        );
    }

    return $clone;
}

function jsTruthy($value): bool
{
    if ($value === null || $value === false || $value === 0 || $value === 0.0 || $value === '') {
        return false;
    }
    return true;
}

function cloneEnglishLanguageNav($englishNav, array $locale)
{
    if (!jsTruthy($englishNav)) {
        throw new RuntimeException('docs/docs.json is missing navigation.languages.en');
    }

    $clone = clone $englishNav;
    $clone->language = $locale['language'];

    if (isset($englishNav->tabs) && is_array($englishNav->tabs)) {
        $clone->tabs = array_map(
            static function ($tab) use ($locale) {
                $tabClone = clone $tab;

                if (isset($tab->pages) && is_array($tab->pages)) {
                    $tabClone->pages = array_map(
                        static fn($entry) => prefixLocalePage($entry, $locale['dir']),
                        $tab->pages
                    );
                }

                if (isset($tab->groups) && is_array($tab->groups)) {
                    $tabClone->groups = array_map(
                        static function ($group) use ($locale) {
                            $groupClone = clone $group;

                            if (isset($group->pages) && is_array($group->pages)) {
                                $groupClone->pages = array_map(
                                    static fn($entry) => prefixLocalePage($entry, $locale['dir']),
                                    $group->pages
                                );
                            }

                            return $groupClone;
                        },
                        $tab->groups
                    );
                }

                return $tabClone;
            },
            $englishNav->tabs
        );
    }

    return $clone;
}

function composeLocaleNav(array $locale, $englishNav, string $sourceDocsDir)
{
    if ($locale['navMode'] === 'clone-en') {
        return cloneEnglishLanguageNav($englishNav, $locale);
    }

    return readJson($sourceDocsDir . DIRECTORY_SEPARATOR . '.i18n' . DIRECTORY_SEPARATOR . $locale['navFile']);
}

function composeDocsConfig(string $sourceConfigPath, string $sourceDocsDir, array $generatedLocales)
{
    $sourceConfig = readJson($sourceConfigPath);
    $languages = null;

    if (is_object($sourceConfig) && isset($sourceConfig->navigation) && is_object($sourceConfig->navigation)) {
        $languages = $sourceConfig->navigation->languages ?? null;
    }

    if (!is_array($languages)) {
        throw new RuntimeException('docs/docs.json is missing navigation.languages');
    }

    $englishNav = null;
    foreach ($languages as $entry) {
        if (is_object($entry) && ($entry->language ?? null) === 'en') {
            $englishNav = $entry;
            break;
        }
    }

    $generatedLanguageSet = array_map(
        static fn(array $entry): string => $entry['language'],
        $generatedLocales
    );

    $withoutGenerated = array_values(array_filter(
        $languages,
        static function ($entry) use ($generatedLanguageSet): bool {
            $language = is_object($entry) ? ($entry->language ?? null) : null;
            return !in_array($language, $generatedLanguageSet, true);
        }
    ));

    $enIndex = -1;
    foreach ($withoutGenerated as $index => $entry) {
        if (is_object($entry) && ($entry->language ?? null) === 'en') {
            $enIndex = $index;
            break;
        }
    }

    $generated = array_map(
        static fn(array $locale) => composeLocaleNav($locale, $englishNav, $sourceDocsDir),
        $generatedLocales
    );

    if ($enIndex === -1) {
        array_push($withoutGenerated, ...$generated);
    } else {
        array_splice($withoutGenerated, $enIndex + 1, 0, $generated);
    }

    $result = clone $sourceConfig;
    $navigation = clone $sourceConfig->navigation;
    $navigation->languages = $withoutGenerated;
    $result->navigation = $navigation;

    return $result;
}

function syncDocsTree(string $targetRoot, string $root, string $sourceDocsDir, string $sourceConfigPath, array $generatedLocales): void
{
    $targetDocsDir = $targetRoot . DIRECTORY_SEPARATOR . 'docs';
    ensureDir($targetDocsDir);

    $localeFilters = [];
    foreach ($generatedLocales as $entry) {
        $localeFilters[] = '--filter';
        $localeFilters[] = 'P ' . $entry['dir'] . '/';
        $localeFilters[] = '--filter';
        $localeFilters[] = 'P .i18n/' . $entry['tmFile'];
        $localeFilters[] = '--exclude';
        $localeFilters[] = $entry['dir'] . '/';
        $localeFilters[] = '--exclude';
        $localeFilters[] = '.i18n/' . $entry['tmFile'];
    }

    $rsyncArgs = array_merge(
        [
            '-a',
            '--delete',
            '--filter',
            'P .i18n/README.md',
            '--exclude',
            '.i18n/README.md',
        ],
        $localeFilters,
        [
            $sourceDocsDir . '/',
            $targetDocsDir . '/',
        ]
    );

    runCommand('rsync', $rsyncArgs, $root);

    foreach ($generatedLocales as $locale) {
        $sourceTmPath = $sourceDocsDir . DIRECTORY_SEPARATOR . '.i18n' . DIRECTORY_SEPARATOR . $locale['tmFile'];
        $targetTmPath = $targetDocsDir . DIRECTORY_SEPARATOR . '.i18n' . DIRECTORY_SEPARATOR . $locale['tmFile'];

        if (!file_exists($targetTmPath) && file_exists($sourceTmPath)) {
            ensureDir(dirname($targetTmPath));
            if (!copy($sourceTmPath, $targetTmPath)) {
                throw new RuntimeException("failed to copy file: {$sourceTmPath}");
            }
        }
    }

    writeJson(
        $targetDocsDir . DIRECTORY_SEPARATOR . 'docs.json',
        composeDocsConfig($sourceConfigPath, $sourceDocsDir, $generatedLocales)
    );
}

function writeSyncMetadata(string $targetRoot, array $args): void
{
    $metadata = new stdClass();
    $metadata->repository = $args['sourceRepo'] ?: '';
    $metadata->sha = $args['sourceSha'] ?: '';
    $metadata->syncedAt = (new DateTimeImmutable('now', new DateTimeZone('UTC')))->format('Y-m-d\TH:i:s.v\Z');

    writeJson(
        $targetRoot . DIRECTORY_SEPARATOR . '.openclaw-sync' . DIRECTORY_SEPARATOR . 'source.json',
        $metadata
    );
}

$args = parseArgs(array_slice($argv, 1));
$targetRoot = resolvePath($args['target'], getcwd());

if (!file_exists($targetRoot)) {
    throw new RuntimeException("target does not exist: {$targetRoot}");
}

syncDocsTree($targetRoot, $ROOT, $SOURCE_DOCS_DIR, $SOURCE_CONFIG_PATH, $GENERATED_LOCALES);
writeSyncMetadata($targetRoot, $args);
