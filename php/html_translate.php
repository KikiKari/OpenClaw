<?php
// abstraction-provenance: {"artifact_sha256": "2594aecdd877a8dcd1fd0c8f335cca45dbddfa2310fa8ea956ae4f008acc91d5", "source_sha256": "04efde297083102c20b5caf33f76d4e5638a8f6b50c3d7c5e9b15e889a91b227", "target_language": "php"}
// html_translate.go — portiert nach php
// Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/html_translate.go
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function translateHTMLBlocks($ctx, $translator, string $body, string $srcLang, string $tgtLang): string
{
    $source = $body;
    $replacements = [];

    foreach (htmlBlockSpans($source) as [$start, $stop]) {
        $htmlText = substr($source, $start, $stop - $start);
        $translated = translateHTMLBlock($ctx, $translator, $htmlText, $srcLang, $tgtLang);
        $replacements[] = [
            'Start' => $start,
            'Stop' => $stop,
            'Value' => $translated,
        ];
    }

    if ($replacements === []) {
        return $body;
    }

    return applyHTMLReplacements($body, $replacements);
}

function htmlBlockSpans(string $source): array
{
    $lines = [];
    $length = strlen($source);
    $offset = 0;

    while ($offset < $length) {
        $lineStart = $offset;
        while ($offset < $length && $source[$offset] !== "\n" && $source[$offset] !== "\r") {
            $offset++;
        }
        $lineEnd = $offset;
        if ($offset < $length && $source[$offset] === "\r") {
            $offset++;
            if ($offset < $length && $source[$offset] === "\n") {
                $offset++;
            }
        } elseif ($offset < $length && $source[$offset] === "\n") {
            $offset++;
        }

        $lines[] = [
            'start' => $lineStart,
            'end' => $lineEnd,
            'text' => substr($source, $lineStart, $lineEnd - $lineStart),
        ];
    }

    $spans = [];
    $lineCount = count($lines);
    $i = 0;

    while ($i < $lineCount) {
        $blockType = htmlBlockType($lines[$i]['text']);
        if ($blockType === null) {
            $i++;
            continue;
        }

        $last = $i;
        if ($blockType === 'type6' || $blockType === 'type7') {
            while ($last + 1 < $lineCount && trim($lines[$last + 1]['text'], " \t") !== '') {
                $last++;
            }
        } else {
            $endPattern = htmlBlockEndPattern($blockType);
            if ($endPattern !== null) {
                while ($last < $lineCount && !preg_match($endPattern, $lines[$last]['text'])) {
                    $last++;
                }
                if ($last >= $lineCount) {
                    $last = $lineCount - 1;
                }
            } else {
                while ($last + 1 < $lineCount && trim($lines[$last + 1]['text'], " \t") !== '') {
                    $last++;
                }
            }
        }

        $start = $lines[$i]['start'];
        $stop = $lines[$last]['end'];
        if ($start < $stop) {
            $spans[] = [$start, $stop];
        }
        $i = $last + 1;
    }

    return $spans;
}

function htmlBlockType(string $line): ?string
{
    if (!preg_match('/^ {0,3}(.*)$/', $line, $matches)) {
        return null;
    }

    $content = $matches[1];

    if (preg_match('/^<(script|pre|style|textarea)(?:[ \t\/>])/i', $content)) {
        return 'type1';
    }
    if (str_starts_with($content, '<!--')) {
        return 'type2';
    }
    if (str_starts_with($content, '<?')) {
        return 'type3';
    }
    if (preg_match('/^<![A-Z]/', $content)) {
        return 'type4';
    }
    if (str_starts_with($content, '<![CDATA[')) {
        return 'type5';
    }

    static $blockTags = [
        'address', 'article', 'aside', 'base', 'basefont', 'blockquote', 'body', 'caption',
        'center', 'col', 'colgroup', 'dd', 'details', 'dialog', 'dir', 'div', 'dl', 'dt',
        'fieldset', 'figcaption', 'figure', 'footer', 'form', 'frame', 'frameset', 'h1',
        'h2', 'h3', 'h4', 'h5', 'h6', 'head', 'header', 'hr', 'html', 'iframe', 'legend',
        'li', 'link', 'main', 'menu', 'menuitem', 'nav', 'noframes', 'ol', 'optgroup',
        'option', 'p', 'param', 'search', 'section', 'summary', 'table', 'tbody', 'td',
        'tfoot', 'th', 'thead', 'title', 'tr', 'track', 'ul',
    ];

    if (preg_match('/^<([A-Za-z][A-Za-z0-9-]*)(?=[ \t\/>])/', $content, $tagMatch)
        && in_array(strtolower($tagMatch[1]), $blockTags, true)) {
        return 'type6';
    }

    if (isCompleteHTMLTagLine($content)) {
        return 'type7';
    }

    return null;
}

