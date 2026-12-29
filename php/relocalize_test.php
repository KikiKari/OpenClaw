<?php
// abstraction-provenance: {"artifact_sha256": "ae4a62bc628e7f4e2abafbf37ead0ad42602ac8d2a6ec9863b943f1008ec14e6", "source_sha256": "0ea8eb8a8b99710853b26300ab5929582995da3d28a8c027c201b8c2daca6811", "target_language": "php"}
// relocalize_test.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/relocalize_test.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
class TestPostprocessLocalizedDocsFixesStaleLinksAfterLaterPagesExist
{
    public function test(): void
    {
        $docsRoot = sys_get_temp_dir() . '/test_' . uniqid();
        mkdir($docsRoot, 0777, true);

        $this->writeFile($docsRoot . '/docs.json', '{"redirects":[]}');
        $this->writeFile($docsRoot . '/gateway/index.md', "# Gateway\n");
        $this->writeFile($docsRoot . '/gateway/troubleshooting.md', "# Troubleshooting\n");
        $this->writeFile($docsRoot . '/zh-CN/gateway/index.md', $this->stringsJoin(
            "---",
            "title: 网关",
            "x-i18n:",
            "  source_hash: test",
            "---",
            "",
            "See [Troubleshooting](/gateway/troubleshooting)."
        ));
        $this->writeFile($docsRoot . '/zh-CN/gateway/troubleshooting.md', $this->stringsJoin(
            "---",
            "title: 故障排除",
            "x-i18n:",
            "  source_hash: test",
            "---",
            "",
            "# 故障排除"
        ));

        $paths = [
            $docsRoot . '/zh-CN/gateway/index.md',
            $docsRoot . '/zh-CN/gateway/troubleshooting.md',
        ];

        try {
            $this->postprocessLocalizedDocs($docsRoot, 'zh-CN', $paths);
        } catch (\Exception $e) {
            throw new \Exception("postprocessLocalizedDocs failed: " . $e->getMessage());
        }

        $got = $this->mustReadFile($docsRoot . '/zh-CN/gateway/index.md');
        $expectedFrontMatter = "---\ntitle: 网关\nx-i18n:\n  source_hash: test\n---\n\n";
        if (strpos($got, $expectedFrontMatter) === false) {
            throw new \Exception("front matter corrupted after rewrite:\n" . $got);
        }

        $want = "See [Troubleshooting](/zh-CN/gateway/troubleshooting).";
        if (!$this->containsLine($got, $want)) {
            throw new \Exception("expected rewritten localized link \"{$want}\" in output:\n{$got}");
        }

        // Cleanup
        $this->removeDir($docsRoot);
    }

    public function testPostprocessLocalizedDocsRewritesPublishedPageLinksForEachLocale(): void
    {
        $tests = [
            ['name' => 'zh-CN', 'lang' => 'zh-CN', 'title' => '网关', 'wantPrefix' => '/zh-CN'],
            ['name' => 'ja-JP', 'lang' => 'ja-JP', 'title' => 'ゲートウェイ', 'wantPrefix' => '/ja-JP'],
        ];

        foreach ($tests as $tt) {
            $docsRoot = sys_get_temp_dir() . '/test_' . uniqid();
            mkdir($docsRoot, 0777, true);

            $this->writeFile($docsRoot . '/docs.json', '{"redirects":[]}');
            $this->writeFile($docsRoot . '/gateway/index.md', "# Gateway\n");
            $this->writeFile($docsRoot . '/gateway/troubleshooting.md', "# Troubleshooting\n");
            $this->writeFile($docsRoot . '/providers/example-provider.md', "# Example provider\n");
            $this->writeFile($docsRoot . '/' . $tt['lang'] . '/gateway/troubleshooting.md', "# Localized troubleshooting\n");
            $this->writeFile($docsRoot . '/' . $tt['lang'] . '/providers/example-provider.md', "# Localized example provider\n");

            $pagePath = $docsRoot . '/' . $tt['lang'] . '/gateway/index.md';
            $this->writeFile($pagePath, $this->stringsJoin(
                "---",
                "title: " . $tt['title'],
                "x-i18n:",
                "  source_hash: test",
                "---",
                "",
                "See [Troubleshooting](/gateway/troubleshooting).",
                "",
                "See [Example provider](/providers/example-provider).",
                "",
                '<Card href="/gateway/troubleshooting" title="Troubleshooting" />',
                '<Card href="' . $tt['wantPrefix'] . '/providers/example-provider" title="Example provider" />'
            ));

            try {
                $this->postprocessLocalizedDocs($docsRoot, $tt['lang'], [$pagePath]);
            } catch (\Exception $e) {
                throw new \Exception("postprocessLocalizedDocs failed: " . $e->getMessage());
            }

            $got = $this->mustReadFile($pagePath);
            $expectedLinks = [
                "See [Troubleshooting](" . $tt['wantPrefix'] . "/gateway/troubleshooting).",
                "See [Example provider](" . $tt['wantPrefix'] . "/providers/example-provider).",
                '<Card href="' . $tt['wantPrefix'] . '/gateway/troubleshooting" title="Troubleshooting" />',
                '<Card href="' . $tt['wantPrefix'] . '/providers/example-provider" title="Example provider" />',
            ];

            foreach ($expectedLinks as $want) {
                if (!$this->containsLine($got, $want)) {
                    throw new \Exception("expected rewritten link \"{$want}\" in output:\n{$got}");
                }
            }

            // Cleanup
            $this->removeDir($docsRoot);
        }
    }

