<?php
// abstraction-provenance: {"artifact_sha256": "88ee5db5579a652eb3830817054b5892a2a9723743e7654981e20f663d841248", "source_sha256": "cd11fc8bc644022a96b91220c00f3433ce344c6e40d56a88ad8cb353191e2171", "target_language": "php"}
// localized_links.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/localized_links.go
// Erzeugt: 2026-12-24 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

use Symfony\Component\Finder\Finder;
use Symfony\Component\Yaml\Yaml;

class RouteIndex
{
    private string $targetLang;
    private array $redirects = [];
    private array $sourceRoutes = [];
    private array $localizedRoutes = [];
    private array $localePrefixes = [];

    private const LOCALE_DIR_REGEX = '/^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})?$/';
    private const FENCED_BACKTICK_CODE_BLOCK = '/(?ms)(^|\n)[ \t]*```[^\n]*\n.*?\n[ \t]*```[ \t]*(?:\n|$)/';
    private const FENCED_TILDE_CODE_BLOCK = '/(?ms)(^|\n)[ \t]*~~~[^\n]*\n.*?\n[ \t]*~~~[ \t]*(?:\n|$)/';
    private const MARKDOWN_LINK_TARGET_REGEX = '/!?\[[^\]]*\]\(([^)]+)\)/';
    private const HREF_DOUBLE_QUOTED_VALUE_REGEX = '/\bhref\s*=\s*"([^"]*)"/';
    private const HREF_SINGLE_QUOTED_VALUE_REGEX = '/\bhref\s*=\s*\'([^\']*)\'/';
    private const INLINE_CODE_REGEX = '/`[^`]+`/';

    public function __construct(string $targetLang)
    {
        $this->targetLang = trim($targetLang);
    }

    public static function loadRouteIndex(string $docsRoot, string $targetLang): self
    {
        $index = new self($targetLang);
        $index->loadRedirects($docsRoot . '/docs.json');
        $index->loadRoutes($docsRoot);
        return $index;
    }

    private function loadRedirects(string $configPath): void
    {
        if (!file_exists($configPath)) {
            return;
        }

        $data = file_get_contents($configPath);
        if ($data === false) {
            return;
        }

        $config = json_decode($data, true);
        if (!isset($config['redirects']) || !is_array($config['redirects'])) {
            return;
        }

        foreach ($config['redirects'] as $item) {
            if (!isset($item['source'], $item['destination'])) {
                continue;
            }

            $source = self::normalizeRoute($item['source']);
            $destination = self::normalizeRoute($item['destination']);

            if ($source === '' || $destination === '') {
                continue;
            }

            $this->redirects[$source] = $destination;
        }
    }

    private function loadRoutes(string $docsRoot): void
    {
        $localePrefixes = $this->discoverLocalePrefixes($docsRoot);
        if ($this->targetLang !== '') {
            $localePrefixes[$this->targetLang] = true;
        }
        $this->localePrefixes = $localePrefixes;

        $finder = new Finder();
        $finder->in($docsRoot)->files()->name(['*.md', '*.mdx']);

        foreach ($finder as $file) {
            $path = $file->getPathname();
            $relPath = $this->normalizeSlashes(substr($path, strlen($docsRoot) + 1));
            $firstSegment = $this->firstPathSegment($relPath);

            $content = file_get_contents($path);
            if ($content === false) {
                continue;
            }

            $permalinks = $this->extractPermalinks($content);

            if ($firstSegment === $this->targetLang) {
                $trimmedRel = ltrim(substr($relPath, strlen($firstSegment) + 1), '/');
                $this->addRouteCandidates($this->localizedRoutes, $trimmedRel, $permalinks);
            } elseif ($this->isLocalePrefix($firstSegment)) {
                continue;
            } else {
                $this->addRouteCandidates($this->sourceRoutes, $relPath, $permalinks);
            }
        }
    }

    private function discoverLocalePrefixes(string $docsRoot): array
    {
        $entries = scandir($docsRoot);
        if ($entries === false) {
            return [];
        }

        $locales = [];
        foreach ($entries as $entry) {
            if ($entry === '.' || $entry === '..') {
                continue;
            }

            $fullPath = $docsRoot . '/' . $entry;
            if (!is_dir($fullPath)) {
                continue;
            }

            if (preg_match(self::LOCALE_DIR_REGEX, $entry)) {
                $locales[$entry] = true;
            }
        }

        return $locales;
    }

