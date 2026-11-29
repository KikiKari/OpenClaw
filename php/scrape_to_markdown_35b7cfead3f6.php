<?php
// abstraction-provenance: {"artifact_sha256": "91bbaefccd63fb65d6f311b3714d2032a916b13b6ec445b8adbb136de2d59405", "source_sha256": "f76d25200d74ebc530580d7a7afb24c88ee8981f06c4d1734500f4cc830c4fe9", "target_language": "php"}
// scrape_to_markdown.py — portiert nach php
// Quelle: python, OpenClaw@gateway1:skills/web-markdown-scraper/scripts/scrape_to_markdown.py
// auch in: OpenClaw@gateway2:skills/web-markdown-scraper/scripts/scrape_to_markdown.py
// Erzeugt: 2026-11-29 durch ABSTRACTIONS_MANAGER.py
// SECURITY MANIFEST:
// Environment variables accessed: none
// External endpoints called: only URLs supplied by the user at runtime via --url / --url-file
// Local files read: --url-file path (if provided by user)
// Local files written: --output-dir/*.md, --output-dir/index.json (if --output-dir provided)
//                      Scrapling automatch SQLite DB (managed by Scrapling, local only)
// Credentials handled: --proxy value (never logged or transmitted beyond the proxy itself)
// Shell injection risk: none (pure PHP, no shell commands)

declare(strict_types=1);

function to_str($value): string {
    if ($value === null) {
        return "";
    }
    if (is_string($value)) {
        return $value;
    }
    if (is_object($value) && method_exists($value, '__toString')) {
        return (string)$value;
    }
    return (string)$value;
}

function slugify(string $text, int $max_len = 80): string {
    $text = preg_replace('/[^\w\s-]/u', '', $text);
    $text = trim(strtolower($text));
    $text = preg_replace('/[-\s]+/', '-', $text);
    $text = substr($text, 0, $max_len);
    $text = trim($text, '-');
    return $text ?: 'page';
}

function extract_html($obj): string {
    if ($obj === null) {
        return "";
    }
    $attrs = ['html', 'raw_html', 'content', 'markup', 'body', 'inner_html'];
    foreach ($attrs as $attr) {
        $value = null;
        if (is_object($obj) && property_exists($obj, $attr)) {
            $value = $obj->$attr;
        }
        if (is_object($obj) && is_callable([$obj, $attr] ?? null)) {
            try {
                $value = $obj->$attr();
            } catch (Exception $e) {
                $value = null;
            }
        }
        $text = to_str($value);
        if ($text !== '' && strpos($text, '<') !== false && strpos($text, '>') !== false) {
            return $text;
        }
    }
    $text = to_str($obj);
    return (strpos($text, '<') !== false && strpos($text, '>') !== false) ? $text : '';
}

function extract_title(string $html): string {
    $matches = [];
    if (preg_match('/<title[^>]*>(.*?)<\/title>/is', $html, $matches)) {
        $title = preg_replace('/<[^>]+>/', ' ', $matches[1]);
        $title = preg_replace('/\s+/', ' ', $title);
        return trim($title);
    }
    return '';
}

function load_fetcher(bool $js = false): array {
    $candidates = [];
    if ($js) {
        $candidates = [
            ['scrapling\\fetchers', 'DynamicFetcher'],
            ['scrapling\\fetchers', 'PlayWrightFetcher'],
            ['scrapling\\default', 'PlayWrightFetcher'],
            ['scrapling\\defaults', 'PlayWrightFetcher'],
        ];
    } else {
        $candidates = [
            ['scrapling\\fetchers', 'Fetcher'],
            ['scrapling\\default', 'Fetcher'],
            ['scrapling\\defaults', 'Fetcher'],
        ];
    }

    $errors = [];
    foreach ($candidates as [$module_name, $class_name]) {
        try {
            $full_class = $module_name . '\\' . $class_name;
            if (!class_exists($full_class)) {
                continue;
            }
            $reflector = new ReflectionClass($full_class);
            foreach (['get', 'fetch'] as $method_name) {
                if ($reflector->hasMethod($method_name) && $reflector->getMethod($method_name)->isStatic()) {
                    return [$full_class, $method_name];
                }
            }
            // Check for instance methods
            $instance = $reflector->newInstanceWithoutConstructor();
            foreach (['get', 'fetch'] as $method_name) {
                if (method_exists($instance, $method_name)) {
                    return [$full_class, $method_name];
                }
            }
        } catch (Exception $e) {
            $errors[] = "$module_name.$class_name: " . $e->getMessage();
        }
    }

    if (empty($errors)) {
        throw new RuntimeException("No compatible Scrapling fetcher found");
    }
    throw new RuntimeException("No compatible Scrapling fetcher found: " . implode(" | ", array_slice($errors, 0, 5)));
}

