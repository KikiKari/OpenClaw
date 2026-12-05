<?php
// abstraction-provenance: {"artifact_sha256": "d15f32b15c209b22b509f87ecd7388bbf979f6c4ae67907becb68b94eb5f8792", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "php"}
// index.css — portiert nach php
// Quelle: css, OpenClaw@main:src/index.css
// Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py
$rules = [
    [
        'selector' => 'body',
        'declarations' => [
            [
                'property' => 'margin',
                'value' => ['0'],
            ],
            [
                'property' => 'font-family',
                'value' => [
                    "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Oxygen'",
                    "'Ubuntu', 'Cantarell', 'Fira Sans', 'Droid Sans', 'Helvetica Neue'",
                    'sans-serif',
                ],
            ],
            [
                'property' => '-webkit-font-smoothing',
                'value' => ['antialiased'],
            ],
            [
                'property' => '-moz-osx-font-smoothing',
                'value' => ['grayscale'],
            ],
        ],
    ],
    [
        'selector' => 'code',
        'declarations' => [
            [
                'property' => 'font-family',
                'value' => [
                    "source-code-pro, Menlo, Monaco, Consolas, 'Courier New'",
                    'monospace',
                ],
            ],
        ],
    ],
];

function renderCss(array $rules): string
{
    $css = '';
    foreach ($rules as $rule) {
        $css .= $rule['selector'] . " {\n";
        foreach ($rule['declarations'] as $declaration) {
            $property = $declaration['property'];
            $valueLines = $declaration['value'];
            $css .= '  ' . $property . ': ' . $valueLines[0];
            $lineCount = count($valueLines);
            for ($i = 1; $i < $lineCount; $i++) {
                $css .= ",\n    " . $valueLines[$i];
            }
            $css .= ";\n";
        }
        $css .= "}\n";
    }
    return $css;
}

if ($argc < 2) {
    fwrite(STDERR, "Usage: php index.php <output-file>\n");
    exit(1);
}

$outputFile = $argv[1];
$css = renderCss($rules);

if (file_put_contents($outputFile, $css) === false) {
    fwrite(STDERR, "Could not write file: " . $outputFile . "\n");
    exit(1);
}
