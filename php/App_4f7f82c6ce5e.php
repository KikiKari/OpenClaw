<?php
// abstraction-provenance: {"artifact_sha256": "aedbe2ded99c44b69b7fab81b14c67e1be734af34ce9da30d6df5551f44f77f3", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "php"}
// App.css — portiert nach php
// Quelle: css, OpenClaw@main:src/App.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/**
 * CSS-Generator: bildet Selektoren, Regeln und Deklarationen als Struktur ab
 * und rendert daraus das Stylesheet der Anwendung.
 */

final class Declaration
{
    public function __construct(
        public string $property,
        public string $value,
    ) {
    }
}

final class Rule
{
    /**
     * @param list<string>      $selectors
     * @param list<Declaration> $declarations
     */
    public function __construct(
        public array $selectors,
        public array $declarations,
    ) {
    }

    public function render(): string
    {
        $css = implode(",\n", $this->selectors) . " {\n";

        foreach ($this->declarations as $declaration) {
            $css .= '  ' . $declaration->property . ': ' . $declaration->value . ";\n";
        }

        return $css . "}\n";
    }
}

final class Stylesheet
{
    /** @var list<Rule> */
    private array $rules = [];

    /**
     * @param list<string>          $selectors
     * @param array<string, string> $declarations Eigenschaft => Wert, Reihenfolge bleibt erhalten
     */
    public function rule(array $selectors, array $declarations): self
    {
        $list = [];

        foreach ($declarations as $property => $value) {
            $list[] = new Declaration($property, $value);
        }

        $this->rules[] = new Rule($selectors, $list);

        return $this;
    }

    public function render(): string
    {
        $blocks = [];

        foreach ($this->rules as $rule) {
            $blocks[] = $rule->render();
        }

        return implode("\n", $blocks);
    }
}

/**
 * Schriftfamilien zu einem Font-Stack zusammenfuegen.
 */
function fontStack(string ...$families): string
{
    return implode(', ', $families);
}

/**
 * Mehrere Hintergrund-Ebenen als mehrzeiligen Wert formatieren.
 */
function layered(string ...$layers): string
{
    return "\n    " . implode(",\n    ", $layers);
}

function buildStylesheet(): Stylesheet
{
    $sheet = new Stylesheet();

    $sheet->rule([':root'], [
        'color-scheme' => 'dark',
        'font-family' => fontStack(
            'Inter',
            'ui-sans-serif',
            'system-ui',
            '-apple-system',
            'BlinkMacSystemFont',
            '"Segoe UI"',
            'sans-serif',
        ),
        'background' => '#0b1020',
        'color' => '#eef2ff',
    ]);

    $sheet->rule(['*'], [
        'box-sizing' => 'border-box',
    ]);

    $sheet->rule(['body'], [
        'margin' => '0',
        'min-width' => '320px',
        'min-height' => '100vh',
        'background' => layered(
            'radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem)',
            'radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem)',
            'linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)',
        ),
    ]);

    $sheet->rule(['.page-shell'], [
        'min-height' => '100vh',
        'display' => 'grid',
        'place-items' => 'center',
        'padding' => '2rem',
    ]);

    $sheet->rule(['.hero-card'], [
        'width' => 'min(100%, 56rem)',
        'padding' => 'clamp(2rem, 6vw, 4.5rem)',
        'border' => '1px solid rgba(148, 163, 184, 0.28)',
        'border-radius' => '2rem',
        'background' => 'rgba(15, 23, 42, 0.72)',
        'box-shadow' => '0 2rem 6rem rgba(0, 0, 0, 0.35)',
        'backdrop-filter' => 'blur(18px)',
    ]);

    $sheet->rule(['.eyebrow'], [
        'margin' => '0 0 1rem',
        'color' => '#67e8f9',
        'font-size' => '0.8rem',
        'font-weight' => '700',
        'letter-spacing' => '0.18em',
        'text-transform' => 'uppercase',
    ]);

    $sheet->rule(['h1'], [
        'margin' => '0',
        'max-width' => '12ch',
        'font-size' => 'clamp(2.75rem, 8vw, 6rem)',
        'line-height' => '0.95',
        'letter-spacing' => '-0.06em',
    ]);

    $sheet->rule(['.lead'], [
        'margin' => '1.5rem 0 0',
        'max-width' => '42rem',
        'color' => '#cbd5e1',
        'font-size' => 'clamp(1.05rem, 2vw, 1.35rem)',
        'line-height' => '1.65',
    ]);

    $sheet->rule(['.link-grid'], [
        'display' => 'grid',
        'gap' => '0.85rem',
        'margin-top' => '2rem',
    ]);

    $sheet->rule(['.link-grid a'], [
        'display' => 'flex',
        'align-items' => 'center',
        'justify-content' => 'space-between',
        'gap' => '1rem',
        'padding' => '1rem 1.15rem',
        'border' => '1px solid rgba(148, 163, 184, 0.25)',
        'border-radius' => '1rem',
        'color' => '#f8fafc',
        'text-decoration' => 'none',
        'background' => 'rgba(255, 255, 255, 0.06)',
    ]);

    $sheet->rule(['.link-grid a:hover', '.link-grid a:focus-visible'], [
        'border-color' => 'rgba(103, 232, 249, 0.75)',
        'outline' => 'none',
        'background' => 'rgba(103, 232, 249, 0.12)',
    ]);

    return $sheet;
}

$target = $_SERVER['argv'][1] ?? 'App.css';

$css = buildStylesheet()->render();

if (@file_put_contents($target, $css) === false) {
    fwrite(STDERR, 'Konnte Datei nicht schreiben: ' . $target . PHP_EOL);
    exit(1);
}

fwrite(STDOUT, 'Stylesheet geschrieben: ' . $target . PHP_EOL);