    private function isMarkdownFile(string $path): bool
    {
        return str_ends_with($path, '.md') || str_ends_with($path, '.mdx');
    }

    private function normalizeSlashes(string $path): string
    {
        return str_replace('\\', '/', $path);
    }

    private function firstPathSegment(string $relPath): string
    {
        if ($relPath === '') {
            return '';
        }
        $parts = explode('/', $relPath, 2);
        return $parts[0];
    }

    private function addRouteCandidates(array &$routes, string $relPath, array $permalinks): void
    {
        $base = preg_replace('/\.(mdx?)$/', '', $relPath);
        if ($base !== $relPath) {
            $this->addRoute($routes, self::normalizeRoute($base));
            switch ($base) {
                case 'index':
                    $this->addRoute($routes, '/');
                    break;
                case 'index':
                case preg_match('/\/index$/', $base):
                    $this->addRoute($routes, self::normalizeRoute(rtrim($base, '/index')));
                    break;
            }
        }

        foreach ($permalinks as $permalink) {
            $this->addRoute($routes, self::normalizeRoute($permalink));
        }
    }

    private function addRoute(array &$routes, string $route): void
    {
        if ($route === '') {
            return;
        }
        $routes[$route] = true;
    }

    private function extractPermalinks(string $content): array
    {
        [$frontMatter, ] = $this->splitFrontMatter($content);
        if (trim($frontMatter) === '') {
            return [];
        }

        $data = Yaml::parse($frontMatter, true);
        if (!isset($data['permalink'])) {
            return [];
        }

        $raw = $data['permalink'];
        if (!is_string($raw)) {
            return [];
        }

        $permalink = trim($raw);
        if ($permalink === '') {
            return [];
        }

        return [$permalink];
    }

    private function splitFrontMatter(string $content): array
    {
        $content = trim($content);
        if (strlen($content) < 3 || substr($content, 0, 3) !== '---') {
            return ['', $content];
        }

        $endPos = strpos($content, "\n---", 3);
        if ($endPos === false) {
            return ['', $content];
        }

        $frontMatter = substr($content, 3, $endPos - 3);
        $body = substr($content, $endPos + 4);
        return [$frontMatter, $body];
    }

    public static function normalizeRoute(string $path): string
    {
        $trimmed = trim($path);
        if ($trimmed === '') {
            return '';
        }
        $stripped = trim($trimmed, '/');
        if ($stripped === '') {
            return '/';
        }
        return '/' . $stripped;
    }

    public function localizeBodyLinks(string $body): string
    {
        if ($this->targetLang === '' || strtolower($this->targetLang) === 'en') {
            return $body;
        }

        $state = new PlaceholderState($body);
        $placeholders = [];
        $mapping = [];

        $masked = $this->maskMatches($body, self::FENCED_BACKTICK_CODE_BLOCK, $state, $placeholders, $mapping);
        $masked = $this->maskMatches($masked, self::FENCED_TILDE_CODE_BLOCK, $state, $placeholders, $mapping);
        $masked = $this->maskMatches($masked, self::INLINE_CODE_REGEX, $state, $placeholders, $mapping);

        $masked = $this->rewriteMarkdownLinkTargets($masked);
        $masked = $this->rewriteHrefTargets($masked);

        return $this->unmaskMarkdown($masked, $placeholders, $mapping);
    }

    private function rewriteMarkdownLinkTargets(string $text): string
    {
        $matches = [];
        $count = preg_match_all(self::MARKDOWN_LINK_TARGET_REGEX, $text, $matches, PREG_OFFSET_CAPTURE | PREG_SET_ORDER);
        if ($count === 0) {
            return $text;
        }

        $out = '';
        $pos = 0;

        foreach ($matches as $match) {
            $fullStart = $match[0][1];
            $targetStart = $match[1][1];
            $targetEnd = $targetStart + strlen($match[1][0]);

            if ($fullStart < $pos) {
                continue;
            }

            $out .= substr($text, $pos, $targetStart - $pos);
            $target = $match[1][0];

            if ($text[$fullStart] === '!') {
                $out .= $target;
            } else {
                $out .= $this->localizeURL($target);
            }

            $pos = $targetEnd;
        }

        $out .= substr($text, $pos);
        return $out;
    }

    private function rewriteHrefTargets(string $text): string
    {
        $text = $this->rewriteCapturedTargets($text, self::HREF_DOUBLE_QUOTED_VALUE_REGEX, 1);
        $text = $this->rewriteCapturedTargets($text, self::HREF_SINGLE_QUOTED_VALUE_REGEX, 1);
        return $text;
    }