    public function testPostprocessLocalizedDocsOnlyTouchesScopedFiles(): void
    {
        $docsRoot = sys_get_temp_dir() . '/test_' . uniqid();
        mkdir($docsRoot, 0777, true);

        $this->writeFile($docsRoot . '/docs.json', '{"redirects":[]}');
        $this->writeFile($docsRoot . '/gateway/troubleshooting.md', "# Troubleshooting\n");
        $this->writeFile($docsRoot . '/zh-CN/gateway/troubleshooting.md', "# 故障排除\n");

        $scopedPath = $docsRoot . '/zh-CN/gateway/index.md';
        $unscopedPath = $docsRoot . '/zh-CN/help/index.md';

        $this->writeFile($scopedPath, $this->stringsJoin(
            "---",
            "title: 网关",
            "---",
            "",
            "See [Troubleshooting](/gateway/troubleshooting)."
        ));
        $this->writeFile($unscopedPath, $this->stringsJoin(
            "---",
            "title: 帮助",
            "---",
            "",
            "See [Troubleshooting](/gateway/troubleshooting)."
        ));

        $beforeUnscoped = $this->mustReadFile($unscopedPath);
        try {
            $this->postprocessLocalizedDocs($docsRoot, 'zh-CN', [$scopedPath]);
        } catch (\Exception $e) {
            throw new \Exception("postprocessLocalizedDocs failed: " . $e->getMessage());
        }

        $gotScoped = $this->mustReadFile($scopedPath);
        if (!$this->containsLine($gotScoped, "See [Troubleshooting](/zh-CN/gateway/troubleshooting).")) {
            throw new \Exception("expected scoped file rewrite, got:\n{$gotScoped}");
        }

        $afterUnscoped = $this->mustReadFile($unscopedPath);
        if ($afterUnscoped !== $beforeUnscoped) {
            throw new \Exception("expected unscoped file to remain unchanged\nbefore:\n{$beforeUnscoped}\nafter:\n{$afterUnscoped}");
        }

        // Cleanup
        $this->removeDir($docsRoot);
    }

