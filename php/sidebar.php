<?php
// abstraction-provenance: {"artifact_sha256": "bfb1799e9c4d15261fc615619848834e37b60a3362a8754a3c44ef4cc5809942", "source_sha256": "495ea0a0b976b10360709637ad086ec1b1fd4496c479c1d93db8b3acf95f1318", "target_language": "php"}
// sidebar.css — portiert nach php
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/sidebar.css
// Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py
function renderRule(string $selector, array $body, int $level): string
{
    $indent = str_repeat('  ', $level);
    $output = $indent . $selector . " {\n";

    foreach ($body as $entry) {
        if (isset($entry['comment'])) {
            $output .= str_repeat('  ', $level + 1) . '/* ' . $entry['comment'] . " */\n";
            continue;
        }

        $output .= str_repeat('  ', $level + 1)
            . $entry['property'] . ': ' . $entry['value'] . ';';

        if (isset($entry['comment_after'])) {
            $output .= ' /* ' . $entry['comment_after'] . ' */';
        }

        $output .= "\n";
    }

    return $output . $indent . "}\n";
}

function renderNodes(array $nodes, int $level = 0): string
{
    $output = '';

    foreach ($nodes as $node) {
        if ($node['type'] === 'comment') {
            $output .= str_repeat('  ', $level) . '/* ' . $node['text'] . " */\n";
        } elseif ($node['type'] === 'rule') {
            $output .= renderRule($node['selector'], $node['body'], $level);
        } elseif ($node['type'] === 'group') {
            $indent = str_repeat('  ', $level);
            $output .= $indent . $node['header'] . " {\n";
            $output .= renderNodes($node['children'], $level + 1);
            $output .= $indent . "}\n";
        }
    }

    return $output;
}

