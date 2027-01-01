#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "89fd12fbf7e3dc16b1feef67f9d2c59335a7524c3f443f047c8d3f741edd0b50", "source_sha256": "495ea0a0b976b10360709637ad086ec1b1fd4496c479c1d93db8b3acf95f1318", "target_language": "perl6"}
# sidebar.css — portiert nach perl6
# Quelle: css, Manager: sidebar.css
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

sub comment(Str:D $text) {
    { kind => 'comment', text => $text }
}

sub rule(Str:D $selector, *@decls) {
    { kind => 'rule', selector => $selector, decls => @decls.Array }
}

sub at-rule(Str:D $header, *@children) {
    { kind => 'at-rule', header => $header, children => @children.Array }
}

sub render-node($node, Int:D $level = 0 --> Str) {
    my $indent = '  ' x $level;

    if $node<kind> eq 'comment' {
        return $indent ~ '/* ' ~ $node<text> ~ ' */';
    }

    if $node<kind> eq 'rule' {
        my @lines = $indent ~ $node<selector> ~ ' {';
        for $node<decls>.list -> $decl {
            @lines.push(('  ' x ($level + 1)) ~ $decl);
        }
        @lines.push($indent ~ '}');
        return @lines.join("\n");
    }

    my @lines = $indent ~ $node<header> ~ ' {';
    for $node<children>.list -> $child {
        @lines.push(render-node($child, $level + 1));
    }
    @lines.push($indent ~ '}');
    return @lines.join("\n");
}

my @document;

@document.push(comment('Split View Layout'));
@document.push(rule('.chat-split-container',
    'display: flex;',
    'gap: 0;',
    'flex: 1;',
    'min-height: 0;',
    'height: 100%;'
));
@document.push(rule('.chat-main',
    'min-width: 312px;',
    'display: flex;',
    'flex-direction: column;',
    'overflow: hidden;',
    'transition: flex 250ms ease-out; /* Smooth transition when sidebar opens/closes */'
));
@document.push(rule('.chat-sidebar',
    'flex: 1;',
    'min-width: 300px;',
    'border-left: 1px solid var(--border);',
    'display: flex;',
    'flex-direction: column;',
    'overflow: hidden;',
    'animation: slide-in 200ms ease-out;'
));
@document.push(at-rule('@keyframes slide-in',
    rule('from',
        'opacity: 0;',
        'transform: translateX(20px);'
    ),
    rule('to',
        'opacity: 1;',
        'transform: translateX(0);'
    )
));

@document.push(comment('Sidebar Panel'));
@document.push(rule('.sidebar-panel',
    'display: flex;',
    'flex-direction: column;',
    'height: 100%;',
    'background: var(--panel);'
));
@document.push(rule('.sidebar-header',
    'display: flex;',
    'justify-content: space-between;',
    'align-items: center;',
    'padding: 12px 16px;',
    'border-bottom: 1px solid var(--border);',
    'flex-shrink: 0;',
    'position: sticky;',
    'top: 0;',
    'z-index: 10;',
    'background: var(--panel);'
));

@document.push(comment('Smaller close button for sidebar'));
@document.push(rule('.sidebar-header .btn',
    'padding: 4px 8px;',
    'font-size: 14px;',
    'min-width: auto;',
    'line-height: 1;'
));
@document.push(rule('.sidebar-title',
    'font-weight: 600;',
    'font-size: 14px;'
));
@document.push(rule('.sidebar-content',
    'flex: 1;',
    'overflow: auto;',
    'padding: 16px;'
));
@document.push(rule('.sidebar-markdown',
    'font-size: 14px;',
    'line-height: 1.6;',
    'color: var(--text);'
));

