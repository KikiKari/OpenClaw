<?php
// abstraction-provenance: {"artifact_sha256": "17882d256aa547e17602555afd369e6e831aa3203b19812100b607d7a7da1dc6", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "php"}
// components.css — portiert nach php
// Quelle: css, Manager: components.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/**
 * Liest components.css ein, baut daraus einen Baum aus Regeln und
 * Deklarationen und schreibt das erzeugte CSS in die angegebene Zieldatei.
 *
 * Aufruf: php generate-components.php <Zieldatei> [Quelldatei]
 */
final class CssDocumentGenerator
{
    private string $source;
    private int $offset = 0;
    private int $length;

    public function __construct(string $source)
    {
        $this->source = $source;
        $this->length = strlen($source);
    }

    public function generate(): string
    {
        $tree = $this->parseNodes(false);

        if ($this->offset < $this->length) {
            throw new RuntimeException('Unerwarteter Inhalt am Ende des CSS-Dokuments.');
        }

        return $this->render($tree);
    }

    /**
     * Liest Regeln, Deklarationen und Kommentare als strukturierte Knoten ein.
     *
     * @return array<int, array<string, mixed>>
     */
    private function parseNodes(bool $insideBlock): array
    {
        $nodes = [];

        while ($this->offset < $this->length) {
            $this->skipWhitespace();

            if ($this->offset >= $this->length) {
                break;
            }

            if ($this->source[$this->offset] === '}') {
                if (!$insideBlock) {
                    throw new RuntimeException('Unerwartete schliessende Klammer im CSS-Dokument.');
                }

                $this->offset++;
                return $nodes;
            }

            if ($this->startsComment()) {
                $nodes[] = [
                    'type' => 'comment',
                    'text' => $this->readComment(),
                ];
                continue;
            }

            [$text, $delimiter] = $this->readStatement();

            if ($delimiter === '{') {
                $children = $this->parseNodes(true);
                $nodes[] = [
                    'type' => 'block',
                    'header' => trim($text),
                    'children' => $children,
                ];
                continue;
            }

            if ($delimiter === ';') {
                if (trim($text) !== '') {
                    $nodes[] = [
                        'type' => 'statement',
                        'text' => trim($text),
                        'semicolon' => true,
                    ];
                }
                continue;
            }

            if ($delimiter === '}') {
                if (trim($text) !== '') {
                    $nodes[] = [
                        'type' => 'statement',
                        'text' => trim($text),
                        'semicolon' => false,
                    ];
                }

                if (!$insideBlock) {
                    throw new RuntimeException('Unerwartete schliessende Klammer im CSS-Dokument.');
                }

                $this->offset++;
                return $nodes;
            }

            if (trim($text) !== '') {
                $nodes[] = [
                    'type' => 'statement',
                    'text' => trim($text),
                    'semicolon' => false,
                ];
            }
        }

        if ($insideBlock) {
            throw new RuntimeException('Nicht geschlossener CSS-Block.');
        }

        return $nodes;
    }

    /**
     * Liest bis zu einer CSS-Strukturgrenze und beachtet dabei Strings,
     * Klammern und Kommentare, damit darin enthaltene Zeichen keine
     * Regeln oder Deklarationen vorzeitig beenden.
     *
     * @return array{0: string, 1: ?string}
     */
    private function readStatement(): array
    {
        $start = $this->offset;
        $quote = null;
        $escaped = false;
        $parentheses = 0;
        $brackets = 0;

        while ($this->offset < $this->length) {
            $char = $this->source[$this->offset];

            if ($quote !== null) {
                if ($escaped) {
                    $escaped = false;
                } elseif ($char === '\\') {
                    $escaped = true;
                } elseif ($char === $quote) {
                    $quote = null;
                }

                $this->offset++;
                continue;
            }

            if ($char === '"' || $char === "'") {
                $quote = $char;
                $this->offset++;
                continue;
            }

            if ($char === '/' && $this->peek(1) === '*') {
                $this->skipCommentInStatement();
                continue;
            }

            if ($char === '(') {
                $parentheses++;
                $this->offset++;
                continue;
            }

            if ($char === ')' && $parentheses > 0) {
                $parentheses--;
                $this->offset++;
                continue;
            }

            if ($char === '[') {
                $brackets++;
                $this->offset++;
                continue;
            }

            if ($char === ']' && $brackets > 0) {
                $brackets--;
                $this->offset++;
                continue;
            }

            if ($parentheses === 0 && $brackets === 0) {
                if ($char === '{' || $char === ';' || $char === '}') {
                    $text = substr($this->source, $start, $this->offset - $start);

                    if ($char !== '}') {
                        $this->offset++;
                    }

                    return [$text, $char];
                }
            }

            $this->offset++;
        }

        return [substr($this->source, $start), null];
    }

    private function startsComment(): bool
    {
        return $this->source[$this->offset] === '/'
            && $this->peek(1) === '*';
    }

    private function readComment(): string
    {
        $start = $this->offset;
        $end = strpos($this->source, '*/', $this->offset + 2);

        if ($end === false) {
            throw new RuntimeException('Nicht geschlossener CSS-Kommentar.');
        }

        $this->offset = $end + 2;
        return trim(substr($this->source, $start, $this->offset - $start));
    }

    private function skipCommentInStatement(): void
    {
        $end = strpos($this->source, '*/', $this->offset + 2);

        if ($end === false) {
            throw new RuntimeException('Nicht geschlossener CSS-Kommentar.');
        }

        $this->offset = $end + 2;
    }

    private function skipWhitespace(): void
    {
        while ($this->offset < $this->length && ctype_space($this->source[$this->offset])) {
            $this->offset++;
        }
    }

    private function peek(int $distance): ?string
    {
        $position = $this->offset + $distance;

        return $position < $this->length
            ? $this->source[$position]
            : null;
    }

    /**
     * @param array<int, array<string, mixed>> $nodes
     */
    private function render(array $nodes, int $depth = 0): string
    {
        $output = '';
        $indent = str_repeat('  ', $depth);

        foreach ($nodes as $node) {
            if ($node['type'] === 'comment') {
                $output .= $indent . $node['text'] . "\n";
                continue;
            }

            if ($node['type'] === 'block') {
                $output .= $indent . $node['header'] . " {\n";
                $output .= $this->render($node['children'], $depth + 1);
                $output .= $indent . "}\n";
                continue;
            }

            $output .= $indent . $node['text'];

            if ($node['semicolon']) {
                $output .= ';';
            }

            $output .= "\n";
        }

        return $output;
    }
}

if ($argc < 2 || $argc > 3) {
    fwrite(STDERR, "Aufruf: php generate-components.php <Zieldatei> [Quelldatei]\n");
    exit(2);
}

$destination = $argv[1];
$sourcePath = $argv[2] ?? (__DIR__ . DIRECTORY_SEPARATOR . 'components.css');

$source = @file_get_contents($sourcePath);

if ($source === false) {
    fwrite(STDERR, "CSS-Quelldatei kann nicht gelesen werden: {$sourcePath}\n");
    exit(1);
}

try {
    $css = (new CssDocumentGenerator($source))->generate();
} catch (RuntimeException $exception) {
    fwrite(STDERR, $exception->getMessage() . "\n");
    exit(1);
}

if (@file_put_contents($destination, $css, LOCK_EX) === false) {
    fwrite(STDERR, "CSS-Zieldatei kann nicht geschrieben werden: {$destination}\n");
    exit(1);
}