function fetch_page(string $url, bool $js = false, ?string $wait_selector = null, int $timeout = 30, ?string $automatch_domain = null): array {
    [$cls, $method_name] = load_fetcher($js);
    $method = [$cls, $method_name];

    $kwargs = [];
    if ($js) {
        $kwargs['headless'] = true;
        if ($wait_selector) {
            $kwargs['wait_selector'] = $wait_selector;
        }
    } else {
        $kwargs['timeout'] = $timeout;
    }

    $instance = null;
    if ($automatch_domain && !$js) {
        try {
            $reflector = new ReflectionClass($cls);
            $instance = $reflector->newInstance(['automatch_domain' => $automatch_domain]);
            $method = [$instance, $method_name];
        } catch (Exception $e) {
            $instance = null;
        }
    }

    try {
        $page = call_user_func($method, $url, ...$kwargs);
        return [$page, "$cls.$method_name"];
    } catch (TypeError $e) {
        $page = call_user_func($method, $url);
        return [$page, "$cls.$method_name"];
    }
}

function pick_main_html($page, ?string $preferred_selector = null): array {
    $selectors = [];
    if ($preferred_selector) {
        $selectors[] = $preferred_selector;
    }
    $selectors = array_merge($selectors, [
        'article',
        'main',
        "[role='main']",
        '.post-content',
        '.entry-content',
        '.article-content',
        'body',
    ]);

    if (is_object($page) && method_exists($page, 'css_first')) {
        foreach ($selectors as $selector) {
            try {
                $node = $page->css_first($selector);
                $html = extract_html($node);
                if ($html !== '' && strlen($html) >= 120) {
                    return [$html, $selector];
                }
            } catch (Exception $e) {
                continue;
            }
        }
    }

    return [extract_html($page), null];
}

function html_to_markdown(string $html, bool $preserve_links = false, int $body_width = 0): string {
    // Using a simple regex-based approach as PHP has no built-in html2text
    // This is a basic implementation; for production, consider using a library like "league/html-to-markdown"
    $md = $html;

    // Handle links
    if ($preserve_links) {
        $md = preg_replace_callback('/<a[^>]+href\s*=\s*[\'"]([^\'"]+)[\'"][^>]*>(.*?)<\/a>/is', function ($matches) {
            $url = $matches[1];
            $text = trim(strip_tags($matches[2]));
            if ($text === '') {
                $text = $url;
            }
            return "[$text]($url)";
        }, $md);
    } else {
        $md = preg_replace('/<a[^>]+>(.*?)<\/a>/is', '$1', $md);
    }

    // Handle images
    $md = preg_replace('/<img[^>]+alt\s*=\s*[\'"]([^\'"]+)[\'"][^>]*>/i', '[$1]', $md);
    $md = preg_replace('/<img[^>]+>/i', '', $md);

    // Handle headings
    for ($i = 6; $i >= 1; $i--) {
        $pattern = '/<h' . $i . '[^>]*>(.*?)<\/h' . $i . '>/is';
        $replacement = str_repeat('#', $i) . ' $1';
        $md = preg_replace($pattern, $replacement, $md);
    }

    // Handle bold and italic
    $md = preg_replace('/<strong[^>]*>(.*?)<\/strong>/is', '**$1**', $md);
    $md = preg_replace('/<b[^>]*>(.*?)<\/b>/is', '**$1**', $md);
    $md = preg_replace('/<em[^>]*>(.*?)<\/em>/is', '*$1*', $md);
    $md = preg_replace('/<i[^>]*>(.*?)<\/i>/is', '*$1*', $md);

    // Handle lists
    $md = preg_replace('/<ul[^>]*>(.*?)<\/ul>/is', "\n$1\n", $md);
    $md = preg_replace('/<ol[^>]*>(.*?)<\/ol>/is', "\n$1\n", $md);
    $md = preg_replace('/<li[^>]*>(.*?)<\/li>/is', "\n- $1", $md);

    // Handle paragraphs
    $md = preg_replace('/<p[^>]*>(.*?)<\/p>/is', "\n$1\n", $md);

    // Handle line breaks
    $md = preg_replace('/<br\s*\/?>/i', "\n", $md);

    // Remove remaining tags
    $md = strip_tags($md);

    // Normalize whitespace
    $md = preg_replace('/\n\s*\n\s*\n/', "\n\n", $md);
    $md = preg_replace('/[ \t]+/', ' ', $md);
    $md = trim($md);

    // Apply body width if specified
    if ($body_width > 0) {
        $lines = explode("\n", $md);
        $wrapped = [];
        foreach ($lines as $line) {
            if (strlen($line) <= $body_width) {
                $wrapped[] = $line;
            } else {
                $wrapped[] = wordwrap($line, $body_width, "\n", true);
            }
        }
        $md = implode("\n", $wrapped);
    }

    // Ensure consistent line breaks
    $md = preg_replace('/\n{3,}/', "\n\n", $md);
    return trim($md);
}