@document.push(comment('── Headings ──'));
@document.push(rule('.sidebar-markdown :where(h1)',
    'font-size: 1.65em;',
    'font-weight: 700;',
    'letter-spacing: -0.025em;',
    'margin: 1.6em 0 0.6em;',
    'padding-bottom: 0.35em;',
    'border-bottom: 1px solid var(--border);',
    'line-height: 1.25;'
));
@document.push(rule('.sidebar-markdown :where(h2)',
    'font-size: 1.35em;',
    'font-weight: 650;',
    'letter-spacing: -0.02em;',
    'margin: 1.4em 0 0.5em;',
    'padding-bottom: 0.25em;',
    'border-bottom: 1px solid var(--border);',
    'line-height: 1.3;'
));
@document.push(rule('.sidebar-markdown :where(h3)',
    'font-size: 1.15em;',
    'font-weight: 600;',
    'letter-spacing: -0.01em;',
    'margin: 1.2em 0 0.4em;',
    'line-height: 1.35;'
));
@document.push(rule('.sidebar-markdown :where(h4, h5, h6)',
    'font-size: 1em;',
    'font-weight: 600;',
    'margin: 1em 0 0.35em;',
    'line-height: 1.4;',
    'color: var(--text-strong);'
));
@document.push(rule('.sidebar-markdown > :where(h1, h2, h3, h4, h5, h6):first-child',
    'margin-top: 0;'
));

@document.push(comment('── Paragraphs & spacing ──'));
@document.push(rule('.sidebar-markdown :where(p, ul, ol, pre, blockquote, table, details)',
    'margin: 0;'
));
@document.push(rule('.sidebar-markdown :where(p + p, p + ul, p + ol, p + pre, p + blockquote, p + table, p + details)',
    'margin-top: 0.75em;'
));
@document.push(rule('.sidebar-markdown :where(h1 + p, h2 + p, h3 + p, h4 + p)',
    'margin-top: 0;'
));

@document.push(comment('── Lists ──'));
@document.push(rule('.sidebar-markdown :where(ul, ol)',
    'padding-left: 1.6em;'
));
@document.push(rule('.sidebar-markdown :where(li + li)',
    'margin-top: 0.3em;'
));
@document.push(rule('.sidebar-markdown :where(li > p)',
    'margin-top: 0.25em;'
));
@document.push(rule('.sidebar-markdown :where(li > ul, li > ol)',
    'margin-top: 0.25em;'
));

@document.push(comment('── Links ──'));
@document.push(rule('.sidebar-markdown :where(a)',
    'color: var(--accent);',
    'text-decoration: underline;',
    'text-underline-offset: 2px;',
    'text-decoration-color: color-mix(in srgb, var(--accent) 40%, transparent);',
    'transition: text-decoration-color var(--duration-fast) ease;'
));
@document.push(rule('.sidebar-markdown :where(a:hover)',
    'text-decoration-color: var(--accent);'
));

@document.push(comment('── Inline code ──'));
@document.push(rule('.sidebar-markdown code',
    'font-family: var(--mono);',
    'font-size: 0.88em;'
));
@document.push(rule('.sidebar-markdown :where(:not(pre) > code)',
    'padding: 0.15em 0.4em;',
    'border-radius: var(--radius-sm);',
    'background: rgba(0, 0, 0, 0.12);',
    'border: 1px solid var(--border);'
));
@document.push(rule(':root[data-theme-mode="light"] .sidebar-markdown :where(:not(pre) > code)',
    'background: rgba(0, 0, 0, 0.06);'
));

@document.push(comment('── Code blocks ──'));
@document.push(rule('.sidebar-markdown pre',
    'background: rgba(0, 0, 0, 0.12);',
    'border: 1px solid var(--border);',
    'border-radius: var(--radius-md);',
    'padding: 14px 16px;',
    'overflow-x: auto;',
    'margin-top: 0.75em;'
));
@document.push(rule(':root[data-theme-mode="light"] .sidebar-markdown pre',
    'background: rgba(0, 0, 0, 0.04);'
));
@document.push(rule('.sidebar-markdown :where(pre code)',
    'background: none;',
    'border: none;',
    'padding: 0;',
    'font-size: 12.5px;',
    'line-height: 1.55;'
));