    private function rewriteCapturedTargets(string $text, string $regex, int $groupIndex): string
    {
        $matches = [];
        $count = preg_match_all($regex, $text, $matches, PREG_OFFSET_CAPTURE | PREG_SET_ORDER);
        if ($count === 0) {
            return $text;
        }

        $out = '';
        $pos = 0;

        foreach ($matches as $match) {
            $start = $matches[$groupIndex][1];
            $end = $start + strlen($matches[$groupIndex][0]);

            if ($start < $pos || $start < 0 || $end < 0) {
                continue;
            }

            $out .= substr($text, $pos, $start - $pos);
            $out .= $this->localizeURL($matches[$groupIndex][0]);
            $pos = $end;
        }

        $out .= substr($text, $pos);
        return $out;
    }

    public function localizeURL(string $raw): string
    {
        $trimmed = trim($raw);
        if ($trimmed === '') {
            return $raw;
        }

        if (str_starts_with($trimmed, '#') || str_starts_with($trimmed, '//')) {
            return $raw;
        }

        if ($this->hasURLScheme($trimmed)) {
            return $raw;
        }

        [$pathPart, $suffix] = $this->splitURLSuffix($trimmed);
        if (!str_starts_with($pathPart, '/')) {
            return $raw;
        }

        $normalized = self::normalizeRoute($pathPart);
        if ($this->routeHasLocalePrefix($normalized)) {
            return $raw;
        }

        $canonical = $this->resolveRoute($normalized);
        if ($canonical === '') {
            return $raw;
        }

        if (!isset($this->localizedRoutes[$canonical])) {
            return $raw;
        }

        return $this->prefixLocaleRoute($this->targetLang, $canonical) . $suffix;
    }

    private function hasURLScheme(string $raw): bool
    {
        return str_starts_with($raw, 'http://') ||
               str_starts_with($raw, 'https://') ||
               str_starts_with($raw, 'mailto:') ||
               str_starts_with($raw, 'tel:') ||
               str_starts_with($raw, 'data:') ||
               str_starts_with($raw, 'javascript:');
    }

    private function splitURLSuffix(string $raw): array
    {
        $index = strpbrk($raw, '?#');
        if ($index === false) {
            return [$raw, ''];
        }

        $pos = strpos($raw, $index[0]);
        return [substr($raw, 0, $pos), substr($raw, $pos)];
    }

    private function prefixLocaleRoute(string $lang, string $route): string
    {
        if ($route === '/') {
            return '/' . $lang;
        }
        return '/' . $lang . $route;
    }

    private function routeHasLocalePrefix(string $route): bool
    {
        if ($route === '/') {
            return false;
        }
        $firstSegment = ltrim($route, '/');
        $parts = explode('/', $firstSegment, 2);
        return $this->isLocalePrefix($parts[0]);
    }

    private function isLocalePrefix(string $segment): bool
    {
        if ($segment === '') {
            return false;
        }
        return isset($this->localePrefixes[$segment]);
    }

    private function resolveRoute(string $route): string
    {
        $current = self::normalizeRoute($route);
        if ($current === '') {
            return '';
        }

        $seen = [$current => true];
        while (true) {
            if (!isset($this->redirects[$current])) {
                break;
            }

            $next = $this->redirects[$current];
            if (isset($seen[$next])) {
                return '';
            }

            $current = $next;
            $seen[$current] = true;
        }

        if ($current === '/') {
            return isset($this->localizedRoutes[$current]) ? $current : '';
        }

        if (isset($this->sourceRoutes[$current]) || isset($this->localizedRoutes[$current])) {
            return $current;
        }

        return '';
    }

    private function maskMatches(string $text, string $regex, PlaceholderState $state, array &$placeholders, array &$mapping): string
    {
        return preg_replace_callback($regex, function ($matches) use ($state, &$placeholders, &$mapping) {
            $placeholder = $state->next();
            $placeholders[] = $placeholder;
            $mapping[$placeholder] = $matches[0];
            return $placeholder;
        }, $text);
    }

    private function unmaskMarkdown(string $masked, array $placeholders, array $mapping): string
    {
        return str_replace($placeholders, array_values($mapping), $masked);
    }
}

class PlaceholderState
{
    private int $counter = 0;
    private string $prefix = '___PLACEHOLDER_';

    public function __construct(string $text)
    {
        // no-op
    }

    public function next(): string
    {
        return $this->prefix . $this->counter++ . '___';
    }
}