$document = [
    ['type' => 'comment', 'text' => 'Split View Layout'],
    [
        'type' => 'rule',
        'selector' => '.chat-split-container',
        'body' => [
            ['property' => 'display', 'value' => 'flex'],
            ['property' => 'gap', 'value' => '0'],
            ['property' => 'flex', 'value' => '1'],
            ['property' => 'min-height', 'value' => '0'],
            ['property' => 'height', 'value' => '100%'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.chat-main',
        'body' => [
            ['property' => 'min-width', 'value' => '312px'],
            ['property' => 'display', 'value' => 'flex'],
            ['property' => 'flex-direction', 'value' => 'column'],
            ['property' => 'overflow', 'value' => 'hidden'],
            ['comment' => 'Smooth transition when sidebar opens/closes'],
            ['property' => 'transition', 'value' => 'flex 250ms ease-out'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.chat-sidebar',
        'body' => [
            ['property' => 'flex', 'value' => '1'],
            ['property' => 'min-width', 'value' => '300px'],
            ['property' => 'border-left', 'value' => '1px solid var(--border)'],
            ['property' => 'display', 'value' => 'flex'],
            ['property' => 'flex-direction', 'value' => 'column'],
            ['property' => 'overflow', 'value' => 'hidden'],
            ['property' => 'animation', 'value' => 'slide-in 200ms ease-out'],
        ],
    ],
    [
        'type' => 'group',
        'header' => '@keyframes slide-in',
        'children' => [
            [
                'type' => 'rule',
                'selector' => 'from',
                'body' => [
                    ['property' => 'opacity', 'value' => '0'],
                    ['property' => 'transform', 'value' => 'translateX(20px)'],
                ],
            ],
            [
                'type' => 'rule',
                'selector' => 'to',
                'body' => [
                    ['property' => 'opacity', 'value' => '1'],
                    ['property' => 'transform', 'value' => 'translateX(0)'],
                ],
            ],
        ],
    ],
    ['type' => 'comment', 'text' => 'Sidebar Panel'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-panel',
        'body' => [
            ['property' => 'display', 'value' => 'flex'],
            ['property' => 'flex-direction', 'value' => 'column'],
            ['property' => 'height', 'value' => '100%'],
            ['property' => 'background', 'value' => 'var(--panel)'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-header',
        'body' => [
            ['property' => 'display', 'value' => 'flex'],
            ['property' => 'justify-content', 'value' => 'space-between'],
            ['property' => 'align-items', 'value' => 'center'],
            ['property' => 'padding', 'value' => '12px 16px'],
            ['property' => 'border-bottom', 'value' => '1px solid var(--border)'],
            ['property' => 'flex-shrink', 'value' => '0'],
            ['property' => 'position', 'value' => 'sticky'],
            ['property' => 'top', 'value' => '0'],
            ['property' => 'z-index', 'value' => '10'],
            ['property' => 'background', 'value' => 'var(--panel)'],
        ],
    ],
    ['type' => 'comment', 'text' => 'Smaller close button for sidebar'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-header .btn',
        'body' => [
            ['property' => 'padding', 'value' => '4px 8px'],
            ['property' => 'font-size', 'value' => '14px'],
            ['property' => 'min-width', 'value' => 'auto'],
            ['property' => 'line-height', 'value' => '1'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-title',
        'body' => [
            ['property' => 'font-weight', 'value' => '600'],
            ['property' => 'font-size', 'value' => '14px'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-content',
        'body' => [
            ['property' => 'flex', 'value' => '1'],
            ['property' => 'overflow', 'value' => 'auto'],
            ['property' => 'padding', 'value' => '16px'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown',
        'body' => [
            ['property' => 'font-size', 'value' => '14px'],
            ['property' => 'line-height', 'value' => '1.6'],
            ['property' => 'color', 'value' => 'var(--text)'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Headings ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(h1)',
        'body' => [
            ['property' => 'font-size', 'value' => '1.65em'],
            ['property' => 'font-weight', 'value' => '700'],
            ['property' => 'letter-spacing', 'value' => '-0.025em'],
            ['property' => 'margin', 'value' => '1.6em 0 0.6em'],
            ['property' => 'padding-bottom', 'value' => '0.35em'],
            ['property' => 'border-bottom', 'value' => '1px solid var(--border)'],
            ['property' => 'line-height', 'value' => '1.25'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(h2)',
        'body' => [
            ['property' => 'font-size', 'value' => '1.35em'],
            ['property' => 'font-weight', 'value' => '650'],
            ['property' => 'letter-spacing', 'value' => '-0.02em'],
            ['property' => 'margin', 'value' => '1.4em 0 0.5em'],
            ['property' => 'padding-bottom', 'value' => '0.25em'],
            ['property' => 'border-bottom', 'value' => '1px solid var(--border)'],
            ['property' => 'line-height', 'value' => '1.3'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(h3)',
        'body' => [
            ['property' => 'font-size', 'value' => '1.15em'],
            ['property' => 'font-weight', 'value' => '600'],
            ['property' => 'letter-spacing', 'value' => '-0.01em'],
            ['property' => 'margin', 'value' => '1.2em 0 0.4em'],
            ['property' => 'line-height', 'value' => '1.35'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(h4, h5, h6)',
        'body' => [
            ['property' => 'font-size', 'value' => '1em'],
            ['property' => 'font-weight', 'value' => '600'],
            ['property' => 'margin', 'value' => '1em 0 0.35em'],
            ['property' => 'line-height', 'value' => '1.4'],
            ['property' => 'color', 'value' => 'var(--text-strong)'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown > :where(h1, h2, h3, h4, h5, h6):first-child',
        'body' => [
            ['property' => 'margin-top', 'value' => '0'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Paragraphs & spacing ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(p, ul, ol, pre, blockquote, table, details)',
        'body' => [
            ['property' => 'margin', 'value' => '0'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(p + p, p + ul, p + ol, p + pre, p + blockquote, p + table, p + details)',
        'body' => [
            ['property' => 'margin-top', 'value' => '0.75em'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(h1 + p, h2 + p, h3 + p, h4 + p)',
        'body' => [
            ['property' => 'margin-top', 'value' => '0'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Lists ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(ul, ol)',
        'body' => [
            ['property' => 'padding-left', 'value' => '1.6em'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(li + li)',
        'body' => [
            ['property' => 'margin-top', 'value' => '0.3em'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(li > p)',
        'body' => [
            ['property' => 'margin-top', 'value' => '0.25em'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(li > ul, li > ol)',
        'body' => [
            ['property' => 'margin-top', 'value' => '0.25em'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Links ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(a)',
        'body' => [
            ['property' => 'color', 'value' => 'var(--accent)'],
            ['property' => 'text-decoration', 'value' => 'underline'],
            ['property' => 'text-underline-offset', 'value' => '2px'],
            ['property' => 'text-decoration-color', 'value' => 'color-mix(in srgb, var(--accent) 40%, transparent)'],
            ['property' => 'transition', 'value' => 'text-decoration-color var(--duration-fast) ease'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(a:hover)',
        'body' => [
            ['property' => 'text-decoration-color', 'value' => 'var(--accent)'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Inline code ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown code',
        'body' => [
            ['property' => 'font-family', 'value' => 'var(--mono)'],
            ['property' => 'font-size', 'value' => '0.88em'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(:not(pre) > code)',
        'body' => [
            ['property' => 'padding', 'value' => '0.15em 0.4em'],
            ['property' => 'border-radius', 'value' => 'var(--radius-sm)'],
            ['property' => 'background', 'value' => 'rgba(0, 0, 0, 0.12)'],
            ['property' => 'border', 'value' => '1px solid var(--border)'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => ':root[data-theme-mode="light"] .sidebar-markdown :where(:not(pre) > code)',
        'body' => [
            ['property' => 'background', 'value' => 'rgba(0, 0, 0, 0.06)'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Code blocks ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown pre',
        'body' => [
            ['property' => 'background', 'value' => 'rgba(0, 0, 0, 0.12)'],
            ['property' => 'border', 'value' => '1px solid var(--border)'],
            ['property' => 'border-radius', 'value' => 'var(--radius-md)'],
            ['property' => 'padding', 'value' => '14px 16px'],
            ['property' => 'overflow-x', 'value' => 'auto'],
            ['property' => 'margin-top', 'value' => '0.75em'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => ':root[data-theme-mode="light"] .sidebar-markdown pre',
        'body' => [
            ['property' => 'background', 'value' => 'rgba(0, 0, 0, 0.04)'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(pre code)',
        'body' => [
            ['property' => 'background', 'value' => 'none'],
            ['property' => 'border', 'value' => 'none'],
            ['property' => 'padding', 'value' => '0'],
            ['property' => 'font-size', 'value' => '12.5px'],
            ['property' => 'line-height', 'value' => '1.55'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Blockquotes ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(blockquote)',
        'body' => [
            ['property' => 'border-left', 'value' => '3px solid var(--border-strong)'],
            ['property' => 'padding', 'value' => '8px 14px'],
            ['property' => 'margin-left', 'value' => '0'],
            ['property' => 'margin-top', 'value' => '0.75em'],
            ['property' => 'color', 'value' => 'var(--muted)'],
            ['property' => 'background', 'value' => 'rgba(255, 255, 255, 0.02)'],
            ['property' => 'border-radius', 'value' => '0 var(--radius-sm) var(--radius-sm) 0'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => ':root[data-theme-mode="light"] .sidebar-markdown :where(blockquote)',
        'body' => [
            ['property' => 'background', 'value' => 'rgba(0, 0, 0, 0.025)'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(blockquote blockquote)',
        'body' => [
            ['property' => 'margin-top', 'value' => '8px'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Tables ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(table)',
        'body' => [
            ['property' => 'margin-top', 'value' => '0.75em'],
            ['property' => 'border-collapse', 'value' => 'collapse'],
            ['property' => 'width', 'value' => '100%'],
            ['property' => 'font-size', 'value' => '13px'],
            ['property' => 'display', 'value' => 'block'],
            ['property' => 'overflow-x', 'value' => 'auto'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(th, td)',
        'body' => [
            ['property' => 'border', 'value' => '1px solid var(--border)'],
            ['property' => 'padding', 'value' => '8px 12px'],
            ['property' => 'text-align', 'value' => 'left'],
            ['property' => 'vertical-align', 'value' => 'top'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(th)',
        'body' => [
            ['property' => 'font-weight', 'value' => '600'],
            ['property' => 'font-size', 'value' => '12px'],
            ['property' => 'color', 'value' => 'var(--muted)'],
            ['property' => 'background', 'value' => 'var(--secondary)'],
            ['property' => 'text-transform', 'value' => 'uppercase'],
            ['property' => 'letter-spacing', 'value' => '0.03em'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(tbody tr:hover)',
        'body' => [
            ['property' => 'background', 'value' => 'var(--bg-hover)'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Horizontal rules ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(hr)',
        'body' => [
            ['property' => 'border', 'value' => 'none'],
            ['property' => 'border-top', 'value' => '1px solid var(--border)'],
            ['property' => 'margin', 'value' => '1.5em 0'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Bold / italic ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(strong)',
        'body' => [
            ['property' => 'font-weight', 'value' => '600'],
            ['property' => 'color', 'value' => 'var(--text-strong)'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Images ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown .markdown-inline-image',
        'body' => [
            ['property' => 'display', 'value' => 'block'],
            ['property' => 'max-width', 'value' => '100%'],
            ['property' => 'max-height', 'value' => '420px'],
            ['property' => 'width', 'value' => 'auto'],
            ['property' => 'height', 'value' => 'auto'],
            ['property' => 'border', 'value' => '1px solid var(--border)'],
            ['property' => 'border-radius', 'value' => 'var(--radius-md)'],
            ['property' => 'background', 'value' => 'color-mix(in srgb, var(--secondary) 70%, transparent)'],
            ['property' => 'object-fit', 'value' => 'contain'],
            ['property' => 'margin-top', 'value' => '0.75em'],
        ],
    ],
    ['type' => 'comment', 'text' => '── Details / summary ──'],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(details)',
        'body' => [
            ['property' => 'margin-top', 'value' => '0.75em'],
            ['property' => 'border', 'value' => '1px solid var(--border)'],
            ['property' => 'border-radius', 'value' => 'var(--radius-md)'],
            ['property' => 'background', 'value' => 'var(--bg-elevated)'],
            ['property' => 'overflow', 'value' => 'hidden'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(summary)',
        'body' => [
            ['property' => 'cursor', 'value' => 'pointer'],
            ['property' => 'padding', 'value' => '8px 12px'],
            ['property' => 'font-weight', 'value' => '500'],
            ['property' => 'font-size', 'value' => '13px'],
            ['property' => 'user-select', 'value' => 'none'],
            ['property' => 'transition', 'value' => 'background var(--duration-fast) ease'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(summary:hover)',
        'body' => [
            ['property' => 'background', 'value' => 'var(--bg-hover)'],
        ],
    ],
    [
        'type' => 'rule',
        'selector' => '.sidebar-markdown :where(details[open] > :not(summary))',
        'body' => [
            ['property' => 'padding', 'value' => '0 12px 10px'],
        ],
    ],
    [
        'type' => 'group',
        'header' => '@media (max-width: 768px)',
        'children' => [
            [
                'type' => 'rule',
                'selector' => '.chat-split-container--open',
                'body' => [
                    ['property' => 'position', 'value' => 'fixed'],
                    ['property' => 'top', 'value' => '0'],
                    ['property' => 'left', 'value' => '0'],
                    ['property' => 'right', 'value' => '0'],
                    ['property' => 'bottom', 'value' => '0'],
                    ['property' => 'z-index', 'value' => '1000'],
                ],
            ],
            [
                'type' => 'rule',
                'selector' => '.chat-split-container--open .chat-main',
                'body' => [
                    ['property' => 'display', 'value' => 'none', 'comment_after' => 'Hide chat on mobile when sidebar open'],
                ],
            ],
            [
                'type' => 'rule',
                'selector' => '.chat-split-container--open .chat-sidebar',
                'body' => [
                    ['property' => 'width', 'value' => '100%'],
                    ['property' => 'min-width', 'value' => '0'],
                    ['property' => 'border-left', 'value' => 'none'],
                ],
            ],
        ],
    ],
];

if ($argc < 2) {
    fwrite(STDERR, "Usage: php " . $argv[0] . " <output-file>\n");
    exit(1);
}

$css = renderNodes($document);

if (file_put_contents($argv[1], $css) === false) {
    fwrite(STDERR, "Unable to write output file: " . $argv[1] . "\n");
    exit(1);
}