function load_urls(array $url_args, ?string $url_file = null): array {
    $urls = $url_args;
    if ($url_file !== null && $url_file !== '') {
        if (!file_exists($url_file)) {
            throw new RuntimeException("URL file not found: $url_file");
        }
        $lines = file($url_file, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
        foreach ($lines as $line) {
            $line = trim($line);
            if ($line !== '' && strpos($line, '#') !== 0) {
                $urls[] = $line;
            }
        }
    }
    return array_values(array_unique($urls));
}

function validate_url(string $url): bool {
    $p = parse_url($url);
    return in_array($p['scheme'] ?? '', ['http', 'https']) && !empty($p['host']);
}

function main(): void {
    $longopts = [
        "url::",
        "url-file::",
        "selector::",
        "js",
        "wait-selector::",
        "preserve-links",
        "body-width::",
        "timeout::",
        "output-dir::",
        "automatch-domain::",
    ];

    $options = getopt('', $longopts);

    $urls = load_urls($options['url'] ?? [], $options['url-file'] ?? null);
    if (empty($urls)) {
        echo json_encode(['ok' => false, 'error' => 'No URLs provided'], JSON_UNESCAPED_UNICODE);
        exit(1);
    }

    foreach ($urls as $u) {
        if (!validate_url($u)) {
            echo json_encode(['ok' => false, 'error' => "Invalid URL: $u"], JSON_UNESCAPED_UNICODE);
            exit(1);
        }
    }

    $output_dir = $options['output-dir'] ?? 'outputs';
    if (!file_exists($output_dir)) {
        mkdir($output_dir, 0777, true);
    }

    $results = [];

    $js = isset($options['js']);
    $wait_selector = $options['wait-selector'] ?? '';
    $preserve_links = isset($options['preserve-links']);
    $body_width = (int)($options['body-width'] ?? 0);
    $timeout = (int)($options['timeout'] ?? 30);
    $automatch_domain = $options['automatch-domain'] ?? '';

    foreach ($urls as $url) {
        $item = [
            'url' => $url,
            'ok' => false,
            'title' => '',
            'status' => null,
            'selector_used' => null,
            'backend' => null,
            'markdown' => '',
            'preview' => '',
            'output_markdown_file' => null,
            'error' => null,
        ];
        try {
            [$page, $backend] = fetch_page(
                $url,
                $js,
                $wait_selector ?: null,
                $timeout,
                $automatch_domain ?: null
            );
            [$html, $selector_used] = pick_main_html($page, $options['selector'] ?? null);
            if ($html === '') {
                throw new RuntimeException('No HTML content extracted from page');
            }

            $title = extract_title($html) ?: parse_url($url, PHP_URL_HOST);
            $markdown = html_to_markdown(
                $html,
                $preserve_links,
                $body_width
            );

            $filename = slugify(parse_url($url, PHP_URL_HOST) . '-' . $title) . '.md';
            $md_path = $output_dir . DIRECTORY_SEPARATOR . $filename;
            file_put_contents($md_path, $markdown, LOCK_EX);

            $status = null;
            if (is_object($page)) {
                if (property_exists($page, 'status')) {
                    $status = $page->status;
                } elseif (property_exists($page, 'status_code')) {
                    $status = $page->status_code;
                }
            }

            $item['ok'] = true;
            $item['title'] = $title;
            $item['status'] = $status;
            $item['selector_used'] = $selector_used;
            $item['backend'] = $backend;
            $item['markdown'] = $markdown;
            $item['preview'] = mb_strimwidth($markdown, 0, 1200, '', 'UTF-8');
            $item['output_markdown_file'] = $md_path;
        } catch (Exception $e) {
            $item['error'] = $e->getMessage();
        }

        $results[] = $item;
    }

    $ok = count(array_filter($results, function ($x) { return $x['ok']; })) > 0;
    $index_path = $output_dir . DIRECTORY_SEPARATOR . 'index.json';
    $payload = [
        'ok' => $ok,
        'count' => count($results),
        'success_count' => count(array_filter($results, function ($x) { return $x['ok']; })),
        'failure_count' => count(array_filter($results, function ($x) { return !$x['ok']; })),
        'output_index_file' => $index_path,
        'results' => $results,
    ];
    file_put_contents($index_path, json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT), LOCK_EX);
    echo json_encode($payload, JSON_UNESCAPED_UNICODE);
}

main();