function isCompleteHTMLTagLine(string $content): bool
{
    $content = rtrim($content, " \t");
    $length = strlen($content);

    if ($length < 3 || $content[0] !== '<') {
        return false;
    }

    $i = 1;
    if ($i < $length && $content[$i] === '/') {
        $i++;
    }
    if ($i >= $length || !preg_match('/[A-Za-z]/', $content[$i])) {
        return false;
    }

    while ($i < $length && preg_match('/[A-Za-z0-9:-]/', $content[$i])) {
        $i++;
    }

    $quote = null;
    for (; $i < $length; $i++) {
        $char = $content[$i];

        if ($quote !== null) {
            if ($char === $quote) {
                $quote = null;
            }
            continue;
        }

        if ($char === '"' || $char === "'") {
            $quote = $char;
        } elseif ($char === '<') {
            return false;
        } elseif ($char === '>') {
            return trim(substr($content, $i + 1), " \t") === '';
        }
    }

    return false;
}

function htmlBlockEndPattern(string $blockType): ?string
{
    return match ($blockType) {
        'type1' => '/<\/(?:script|pre|style|textarea)[ \t\/>]/i',
        'type2' => '/-->/',
        'type3' => '/\?>/',
        'type4' => '/>/',
        'type5' => '/\]\]>/',
        default => null,
    };
}

function applyHTMLReplacements(string $body, array $replacements): string
{
    if ($replacements === []) {
        return $body;
    }

    usort($replacements, static fn(array $a, array $b): int => $a['Start'] <=> $b['Start']);

    $out = '';
    $last = 0;

    foreach ($replacements as $replacement) {
        if ($replacement['Start'] < $last) {
            continue;
        }

        $out .= substr($body, $last, $replacement['Start'] - $last);
        $out .= $replacement['Value'];
        $last = $replacement['Stop'];
    }

    $out .= substr($body, $last);
    return $out;
}

function translateHTMLBlock($ctx, $translator, string $htmlText, string $srcLang, string $tgtLang): string
{
    $out = '';
    $skipDepth = 0;
    $rawMode = null;
    $length = strlen($htmlText);
    $position = 0;

    while ($position < $length) {
        if ($rawMode !== null) {
            $closePosition = findRawTextEndTag($htmlText, $position, $rawMode);
            if ($closePosition === null) {
                $out .= substr($htmlText, $position);
                break;
            }
            $out .= substr($htmlText, $position, $closePosition - $position);
            $position = $closePosition;
            $rawMode = null;
        }

        $token = htmlTokenAt($htmlText, $position);
        if ($token === null) {
            $nextToken = findNextHTMLToken($htmlText, $position + 1);
            $textEnd = $nextToken === null ? $length : $nextToken['start'];
            $raw = substr($htmlText, $position, $textEnd - $position);

            if (shouldTranslateHTMLText($skipDepth, $raw)) {
                $out .= $translator->Translate($ctx, $raw, $srcLang, $tgtLang);
            } else {
                $out .= $raw;
            }

            $position = $textEnd;
            continue;
        }

        $raw = substr($htmlText, $position, $token['end'] - $position);
        $out .= $raw;

        if ($token['type'] === 'start') {
            if (isSkipTag($token['tag'])) {
                $skipDepth++;
                if (!$token['selfClosing'] && in_array($token['tag'], ['script', 'style', 'textarea'], true)) {
                    $rawMode = $token['tag'];
                }
            }
        } elseif ($token['type'] === 'end') {
            if (isSkipTag($token['tag']) && $skipDepth > 0) {
                $skipDepth--;
            }
        }

        $position = $token['end'];
    }

    return $out;
}