@document.push(comment('── Blockquotes ──'));
@document.push(rule('.sidebar-markdown :where(blockquote)',
    'border-left: 3px solid var(--border-strong);',
    'padding: 8px 14px;',
    'margin-left: 0;',
    'margin-top: 0.75em;',
    'color: var(--muted);',
    'background: rgba(255, 255, 255, 0.02);',
    'border-radius: 0 var(--radius-sm) var(--radius-sm) 0;'
));
@document.push(rule(':root[data-theme-mode="light"] .sidebar-markdown :where(blockquote)',
    'background: rgba(0, 0, 0, 0.025);'
));
@document.push(rule('.sidebar-markdown :where(blockquote blockquote)',
    'margin-top: 8px;'
));

@document.push(comment('── Tables ──'));
@document.push(rule('.sidebar-markdown :where(table)',
    'margin-top: 0.75em;',
    'border-collapse: collapse;',
    'width: 100%;',
    'font-size: 13px;',
    'display: block;',
    'overflow-x: auto;'
));
@document.push(rule('.sidebar-markdown :where(th, td)',
    'border: 1px solid var(--border);',
    'padding: 8px 12px;',
    'text-align: left;',
    'vertical-align: top;'
));
@document.push(rule('.sidebar-markdown :where(th)',
    'font-weight: 600;',
    'font-size: 12px;',
    'color: var(--muted);',
    'background: var(--secondary);',
    'text-transform: uppercase;',
    'letter-spacing: 0.03em;'
));
@document.push(rule('.sidebar-markdown :where(tbody tr:hover)',
    'background: var(--bg-hover);'
));

@document.push(comment('── Horizontal rules ──'));
@document.push(rule('.sidebar-markdown :where(hr)',
    'border: none;',
    'border-top: 1px solid var(--border);',
    'margin: 1.5em 0;'
));

@document.push(comment('── Bold / italic ──'));
@document.push(rule('.sidebar-markdown :where(strong)',
    'font-weight: 600;',
    'color: var(--text-strong);'
));

@document.push(comment('── Images ──'));
@document.push(rule('.sidebar-markdown .markdown-inline-image',
    'display: block;',
    'max-width: 100%;',
    'max-height: 420px;',
    'width: auto;',
    'height: auto;',
    'border: 1px solid var(--border);',
    'border-radius: var(--radius-md);',
    'background: color-mix(in srgb, var(--secondary) 70%, transparent);',
    'object-fit: contain;',
    'margin-top: 0.75em;'
));

@document.push(comment('── Details / summary ──'));
@document.push(rule('.sidebar-markdown :where(details)',
    'margin-top: 0.75em;',
    'border: 1px solid var(--border);',
    'border-radius: var(--radius-md);',
    'background: var(--bg-elevated);',
    'overflow: hidden;'
));
@document.push(rule('.sidebar-markdown :where(summary)',
    'cursor: pointer;',
    'padding: 8px 12px;',
    'font-weight: 500;',
    'font-size: 13px;',
    'user-select: none;',
    'transition: background var(--duration-fast) ease;'
));
@document.push(rule('.sidebar-markdown :where(summary:hover)',
    'background: var(--bg-hover);'
));
@document.push(rule('.sidebar-markdown :where(details[open] > :not(summary))',
    'padding: 0 12px 10px;'
));

@document.push(at-rule('@media (max-width: 768px)',
    comment('Mobile: Full-screen modal'),
    rule('.chat-split-container--open',
        'position: fixed;',
        'top: 0;',
        'left: 0;',
        'right: 0;',
        'bottom: 0;',
        'z-index: 1000;'
    ),
    rule('.chat-split-container--open .chat-main',
        'display: none; /* Hide chat on mobile when sidebar open */'
    ),
    rule('.chat-split-container--open .chat-sidebar',
        'width: 100%;',
        'min-width: 0;',
        'border-left: none;'
    )
));

if @*ARGS.elems != 1 {
    die "Usage: raku sidebar.raku OUTPUT.css\n";
}

my $css = @document.map({ render-node($_) }).join("\n\n") ~ "\n";
@*ARGS[0].IO.spurt($css);
