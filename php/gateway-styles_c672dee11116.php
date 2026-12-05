<?php
// abstraction-provenance: {"artifact_sha256": "de0e31adf716ec4b74e6adbf1e6acc2818c40b3eb0cb880a2350aa75b4286d3f", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "php"}
// gateway-styles.css — portiert nach php
// Quelle: css, OpenClaw@main:examples/gateway-styles.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py
declare(strict_types=1);

/*
 * Erzeugt das Stylesheet des OpenClaw Gateway Dashboards.
 *
 * Aufruf: php gateway-styles.php [zieldatei]
 * Ohne Argument wird "gateway-styles.css" geschrieben.
 */

$ziel = $argv[1] ?? 'gateway-styles.css';

$kopfkommentar = 'OpenClaw Gateway Dashboard';

/*
 * Aufbau des Stylesheets: jeder Block besteht aus einem Selektor und einer
 * Liste von Eigenschaft/Wert-Paaren. Optionen:
 *   inline           => Regel in einer Zeile ausgeben
 *   ausrichten       => Werte spaltengleich ausrichten (fuer Custom Properties)
 *   gruppe           => Selektoren dieser Gruppe werden gemeinsam ausgerichtet
 *   selektor_abstand => Anzahl Leerzeichen vor der geoeffneten Klammer
 */
$bloecke = [
    [
        'selektor'      => '*, *::before, *::after',
        'inline'        => true,
        'deklarationen' => [
            ['box-sizing', 'border-box'],
            ['margin', '0'],
            ['padding', '0'],
        ],
    ],
    [
        'selektor'      => ':root',
        'ausrichten'    => true,
        'deklarationen' => [
            ['--bg', '#0d1117'],
            ['--surface', '#161b22'],
            ['--border', '#30363d'],
            ['--text', '#e6edf3'],
            ['--muted', '#8b949e'],
            ['--green', '#3fb950'],
            ['--yellow', '#d29922'],
            ['--red', '#f85149'],
            ['--accent', '#58a6ff'],
        ],
    ],
    [
        'selektor'      => 'body',
        'deklarationen' => [
            ['background', 'var(--bg)'],
            ['color', 'var(--text)'],
            ['font-family', '-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif'],
            ['min-height', '100vh'],
        ],
    ],
    [
        'selektor'      => 'header',
        'deklarationen' => [
            ['display', 'flex'],
            ['align-items', 'center'],
            ['gap', '1rem'],
            ['padding', '1.25rem 2rem'],
            ['border-bottom', '1px solid var(--border)'],
            ['background', 'var(--surface)'],
        ],
    ],
    [
        'selektor'      => 'header h1',
        'inline'        => true,
        'deklarationen' => [
            ['font-size', '1.25rem'],
            ['color', 'var(--accent)'],
        ],
    ],
    [
        'selektor'      => '.badge',
        'deklarationen' => [
            ['padding', '.25rem .75rem'],
            ['border-radius', '999px'],
            ['font-size', '.75rem'],
            ['font-weight', '600'],
            ['background', 'var(--border)'],
            ['color', 'var(--muted)'],
        ],
    ],
    [
        'selektor'      => '.badge.ok',
        'inline'        => true,
        'gruppe'        => 'badges',
        'deklarationen' => [
            ['background', '#1a3a2a'],
            ['color', 'var(--green)'],
        ],
    ],
    [
        'selektor'      => '.badge.warn',
        'inline'        => true,
        'gruppe'        => 'badges',
        'deklarationen' => [
            ['background', '#3a2e0a'],
            ['color', 'var(--yellow)'],
        ],
    ],
    [
        'selektor'      => '.badge.error',
        'inline'        => true,
        'gruppe'        => 'badges',
        'deklarationen' => [
            ['background', '#3a1010'],
            ['color', 'var(--red)'],
        ],
    ],
    [
        'selektor'      => 'main',
        'inline'        => true,
        'deklarationen' => [
            ['padding', '2rem'],
            ['max-width', '960px'],
            ['margin', '0 auto'],
        ],
    ],
    [
        'selektor'      => '.grid',
        'deklarationen' => [
            ['display', 'grid'],
            ['grid-template-columns', 'repeat(auto-fit, minmax(260px, 1fr))'],
            ['gap', '1rem'],
            ['margin-bottom', '2rem'],
        ],
    ],
    [
        'selektor'      => '.card',
        'deklarationen' => [
            ['background', 'var(--surface)'],
            ['border', '1px solid var(--border)'],
            ['border-radius', '8px'],
            ['padding', '1.25rem'],
            ['position', 'relative'],
        ],
    ],
    [
        'selektor'        => '.card h2',
        'inline'          => true,
        'selektor_abstand' => 3,
        'deklarationen'   => [
            ['font-size', '1rem'],
            ['margin-bottom', '.25rem'],
        ],
    ],
    [
        'selektor'      => '.card .endpoint',
        'inline'        => true,
        'deklarationen' => [
            ['font-size', '.8rem'],
            ['color', 'var(--muted)'],
        ],
    ],
    [
        'selektor'      => '.status-dot',
        'deklarationen' => [
            ['position', 'absolute'],
            ['top', '1.25rem'],
            ['right', '1.25rem'],
            ['width', '10px'],
            ['height', '10px'],
            ['border-radius', '50%'],
            ['background', 'var(--border)'],
        ],
    ],
    [
        'selektor'      => '.status-dot.green',
        'inline'        => true,
        'gruppe'        => 'status-dots',
        'deklarationen' => [
            ['background', 'var(--green)'],
            ['box-shadow', '0 0 6px var(--green)'],
        ],
    ],
    [
        'selektor'      => '.status-dot.red',
        'inline'        => true,
        'gruppe'        => 'status-dots',
        'deklarationen' => [
            ['background', 'var(--red)'],
            ['box-shadow', '0 0 6px var(--red)'],
        ],
    ],
    [
        'selektor'      => '.metrics h2',
        'inline'        => true,
        'deklarationen' => [
            ['font-size', '1rem'],
            ['margin-bottom', '1rem'],
        ],
    ],
    [
        'selektor'      => 'table',
        'deklarationen' => [
            ['width', '100%'],
            ['border-collapse', 'collapse'],
            ['font-size', '.875rem'],
        ],
    ],
    [
        'selektor'      => 'th, td',
        'deklarationen' => [
            ['padding', '.625rem 1rem'],
            ['text-align', 'left'],
            ['border-bottom', '1px solid var(--border)'],
        ],
    ],
    [
        'selektor'      => 'th',
        'inline'        => true,
        'deklarationen' => [
            ['color', 'var(--muted)'],
            ['font-weight', '500'],
        ],
    ],
    [
        'selektor'      => 'tr:last-child td',
        'inline'        => true,
        'deklarationen' => [
            ['border-bottom', 'none'],
        ],
    ],
];

