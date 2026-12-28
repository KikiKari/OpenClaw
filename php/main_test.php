<?php
// abstraction-provenance: {"artifact_sha256": "6567c1fce7b3362d19e3327c2be6fe8bb25a9beb31da8e6b69efce55d8ba8399", "source_sha256": "a7aad3d225c9822a1af6e0cc0747d28a0ab5a439b2524d94342e5456926d2936", "target_language": "php"}
// main_test.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/main_test.go
// Erzeugt: 2026-12-28 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

require_once __DIR__ . '/main.php';

use PHPUnit\Framework\TestCase;

final class FakeDocsTranslator implements DocsTranslator
{
    public function translate(string $text, string $sourceLang, string $targetLang): string
    {
        return $text;
    }

    public function translateRaw(string $text, string $sourceLang, string $targetLang): string
    {
        // Keep the fake translator deterministic so this test exercises the
        // docs-i18n pipeline wiring and final link relocalization, not model output.
        return str_replace(
            ['Gateway', 'See '],
            ['网关', '参见 '],
            $text
        );
    }

    public function close(): void
    {
    }
}

final class InvalidFrontmatterTranslator implements DocsTranslator
{
    public function translate(string $text, string $sourceLang, string $targetLang): string
    {
        return "<body>\n{$text}\n</body>\n";
    }

    public function translateRaw(string $text, string $sourceLang, string $targetLang): string
    {
        return $text;
    }

    public function close(): void
    {
    }
}

/**
 * Translations-Factory, die den deterministischen Fake-Translator liefert.
 */
function fakeDocsTranslatorFactory(string $sourceLang, string $targetLang, array $glossary, string $thinking): DocsTranslator
{
    return new FakeDocsTranslator();
}

final class MainTest extends TestCase
{
    private array $tempDirs = [];

    protected function tearDown(): void
    {
        foreach ($this->tempDirs as $dir) {
            self::removeDirectoryRecursive($dir);
        }
        $this->tempDirs = [];
    }

    public function testRunDocsI18NRewritesFinalLocalizedPageLinks(): void
    {
        $docsRoot = $this->tempDir();
        $this->writeFile(
            self::joinPath($docsRoot, '.i18n', 'glossary.zh-CN.json'),
            '[]'
        );
        $this->writeFile(self::joinPath($docsRoot, 'docs.json'), '{"redirects":[]}');
        $this->writeFile(
            self::joinPath($docsRoot, 'gateway', 'index.md'),
            implode("\n", [
                '---',
                'title: Gateway',
                '---',
                '',
                'See [Troubleshooting](/gateway/troubleshooting).',
                '',
                'See [Example provider](/providers/example-provider).',
            ])
        );
        $this->writeFile(self::joinPath($docsRoot, 'gateway', 'troubleshooting.md'), "# Troubleshooting\n");
        $this->writeFile(self::joinPath($docsRoot, 'providers', 'example-provider.md'), "# Example provider\n");
        $this->writeFile(self::joinPath($docsRoot, 'zh-CN', 'gateway', 'troubleshooting.md'), "# 故障排除\n");
        $this->writeFile(self::joinPath($docsRoot, 'zh-CN', 'providers', 'example-provider.md'), "# 示例 provider\n");

        // This is the higher-level regression for the bug fixed in this PR:
        // if the pipeline stops wiring postprocess through the main flow, the final
        // localized output page will keep stale English-root links and this test fails.
        $config = new RunConfig();
        $config->targetLang = 'zh-CN';
        $config->sourceLang = 'en';
        $config->docsRoot = $docsRoot;
        $config->mode = 'doc';
        $config->thinking = 'high';
        $config->overwrite = true;
        $config->parallel = 1;

        try {
            runDocsI18N(
                $config,
                [self::joinPath($docsRoot, 'gateway', 'index.md')],
                'fakeDocsTranslatorFactory'
            );
        } catch (Throwable $e) {
            $this->fail(sprintf('runDocsI18N failed: %s', $e->getMessage()));
        }

        $got = $this->mustReadFile(self::joinPath($docsRoot, 'zh-CN', 'gateway', 'index.md'));
        $expected = [
            '参见 [Troubleshooting](/zh-CN/gateway/troubleshooting).',
            '参见 [Example provider](/zh-CN/providers/example-provider).',
        ];
        foreach ($expected as $want) {
            $this->assertTrue(
                self::containsLine($got, $want),
                sprintf("expected final localized page link %s in output:\n%s", var_export($want, true), $got)
            );
        }
    }

    public function testTranslateSnippetDoesNotCacheFallbackToSource(): void
    {
        $tm = new TranslationMemory();
        $source = 'Gateway';

        $translated = translateSnippet(
            new InvalidFrontmatterTranslator(),
            $tm,
            'gateway/index.md:frontmatter:title',
            $source,
            'en',
            'zh-CN'
        );
        $this->assertSame($source, $translated, 'expected fallback to source text');

        $cacheKey = cacheKey(
            cacheNamespace(),
            'en',
            'zh-CN',
            'gateway/index.md:frontmatter:title',
            hashText($source)
        );
        $this->assertNull($tm->get($cacheKey), 'expected fallback translation not to be cached');
    }

    private function tempDir(): string
    {
        $dir = self::joinPath(sys_get_temp_dir(), 'docs_i18n_test_' . uniqid('', true));
        if (!is_dir($dir) && !mkdir($dir, 0777, true)) {
            $this->fail(sprintf('failed to create temp dir %s', $dir));
        }
        $this->tempDirs[] = $dir;

        return $dir;
    }

    private static function joinPath(string ...$parts): string
    {
        $joined = implode('/', $parts);
        if (DIRECTORY_SEPARATOR !== '/') {
            $joined = str_replace('/', DIRECTORY_SEPARATOR, $joined);
        }

        return rtrim($joined, DIRECTORY_SEPARATOR);
    }

    private function writeFile(string $path, string $content): void
    {
        $dir = dirname($path);
        if (!is_dir($dir) && !mkdir($dir, 0777, true)) {
            $this->fail(sprintf('failed to create directory %s', $dir));
        }
        if (file_put_contents($path, $content) === false) {
            $this->fail(sprintf('failed to write file %s', $path));
        }
    }

    private function mustReadFile(string $path): string
    {
        $content = file_get_contents($path);
        if ($content === false) {
            $this->fail(sprintf('failed to read file %s', $path));
        }

        return $content;
    }

    private static function containsLine(string $haystack, string $needle): bool
    {
        foreach (explode("\n", $haystack) as $line) {
            if ($line === $needle) {
                return true;
            }
        }

        return false;
    }

    private static function removeDirectoryRecursive(string $dir): void
    {
        if (!is_dir($dir)) {
            return;
        }
        $items = scandir($dir);
        if ($items === false) {
            return;
        }
        foreach ($items as $item) {
            if ($item === '.' || $item === '..') {
                continue;
            }
            $path = $dir . DIRECTORY_SEPARATOR . $item;
            if (is_dir($path)) {
                self::removeDirectoryRecursive($path);
            } else {
                @unlink($path);
            }
        }
        @rmdir($dir);
    }
}
