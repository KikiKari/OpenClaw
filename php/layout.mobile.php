<?php
// abstraction-provenance: {"artifact_sha256": "caa2ef4419acb0520c11145fc5a339cca52e07ddf6c7113c5f4f08778ba18472", "source_sha256": "5712dd46fb92b3dc310552cb9baf6971767b66e882a9cb77625ed4ead9a18a79", "target_language": "php"}
// layout.mobile.css — portiert nach php
// Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/layout.mobile.css
// Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py
function cssComment(string $text): array
{
    return ['type' => 'comment', 'text' => $text];
}

function cssRule(array $selectors, array $declarations): array
{
    return [
        'type' => 'rule',
        'selectors' => $selectors,
        'declarations' => $declarations,
    ];
}

function cssMedia(string $query, array $children): array
{
    return [
        'type' => 'media',
        'query' => $query,
        'children' => $children,
    ];
}

function renderCssNode(array $node, int $depth = 0): string
{
    $indent = str_repeat('  ', $depth);

    if ($node['type'] === 'comment') {
        $lines = explode("\n", $node['text']);
        return $indent . '/*' . array_shift($lines) . "\n"
            . implode("\n", array_map(
                static fn(string $line): string => $indent . $line,
                $lines
            ))
            . "\n" . $indent . "*/\n";
    }

    if ($node['type'] === 'media') {
        $output = $indent . '@media ' . $node['query'] . " {\n";
        foreach ($node['children'] as $child) {
            $output .= renderCssNode($child, $depth + 1);
        }
        return $output . $indent . "}\n";
    }

    $output = $indent . implode(",\n" . $indent, $node['selectors']) . " {\n";
    foreach ($node['declarations'] as $property => $value) {
        $output .= str_repeat('  ', $depth + 1) . $property . ': ' . $value . ";\n";
    }
    return $output . $indent . "}\n";
}