/**
 * Breite der Selektoren je Ausrichtungsgruppe ermitteln.
 */
function gruppenBreiten(array $bloecke): array
{
    $breiten = [];
    foreach ($bloecke as $block) {
        if (empty($block['inline']) || !isset($block['gruppe'])) {
            continue;
        }
        $gruppe = $block['gruppe'];
        $laenge = strlen($block['selektor']);
        if (!isset($breiten[$gruppe]) || $laenge > $breiten[$gruppe]) {
            $breiten[$gruppe] = $laenge;
        }
    }

    return $breiten;
}

/**
 * Deklarationen eines mehrzeiligen Blocks rendern.
 */
function deklarationenZeichnen(array $deklarationen, string $einzug, bool $ausrichten): string
{
    $spaltenbreite = 0;
    if ($ausrichten) {
        foreach ($deklarationen as [$eigenschaft, $wert]) {
            $spaltenbreite = max($spaltenbreite, strlen($eigenschaft) + 1);
        }
        $spaltenbreite += 2;
    }

    $zeilen = [];
    foreach ($deklarationen as [$eigenschaft, $wert]) {
        $name = $eigenschaft . ':';
        if ($ausrichten) {
            $name = str_pad($name, $spaltenbreite, ' ');
        } else {
            $name .= ' ';
        }
        $zeilen[] = $einzug . $name . $wert . ';';
    }

    return implode("\n", $zeilen);
}

/**
 * Einen einzelnen Regelblock rendern.
 */
function blockZeichnen(array $block, array $gruppenBreiten): string
{
    $inline = !empty($block['inline']);

    if ($inline) {
        $abstand = $block['selektor_abstand'] ?? null;
        if ($abstand === null) {
            $abstand = 1;
            if (isset($block['gruppe'], $gruppenBreiten[$block['gruppe']])) {
                $abstand = $gruppenBreiten[$block['gruppe']] - strlen($block['selektor']) + 1;
            }
        }

        $teile = [];
        foreach ($block['deklarationen'] as [$eigenschaft, $wert]) {
            $teile[] = $eigenschaft . ': ' . $wert . ';';
        }

        return $block['selektor'] . str_repeat(' ', $abstand) . '{ ' . implode(' ', $teile) . ' }';
    }

    $rumpf = deklarationenZeichnen(
        $block['deklarationen'],
        '  ',
        !empty($block['ausrichten'])
    );

    return $block['selektor'] . " {\n" . $rumpf . "\n}";
}

$gruppenBreiten = gruppenBreiten($bloecke);

$teile = ['/* ' . $kopfkommentar . ' */'];
foreach ($bloecke as $block) {
    $teile[] = blockZeichnen($block, $gruppenBreiten);
}

$stylesheet = implode("\n\n", $teile) . "\n";

$geschrieben = @file_put_contents($ziel, $stylesheet);
if ($geschrieben === false) {
    fwrite(STDERR, 'Fehler: Stylesheet konnte nicht nach "' . $ziel . "\" geschrieben werden.\n");
    exit(1);
}

fwrite(STDOUT, 'Stylesheet geschrieben: ' . $ziel . "\n");
exit(0);