function htmlTokenAt(string $html, int $position): ?array
{
    $length = strlen($html);
    if ($position >= $length || $html[$position] !== '<') {
        return null;
    }

    if (substr($html, $position, 4) === '<!--') {
        $end = strpos($html, '-->', $position + 4);
        return [
            'start' => $position,
            'end' => $end === false ? $length : $end + 3,
            'type' => 'other',
            'tag' => '',
            'selfClosing' => false,
        ];
    }

    if (substr($html, $position, 9) === '<![CDATA[') {
        $end = strpos($html, ']]>', $position + 9);
        return [
            'start' => $position,
            'end' => $end === false ? $length : $end + 3,
            'type' => 'other',
            'tag' => '',
            'selfClosing' => false,
        ];
    }

    if (substr($html, $position, 2) === '<?') {
        $end = strpos($html, '?>', $position + 2);
        return [
            'start' => $position,
            'end' => $end === false ? $length : $end + 2,
            'type' => 'other',
            'tag' => '',
            'selfClosing' => false,
        ];
    }

    if (substr($html, $position, 2) === '<!') {
        $end = findTagClosingBracket($html, $position + 2);
        return [
            'start' => $position,
            'end' => $end === null ? $length : $end + 1,
            'type' => 'other',
            'tag' => '',
            'selfClosing' => false,
        ];
    }

    $remaining = substr($html, $position);
    if (!preg_match('/^<(\/?)([A-Za-z][A-Za-z0-9:-]*)/', $remaining, $matches)) {
        return null;
    }

    $end = findTagClosingBracket($html, $position + strlen($matches[0]));
    if ($end === null) {
        return null;
    }

    $tagRaw = substr($html, $position, $end - $position + 1);
    $isEnd = $matches[1] === '/';
    $beforeClose = rtrim(substr($tagRaw, 0, -1), " \t\r\n");
    $selfClosing = !$isEnd && str_ends_with($beforeClose, '/');

    return [
        'start' => $position,
        'end' => $end + 1,
        'type' => $isEnd ? 'end' : ($selfClosing ? 'self' : 'start'),
        'tag' => strtolower($matches[2]),
        'selfClosing' => $selfClosing,
    ];
}

function findTagClosingBracket(string $html, int $position): ?int
{
    $length = strlen($html);
    $quote = null;

    for ($i = $position; $i < $length; $i++) {
        $char = $html[$i];

        if ($quote !== null) {
            if ($char === $quote) {
                $quote = null;
            }
            continue;
        }

        if ($char === '"' || $char === "'") {
            $quote = $char;
        } elseif ($char === '>') {
            return $i;
        }
    }

    return null;
}

function findNextHTMLToken(string $html, int $position): ?array
{
    $length = strlen($html);

    while ($position < $length) {
        $position = strpos($html, '<', $position);
        if ($position === false) {
            return null;
        }

        $token = htmlTokenAt($html, $position);
        if ($token !== null) {
            return $token;
        }
        $position++;
    }

    return null;
}

function findRawTextEndTag(string $html, int $position, string $tag): ?int
{
    $pattern = '/<\/' . preg_quote($tag, '/') . '(?=[\s\/>])/i';
    if (preg_match($pattern, $html, $matches, PREG_OFFSET_CAPTURE, $position)) {
        return $matches[0][1];
    }

    return null;
}

function shouldTranslateHTMLText(int $skipDepth, string $text): bool
{
    if (trim($text) === '') {
        return false;
    }

    return $skipDepth === 0;
}

function isSkipTag(string $tag): bool
{
    return in_array($tag, ['code', 'pre', 'script', 'style'], true);
}