$document = [
    cssComment(" ===========================================\n   Mobile Layout\n   =========================================== "),
    cssComment(" Tablet and smaller: switch the left nav to a slide-over drawer. "),
    cssMedia('(max-width: 1100px)', [
        cssRule(['.shell', '.shell--nav-collapsed'], [
            'grid-template-columns' => 'minmax(0, 1fr)',
            'grid-template-rows' => 'var(--shell-topbar-height) minmax(0, 1fr)',
            'grid-template-areas' => "\"topbar\" \"content\"",
        ]),
        cssRule(['.shell--chat-focus'], [
            'grid-template-rows' => 'var(--shell-topbar-height) minmax(0, 1fr)',
        ]),
        cssRule(['.shell-nav', '.shell--nav-collapsed .shell-nav'], [
            'position' => 'fixed',
            'top' => '0',
            'bottom' => '0',
            'left' => '0',
            'z-index' => '70',
            'width' => 'min(86vw, 320px)',
            'min-width' => '0',
            'border-right' => 'none',
            'box-shadow' => '0 30px 80px color-mix(in srgb, black 40%, transparent)',
            'transform' => 'translateX(-100%)',
            'opacity' => '0',
            'pointer-events' => 'none',
            'transition' => 'transform var(--shell-focus-duration) var(--shell-focus-ease), opacity var(--shell-focus-duration) var(--shell-focus-ease)',
        ]),
        cssRule(['.shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav'], [
            'width' => 'var(--shell-nav-rail-width)',
            'transform' => 'translateX(0)',
            'opacity' => '1',
            'pointer-events' => 'auto',
            'box-shadow' => 'none',
        ]),
        cssRule([
            '.shell--nav-drawer-open .shell-nav',
            '.shell--nav-collapsed.shell--nav-drawer-open .shell-nav',
        ], [
            'transform' => 'translateX(0)',
            'opacity' => '1',
            'pointer-events' => 'auto',
        ]),
        cssRule(['.shell-nav-backdrop'], [
            'display' => 'block',
            'position' => 'fixed',
            'inset' => '0',
            'z-index' => '65',
            'border' => '0',
            'background' => 'color-mix(in srgb, black 52%, transparent)',
            'opacity' => '0',
            'pointer-events' => 'none',
            'transition' => 'opacity var(--shell-focus-duration) var(--shell-focus-ease)',
        ]),
        cssRule(['.shell--nav-drawer-open .shell-nav-backdrop'], [
            'opacity' => '1',
            'pointer-events' => 'auto',
        ]),
        cssComment(" Show the hamburger toggle at the same breakpoint where the drawer takes over. "),
        cssRule(['.topbar-nav-toggle'], [
            'display' => 'inline-flex',
            'align-items' => 'center',
            'justify-content' => 'center',
            'width' => '38px',
            'height' => '38px',
            'padding' => '0',
            'border' => '1px solid color-mix(in srgb, var(--border) 84%, transparent)',
            'border-radius' => 'var(--radius-full)',
            'background' => 'color-mix(in srgb, var(--bg-elevated) 80%, transparent)',
            'color' => 'var(--muted)',
            'box-shadow' => 'inset 0 1px 0 color-mix(in srgb, white 8%, transparent)',
        ]),
        cssRule(['.sidebar', '.sidebar--collapsed'], [
            'width' => '100%',
            'min-width' => '0',
            'flex' => '1 1 auto',
            'flex-direction' => 'column',
            'align-items' => 'stretch',
            'border-right' => 'none',
        ]),
        cssRule(['.sidebar-shell', '.sidebar--collapsed .sidebar-shell'], [
            'padding' => '18px 16px 14px',
            'border-radius' => '0',
        ]),
        cssRule([
            '.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell',
            '.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell',
        ], [
            'padding' => '12px 8px 10px',
        ]),
        cssRule(['.sidebar-shell__header'], [
            'min-height' => '0',
            'padding' => '0 4px 16px',
        ]),
        cssRule(['.sidebar-shell__header .nav-collapse-toggle'], [
            'display' => 'none',
        ]),
        cssRule(['.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-shell__header'], [
            'justify-content' => 'center',
            'align-items' => 'center',
            'gap' => '0',
            'padding' => '0 2px 16px',
        ]),
        cssRule(['.sidebar-nav', '.sidebar--collapsed .sidebar-nav'], [
            'flex' => '1 1 auto',
            'display' => 'block',
            'padding' => '0',
            'overflow-x' => 'hidden',
            'overflow-y' => 'auto',
            'scrollbar-width' => 'none',
        ]),
        cssRule([
            '.sidebar-nav::-webkit-scrollbar',
            '.sidebar--collapsed .sidebar-nav::-webkit-scrollbar',
        ], [
            'display' => 'none',
        ]),
        cssRule(['.nav-section', '.sidebar--collapsed .nav-section'], [
            'display' => 'grid',
            'margin-bottom' => '16px',
        ]),
        cssRule([
            '.sidebar-nav .nav-section__label',
            '.sidebar--collapsed .nav-section__label',
        ], [
            'display' => 'flex',
        ]),
        cssRule(['.nav-item', '.sidebar--collapsed .nav-item'], [
            'margin' => '0',
            'min-height' => '40px',
            'padding' => '0 12px',
            'font-size' => '13px',
            'border-radius' => 'var(--radius-md)',
            'white-space' => 'nowrap',
            'flex' => '0 0 auto',
            'width' => 'auto',
        ]),
        cssRule(['.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item'], [
            'justify-content' => 'center',
            'width' => '44px',
            'min-height' => '44px',
            'padding' => '0',
            'margin' => '0 auto',
            'border-radius' => 'var(--radius-lg)',
        ]),
        cssRule([
            '.sidebar--collapsed .nav-item--active::before',
            '.sidebar--collapsed .nav-item.active::before',
        ], [
            'content' => 'none',
        ]),
        cssRule([
            '.sidebar--collapsed .nav-item__text',
            '.sidebar--collapsed .nav-item__external-icon',
        ], [
            'display' => 'inline-flex',
        ]),
        cssRule([
            '.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__text',
            '.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item__external-icon',
        ], [
            'display' => 'none',
        ]),
        cssRule([
            '.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item--active::before',
            '.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .nav-item.active::before',
        ], [
            'content' => '""',
            'position' => 'absolute',
            'left' => '8px',
            'top' => '10px',
            'bottom' => '10px',
            'width' => '3px',
            'border-radius' => 'var(--radius-full)',
            'background' => 'color-mix(in srgb, var(--accent) 86%, transparent)',
            'box-shadow' => '0 0 14px color-mix(in srgb, var(--accent) 34%, transparent)',
        ]),
        cssRule(['.sidebar--collapsed .sidebar-shell__footer'], [
            'padding' => '12px 8px 0',
        ]),
        cssRule(['.sidebar--collapsed .sidebar-version'], [
            'width' => 'auto',
            'min-height' => '40px',
            'padding' => '0 12px',
        ]),
        cssRule(['.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-shell__footer'], [
            'padding' => '8px 0 2px',
        ]),
        cssRule(['.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar--collapsed .sidebar-version'], [
            'width' => '44px',
            'min-height' => '44px',
            'padding' => '0',
            'justify-content' => 'center',
        ]),
        cssRule(['.shell--nav-collapsed:not(.shell--nav-drawer-open) .sidebar-mode-switch'], [
            'display' => 'none',
        ]),
    ]),
    cssComment(' Mobile-specific styles '),
    cssMedia('(max-width: 768px)', [
        cssRule(['.shell'], [
            '--shell-pad' => '8px',
            '--shell-gap' => '8px',
        ]),
        cssComment(' Topbar '),
        cssRule(['.topbar'], [
            'padding' => '10px 12px',
            'min-height' => 'auto',
        ]),
        cssRule(['.topnav-shell'], [
            'flex-wrap' => 'wrap',
            'gap' => '10px',
        ]),
        cssRule(['.topnav-shell__actions'], [
            'min-width' => '0',
            'flex' => '1 1 auto',
            'justify-content' => 'space-between',
            'gap' => '10px',
            'align-items' => 'stretch',
        ]),
        cssRule(['.topnav-shell__content'], [
            'display' => 'none',
            'width' => '100%',
        ]),
        cssRule(['.topbar-nav-toggle'], [
            'display' => 'inline-flex',
            'align-items' => 'center',
            'justify-content' => 'center',
            'flex-shrink' => '0',
            'width' => '38px',
            'height' => '38px',
            'padding' => '0',
            'border' => '1px solid color-mix(in srgb, var(--border) 84%, transparent)',
            'border-radius' => 'var(--radius-full)',
            'background' => 'color-mix(in srgb, var(--bg-elevated) 80%, transparent)',
            'color' => 'var(--muted)',
            'box-shadow' => 'inset 0 1px 0 color-mix(in srgb, white 8%, transparent)',
        ]),
        cssRule(['.topbar-status'], [
            'gap' => '6px',
            'width' => 'auto',
            'flex-wrap' => 'nowrap',
        ]),
        cssRule(['.topbar-search'], [
            'min-width' => '0',
            'flex' => '1',
        ]),
        cssRule(['.topbar-theme-mode'], [
            'display' => 'none',
        ]),
        cssRule(['.sidebar-mode-switch'], [
            'display' => 'block',
        ]),
        cssRule(['.sidebar-mode-switch .topbar-theme-mode'], [
            'display' => 'inline-flex',
            'width' => '100%',
            'justify-content' => 'center',
        ]),
        cssRule(['.topbar-status .pill'], [
            'padding' => '4px 8px',
            'font-size' => '11px',
            'gap' => '4px',
        ]),
        cssRule(['.topbar-status .pill .mono'], [
            'display' => 'none',
        ]),
        cssRule(['.topbar-status .pill span:nth-child(2)'], [
            'display' => 'none',
        ]),
        cssRule(['.shell-nav', '.shell--nav-collapsed .shell-nav'], [
            'width' => 'min(92vw, 320px)',
        ]),
        cssRule(['.shell--nav-collapsed:not(.shell--nav-drawer-open) .shell-nav'], [
            'width' => '78px',
        ]),
        cssRule(['.sidebar-shell', '.sidebar--collapsed .sidebar-shell'], [
            'padding' => '16px 14px 12px',
        ]),
        cssRule(['.nav-item', '.sidebar--collapsed .nav-item'], [
            'font-size' => '12px',
        ]),
        cssComment(' Content '),
        cssRule(['.content-header'], [
            'display' => 'none',
        ]),
        cssComment(' Hide the entire content-header on mobile chat — controls are in mobile gear menu '),
        cssRule(['.content--chat .content-header'], [
            'display' => 'none',
        ]),
        cssRule(['.content--chat'], [
            'gap' => '2px',
        ]),
        cssComment(' Show the mobile gear toggle (lives in topbar now) '),
        cssRule(['.chat-mobile-controls-wrapper'], [
            'display' => 'flex',
            'position' => 'relative',
        ]),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-mobile-toggle'], [
            'display' => 'flex',
        ]),
        cssComment(' The dropdown panel — anchored below the gear in topbar '),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-dropdown'], [
            'display' => 'none',
            'position' => 'absolute',
            'top' => '100%',
            'right' => '0',
            'z-index' => '100',
            'background' => 'var(--card, #161b22)',
            'border' => '1px solid var(--border, #30363d)',
            'border-radius' => 'var(--radius-md)',
            'padding' => '8px',
            'box-shadow' => '0 8px 24px rgba(0, 0, 0, 0.4)',
            'flex-direction' => 'column',
            'gap' => '4px',
            'min-width' => '220px',
        ]),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-dropdown.open'], [
            'display' => 'flex',
        ]),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls'], [
            'display' => 'flex',
            'flex-direction' => 'column',
            'gap' => '4px',
            'width' => '100%',
        ]),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session'], [
            'min-width' => 'unset',
            'max-width' => 'unset',
            'width' => '100%',
        ]),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__session select'], [
            'width' => '100%',
            'font-size' => '14px',
            'padding' => '10px 12px',
        ]),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-dropdown .chat-controls__thinking'], [
            'display' => 'flex',
            'flex-direction' => 'row',
            'gap' => '6px',
            'padding' => '4px 0',
            'justify-content' => 'center',
        ]),
        cssRule(['.chat-mobile-controls-wrapper .chat-controls-dropdown .btn--icon'], [
            'min-width' => '44px',
            'height' => '44px',
        ]),
        cssRule(['.content'], [
            'padding' => '4px 4px 16px',
            'gap' => '12px',
        ]),
        cssComment(' Cards '),
        cssRule(['.card'], [
            'padding' => '12px',
            'border-radius' => 'var(--radius-md)',
        ]),
        cssRule(['.card-title'], [
            'font-size' => '13px',
        ]),
        cssComment(' Stats '),
        cssRule(['.stat-grid'], [
            'gap' => '8px',
            'grid-template-columns' => 'repeat(2, 1fr)',
        ]),
        cssRule(['.stat'], [
            'padding' => '10px',
            'border-radius' => 'var(--radius-md)',
        ]),
        cssRule(['.stat-label'], [
            'font-size' => '11px',
        ]),
        cssRule(['.stat-value'], [
            'font-size' => '18px',
        ]),
        cssComment(' Notes '),
        cssRule(['.note-grid'], [
            'grid-template-columns' => '1fr',
            'gap' => '8px',
        ]),
        cssComment(' Forms '),
        cssRule(['.form-grid'], [
            'grid-template-columns' => '1fr',
            'gap' => '10px',
        ]),
        cssRule(['.field input', '.field textarea', '.field select'], [
            'padding' => '8px 10px',
            'border-radius' => 'var(--radius-md)',
            'font-size' => '14px',
        ]),
        cssComment(' Buttons '),
        cssRule(['.btn'], [
            'padding' => '8px 12px',
            'font-size' => '12px',
        ]),
        cssComment(' Pills '),
        cssRule(['.pill'], [
            'padding' => '4px 10px',
            'font-size' => '12px',
        ]),
        cssComment(' Chat '),
        cssRule(['.chat-header'], [
            'flex-direction' => 'column',
            'align-items' => 'stretch',
            'gap' => '8px',
        ]),
        cssRule(['.chat-header__left'], [
            'flex-direction' => 'column',
            'align-items' => 'stretch',
        ]),
        cssRule(['.chat-header__right'], [
            'justify-content' => 'space-between',
        ]),
        cssRule(['.chat-session'], [
            'min-width' => 'unset',
            'width' => '100%',
        ]),
        cssRule(['.chat-thread'], [
            'margin-top' => '0',
            'padding' => '0 8px 12px',
        ]),
        cssRule(['.chat-msg'], [
            'max-width' => '90%',
        ]),
        cssRule(['.chat-bubble'], [
            'padding' => '8px 12px',
            'border-radius' => 'var(--radius-md)',
        ]),
        cssRule(['.chat-compose'], [
            'gap' => '8px',
        ]),
        cssRule(['.chat-compose__field textarea'], [
            'min-height' => '60px',
            'padding' => '8px 10px',
            'border-radius' => 'var(--radius-md)',
            'font-size' => '14px',
        ]),
        cssRule(['.agent-chat__input'], [
            'margin' => '0 8px 10px',
        ]),
        cssRule(['.agent-chat__toolbar'], [
            'padding' => '4px 8px',
        ]),
        cssRule(['.agent-chat__input-btn', '.agent-chat__toolbar .btn--ghost'], [
            'width' => '28px',
            'height' => '28px',
        ]),
        cssRule(['.agent-chat__input-btn svg', '.agent-chat__toolbar .btn--ghost svg'], [
            'width' => '14px',
            'height' => '14px',
        ]),
        cssComment(' Log stream '),
        cssRule(['.log-stream'], [
            'border-radius' => 'var(--radius-md)',
            'max-height' => '380px',
        ]),
        cssRule(['.log-row'], [
            'grid-template-columns' => '1fr',
            'gap' => '4px',
            'padding' => '8px',
        ]),
        cssRule(['.log-time'], [
            'font-size' => '10px',
        ]),
        cssRule(['.log-level'], [
            'font-size' => '9px',
        ]),
        cssRule(['.log-subsystem'], [
            'font-size' => '11px',
        ]),
        cssRule(['.log-message'], [
            'font-size' => '12px',
        ]),
        cssComment(' Lists '),
        cssRule(['.list-item'], [
            'padding' => '10px',
            'border-radius' => 'var(--radius-md)',
        ]),
        cssRule(['.list-title'], [
            'font-size' => '13px',
        ]),
        cssRule(['.list-sub'], [
            'font-size' => '11px',
        ]),
        cssComment(' Code blocks '),
        cssRule(['.code-block'], [
            'padding' => '8px',
            'border-radius' => 'var(--radius-md)',
            'font-size' => '11px',
        ]),
        cssRule(['.theme-orb__trigger'], [
            'width' => '26px',
            'height' => '26px',
            'font-size' => '13px',
        ]),
    ]),
    cssComment(' Small mobile '),
    cssMedia('(max-width: 400px)', [
        cssRule(['.shell'], [
            '--shell-pad' => '4px',
        ]),
        cssRule(['.topbar'], [
            'padding' => '8px 10px',
        ]),
        cssRule(['.brand-title'], [
            'font-size' => '13px',
        ]),
        cssRule(['.nav-item'], [
            'padding' => '6px 8px',
            'font-size' => '11px',
        ]),
        cssRule(['.content'], [
            'padding' => '4px 4px 12px',
            'gap' => '10px',
        ]),
        cssRule(['.card'], [
            'padding' => '10px',
        ]),
        cssRule(['.stat'], [
            'padding' => '8px',
        ]),
        cssRule(['.stat-value'], [
            'font-size' => '16px',
        ]),
        cssRule(['.chat-bubble'], [
            'padding' => '8px 10px',
        ]),
        cssRule(['.chat-compose__field textarea'], [
            'min-height' => '52px',
            'padding' => '8px 10px',
            'font-size' => '13px',
        ]),
        cssRule(['.btn'], [
            'padding' => '6px 10px',
            'font-size' => '11px',
        ]),
        cssRule(['.topbar-status .pill'], [
            'padding' => '3px 6px',
            'font-size' => '10px',
        ]),
        cssRule(['.theme-orb__trigger'], [
            'width' => '24px',
            'height' => '24px',
            'font-size' => '12px',
        ]),
    ]),
    cssComment(" ===========================================\n   Sessions table – responsive column hiding\n   =========================================== "),
    cssComment(' nth-child is 1-based and includes the checkbox column (col 1). '),
    cssComment(' ≤1400px: hide Verbose (col 9) and Reasoning (col 10) '),
    cssMedia('(max-width: 1400px)', [
        cssRule([
            '.data-table th:nth-child(9)',
            '.data-table td:nth-child(9)',
            '.data-table th:nth-child(10)',
            '.data-table td:nth-child(10)',
        ], [
            'display' => 'none',
        ]),
    ]),
    cssComment(' ≤1100px: also hide Fast (col 8) and Kind (col 4) '),
    cssMedia('(max-width: 1100px)', [
        cssRule([
            '.data-table th:nth-child(4)',
            '.data-table td:nth-child(4)',
            '.data-table th:nth-child(8)',
            '.data-table td:nth-child(8)',
        ], [
            'display' => 'none',
        ]),
        cssRule(['.data-table th', '.data-table td'], [
            'padding' => '8px 10px',
        ]),
    ]),
    cssComment(' ≤900px: also hide Thinking (col 7) and Label (col 3) '),
    cssMedia('(max-width: 900px)', [
        cssRule([
            '.data-table th:nth-child(3)',
            '.data-table td:nth-child(3)',
            '.data-table th:nth-child(7)',
            '.data-table td:nth-child(7)',
        ], [
            'display' => 'none',
        ]),
    ]),
    cssComment(' ≤768px: also hide Tokens (col 6); tighten padding; stack pagination '),
    cssMedia('(max-width: 768px)', [
        cssRule(['.data-table th:nth-child(6)', '.data-table td:nth-child(6)'], [
            'display' => 'none',
        ]),
        cssRule(['.data-table th', '.data-table td'], [
            'padding' => '8px 6px',
            'font-size' => '12px',
        ]),
        cssRule(['.data-table-pagination'], [
            'flex-direction' => 'column',
            'align-items' => 'stretch',
            'gap' => '8px',
            'padding' => '10px 8px',
        ]),
        cssRule(['.data-table-pagination__info'], [
            'text-align' => 'center',
        ]),
        cssRule(['.data-table-pagination__controls'], [
            'justify-content' => 'center',
        ]),
        cssRule(['.data-table-search input'], [
            'font-size' => '14px',
            'padding' => '8px 10px',
        ]),
        cssRule(['.data-table-wrapper'], [
            'border-radius' => 'var(--radius-sm)',
        ]),
        cssRule(['.session-key-cell'], [
            'max-width' => '200px',
        ]),
        cssRule([
            '.session-key-cell .session-link',
            '.session-key-cell .session-key-display-name',
        ], [
            'overflow' => 'hidden',
            'text-overflow' => 'ellipsis',
            'white-space' => 'nowrap',
            'overflow-wrap' => 'normal',
            'word-break' => 'normal',
        ]),
        cssRule(['.filters'], [
            'flex-wrap' => 'wrap',
            'gap' => '8px',
        ]),
    ]),
    cssComment(' ≤500px: tighten further, truncate key column '),
    cssMedia('(max-width: 500px)', [
        cssRule(['.data-table th', '.data-table td'], [
            'padding' => '6px 4px',
            'font-size' => '11px',
        ]),
        cssRule(['.session-key-cell'], [
            'max-width' => '140px',
        ]),
    ]),
];

$css = '';
foreach ($document as $node) {
    $css .= renderCssNode($node);
}

if ($argc < 2) {
    fwrite(STDERR, "Usage: php " . $argv[0] . " <output-file>\n");
    exit(1);
}

$bytes = file_put_contents($argv[1], $css);
if ($bytes === false) {
    fwrite(STDERR, "Could not write output file: " . $argv[1] . "\n");
    exit(1);
}