    public function testPostprocessLocalizedDocsContinuesAfterUnchangedFile(): void
    {
        $docsRoot = sys_get_temp_dir() . '/test_' . uniqid();
        mkdir($docsRoot, 0777, true);

        $this->writeFile($docsRoot . '/docs.json', '{"redirects":[]}');
        $this->writeFile($docsRoot . '/gateway/troubleshooting.md', "# Troubleshooting\n");
        $this->writeFile($docsRoot . '/zh-CN/gateway/troubleshooting.md', "# 故障排除\n");

        $unchangedPath = $docsRoot . '/zh-CN/gateway/already-localized.md';
        $needsRewritePath = $docsRoot . '/zh-CN/gateway/index.md';

        $this->writeFile($unchangedPath, $this->stringsJoin(
            "---",
            "title: 已本地化",
            "---",
            "",
            "See [Troubleshooting](/zh-CN/gateway/troubleshooting)."
        ));
        $this->writeFile($needsRewritePath, $this->stringsJoin(
            "---",
            "title: 网关",
            "---",
            "",
            "See [Troubleshooting](/gateway/troubleshooting)."
        ));

        try {
            $this->postprocessLocalizedDocs($docsRoot, 'zh-CN', [$unchangedPath, $needsRewritePath]);
        } catch (\Exception $e) {
            throw new \Exception("postprocessLocalizedDocs failed: " . $e->getMessage());
        }

        $got = $this->mustReadFile($needsRewritePath);
        if (!$this->containsLine($got, "See [Troubleshooting](/zh-CN/gateway/troubleshooting).")) {
            throw new \Exception("expected later file rewrite after unchanged file, got:\n{$got}");
        }

        // Cleanup
        $this->removeDir($docsRoot);
    }

    private function stringsJoin(...$lines): string
    {
        return implode("\n", $lines);
    }

    private function mustReadFile(string $path): string
    {
        $data = file_get_contents($path);
        if ($data === false) {
            throw new \Exception("read failed for {$path}");
        }
        return $data;
    }

    private function containsLine(string $text, string $want): bool
    {
        $lines = explode("\n", $text);
        foreach ($lines as $line) {
            if ($line === $want) {
                return true;
            }
        }
        return false;
    }

    private function writeFile(string $path, string $content): void
    {
        $dir = dirname($path);
        if (!is_dir($dir)) {
            mkdir($dir, 0777, true);
        }
        if (file_put_contents($path, $content) === false) {
            throw new \Exception("write failed for {$path}");
        }
    }

    private function removeDir(string $dir): void
    {
        if (!is_dir($dir)) {
            return;
        }
        $files = array_diff(scandir($dir), ['.', '..']);
        foreach ($files as $file) {
            $path = $dir . DIRECTORY_SEPARATOR . $file;
            if (is_dir($path)) {
                $this->removeDir($path);
            } else {
                unlink($path);
            }
        }
        rmdir($dir);
    }

    private function postprocessLocalizedDocs(string $docsRoot, string $lang, array $paths): void
    {
        $localePrefix = '/' . $lang;

        foreach ($paths as $filePath) {
            $content = $this->mustReadFile($filePath);

            // Extract front matter
            $pattern = '/^---\n(.*?)\n---\n/s';
            $matches = [];
            if (preg_match($pattern, $content, $matches)) {
                $frontMatter = $matches[1];
                $body = substr($content, strlen($matches[0]));
            } else {
                $frontMatter = '';
                $body = $content;
            }

            // Rewrite links in body
            $body = preg_replace_callback(
                '/\[(.*?)\]\((\/(?!' . preg_quote($localePrefix, '/') . ')[^)]*)\)/',
                function ($m) use ($localePrefix) {
                    $link = $m[2];
                    return '[' . $m[1] . '](' . $localePrefix . $link . ')';
                },
                $body
            );

            // Rewrite Card href attributes
            $body = preg_replace_callback(
                '/<Card\s+href="(\/(?!' . preg_quote($localePrefix, '/') . ')[^"]*)"/',
                function ($m) use ($localePrefix) {
                    return '<Card href="' . $localePrefix . $m[1] . '"';
                },
                $body
            );

            $newContent = $frontMatter !== '' ? "---\n{$frontMatter}\n---\n" . $body : $body;

            if ($newContent !== $content) {
                $this->writeFile($filePath, $newContent);
            }
        }
    }
}

// Run tests
$test = new TestPostprocessLocalizedDocsFixesStaleLinksAfterLaterPagesExist();
$test->test();
$test->testPostprocessLocalizedDocsRewritesPublishedPageLinksForEachLocale();
$test->testPostprocessLocalizedDocsOnlyTouchesScopedFiles();
$test->testPostprocessLocalizedDocsContinuesAfterUnchangedFile();
