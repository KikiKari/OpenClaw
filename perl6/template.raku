#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "e8aca9a9bad49dacf7617c3440a1f157b3091b0404fed70979f9de3a3684f45d", "source_sha256": "63ac92b2e676f13e73b08c12a07b49d94bcdbf50b4502d0dedb1930c65ca036e", "target_language": "perl6"}
# template.css — portiert nach perl6
# Quelle: css, Manager: template.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

sub declaration(Str:D $text --> Str) {
    $text
}

sub comment(Str:D $text) {
    %(kind => 'comment', text => $text)
}

sub rule(Str:D $selector, *@items) {
    %(kind => 'rule', selector => $selector, items => @items.Array)
}

sub group(Str:D $header, $children) {
    %(kind => 'group', header => $header, children => $children)
}

sub render-node($node, Int:D $level = 0 --> Str) {
    my $indent = '  ' x $level;

    if $node<kind> eq 'comment' {
        return $indent ~ '/* ' ~ $node<text> ~ ' */';
    }

    if $node<kind> eq 'group' {
        my @lines = $indent ~ $node<header> ~ ' {';
        for $node<children>.list -> $child {
            @lines.push(render-node($child, $level + 1));
        }
        @lines.push($indent ~ '}');
        return @lines.join("\n");
    }

    my @lines = $indent ~ $node<selector> ~ ' {';
    for $node<items>.list -> $item {
        if $item ~~ Str {
            @lines.push(('  ' x ($level + 1)) ~ $item ~ ';');
        } else {
            @lines.push(render-node($item, $level + 1));
        }
    }
    @lines.push($indent ~ '}');
    return @lines.join("\n");
}

my @css = (
    rule(':root',
        comment('{{THEME_VARS}}'),
        comment('{{BODY_BG_DECL}}'),
        comment('{{CONTAINER_BG_DECL}}'),
        comment('{{INFO_BG_DECL}}'),
    ),

    rule('*',
        'margin: 0',
        'padding: 0',
        'box-sizing: border-box',
    ),

    rule(':root',
        '--line-height: 18px',
    ),

    rule('body',
        q[font-family: ui-monospace, "Cascadia Code", "Source Code Pro", Menlo, Consolas, "DejaVu Sans Mono", monospace],
        'font-size: 12px',
        'line-height: var(--line-height)',
        'color: var(--text)',
        'background: var(--body-bg)',
    ),

    rule('#app',
        'display: flex',
        'min-height: 100vh',
    ),

    comment('Sidebar'),

    rule('#sidebar',
        'width: 400px',
        'background: var(--container-bg)',
        'flex-shrink: 0',
        'display: flex',
        'flex-direction: column',
        'position: sticky',
        'top: 0',
        'height: 100vh',
        'border-right: 1px solid var(--dim)',
    ),

    rule('.sidebar-header',
        'padding: 8px 12px',
        'flex-shrink: 0',
    ),

    rule('.sidebar-controls',
        'padding: 8px 8px 4px 8px',
    ),

    rule('.sidebar-search',
        'width: 100%',
        'box-sizing: border-box',
        'padding: 4px 8px',
        'font-size: 11px',
        'font-family: inherit',
        'background: var(--body-bg)',
        'color: var(--text)',
        'border: 1px solid var(--dim)',
        'border-radius: 3px',
    ),

    rule('.sidebar-filters',
        'display: flex',
        'padding: 4px 8px 8px 8px',
        'gap: 4px',
        'align-items: center',
        'flex-wrap: wrap',
    ),

    rule('.sidebar-search:focus',
        'outline: none',
        'border-color: var(--accent)',
    ),

    rule('.sidebar-search::placeholder',
        'color: var(--muted)',
    ),

    rule('.filter-btn',
        'padding: 3px 8px',
        'font-size: 10px',
        'font-family: inherit',
        'background: transparent',
        'color: var(--muted)',
        'border: 1px solid var(--dim)',
        'border-radius: 3px',
        'cursor: pointer',
    ),

    rule('.filter-btn:hover',
        'color: var(--text)',
        'border-color: var(--text)',
    ),

    rule('.filter-btn.active',
        'background: var(--accent)',
        'color: var(--body-bg)',
        'border-color: var(--accent)',
    ),

    rule('.sidebar-close',
        'display: none',
        'padding: 3px 8px',
        'font-size: 12px',
        'font-family: inherit',
        'background: transparent',
        'color: var(--muted)',
        'border: 1px solid var(--dim)',
        'border-radius: 3px',
        'cursor: pointer',
        'margin-left: auto',
    ),

    rule('.sidebar-close:hover',
        'color: var(--text)',
        'border-color: var(--text)',
    ),

    rule('.tree-container',
        'flex: 1',
        'overflow: auto',
        'padding: 4px 0',
    ),

    rule('.tree-node',
        'padding: 0 8px',
        'cursor: pointer',
        'display: flex',
        'align-items: baseline',
        'font-size: 11px',
        'line-height: 13px',
        'white-space: nowrap',
    ),

    rule('.tree-node:hover',
        'background: var(--selectedBg)',
    ),

    rule('.tree-node.active',
        'background: var(--selectedBg)',
    ),

    rule('.tree-node.active .tree-content',
        'font-weight: bold',
    ),

    rule('.tree-node.in-path',
        'background: color-mix(in srgb, var(--accent) 10%, transparent)',
    ),

    rule('.tree-node:not(.in-path)',
        'opacity: 0.5',
    ),

    rule('.tree-node:not(.in-path):hover',
        'opacity: 1',
    ),

    rule('.tree-prefix',
        'color: var(--muted)',
        'flex-shrink: 0',
        'font-family: monospace',
        'white-space: pre',
    ),

    rule('.tree-marker',
        'color: var(--accent)',
        'flex-shrink: 0',
    ),

    rule('.tree-content',
        'color: var(--text)',
    ),

    rule('.tree-role-user',
        'color: var(--accent)',
    ),

    rule('.tree-role-assistant',
        'color: var(--success)',
    ),

    rule('.tree-role-tool',
        'color: var(--muted)',
    ),

    rule('.tree-muted',
        'color: var(--muted)',
    ),

    rule('.tree-error',
        'color: var(--error)',
    ),

    rule('.tree-compaction',
        'color: var(--borderAccent)',
    ),

    rule('.tree-branch-summary',
        'color: var(--warning)',
    ),

    rule('.tree-custom-message',
        'color: var(--customMessageLabel)',
    ),

    rule('.tree-status',
        'padding: 4px 12px',
        'font-size: 10px',
        'color: var(--muted)',
        'flex-shrink: 0',
    ),

    comment('Main content'),

    rule('#content',
        'flex: 1',
        'overflow-y: auto',
        'padding: var(--line-height) calc(var(--line-height) * 2)',
        'display: flex',
        'flex-direction: column',
        'align-items: center',
    ),

    rule('#content > *',
        'width: 100%',
        'max-width: 800px',
    ),

    comment('Help bar'),

    rule('.help-bar',
        'font-size: 11px',
        'color: var(--warning)',
        'margin-bottom: var(--line-height)',
        'display: flex',
        'align-items: center',
        'gap: 12px',
    ),

    rule('.download-json-btn',
        'font-size: 10px',
        'padding: 2px 8px',
        'background: var(--container-bg)',
        'border: 1px solid var(--border)',
        'border-radius: 3px',
        'color: var(--text)',
        'cursor: pointer',
        'font-family: inherit',
    ),

    rule('.download-json-btn:hover',
        'background: var(--hover)',
        'border-color: var(--borderAccent)',
    ),

    comment('Header'),

    rule('.header',
        'background: var(--container-bg)',
        'border-radius: 4px',
        'padding: var(--line-height)',
        'margin-bottom: var(--line-height)',
    ),

    rule('.header h1',
        'font-size: 12px',
        'font-weight: bold',
        'color: var(--borderAccent)',
        'margin-bottom: var(--line-height)',
    ),

    rule('.header-info',
        'display: flex',
        'flex-direction: column',
        'gap: 0',
        'font-size: 11px',
    ),

    rule('.info-item',
        'color: var(--dim)',
        'display: flex',
        'align-items: baseline',
    ),

    rule('.info-label',
        'font-weight: 600',
        'margin-right: 8px',
        'min-width: 100px',
    ),

    rule('.info-value',
        'color: var(--text)',
        'flex: 1',
    ),

    comment('Messages'),

    rule('#messages',
        'display: flex',
        'flex-direction: column',
        'gap: var(--line-height)',
    ),

    rule('.message-timestamp',
        'font-size: 10px',
        'color: var(--dim)',
        'opacity: 0.8',
    ),

    rule('.user-message',
        'background: var(--userMessageBg)',
        'color: var(--userMessageText)',
        'padding: var(--line-height)',
        'border-radius: 4px',
        'position: relative',
    ),

    rule('.assistant-message',
        'padding: 0',
        'position: relative',
    ),

    comment('Copy link button - appears on hover'),

    rule('.copy-link-btn',
        'position: absolute',
        'top: 8px',
        'right: 8px',
        'width: 28px',
        'height: 28px',
        'padding: 6px',
        'background: var(--container-bg)',
        'border: 1px solid var(--dim)',
        'border-radius: 4px',
        'color: var(--muted)',
        'cursor: pointer',
        'opacity: 0',
        'transition: opacity 0.15s, background 0.15s, color 0.15s',
        'display: flex',
        'align-items: center',
        'justify-content: center',
        'z-index: 10',
    ),

    rule('.user-message:hover .copy-link-btn, .assistant-message:hover .copy-link-btn',
        'opacity: 1',
    ),

    rule('.copy-link-btn:hover',
        'background: var(--accent)',
        'color: var(--body-bg)',
        'border-color: var(--accent)',
    ),

    rule('.copy-link-btn.copied',
        'background: var(--success, #22c55e)',
        'color: white',
        'border-color: var(--success, #22c55e)',
    ),

    comment('Highlight effect for deep-linked messages'),

    rule('.user-message.highlight, .assistant-message.highlight',
        'animation: highlight-pulse 2s ease-out',
    ),

    group('@keyframes highlight-pulse', [
        rule('0%',
            'box-shadow: 0 0 0 3px var(--accent)',
        ),
        rule('100%',
            'box-shadow: 0 0 0 0 transparent',
        ),
    ]),

    rule('.assistant-message > .message-timestamp',
        'padding-left: var(--line-height)',
    ),

    rule('.assistant-text',
        'padding: var(--line-height)',
        'padding-bottom: 0',
    ),

    rule('.message-timestamp + .assistant-text, .message-timestamp + .thinking-block',
        'padding-top: 0',
    ),

    rule('.thinking-block + .assistant-text',
        'padding-top: 0',
    ),

    rule('.thinking-text',
        'padding: var(--line-height)',
        'color: var(--thinkingText)',
        'font-style: italic',
        'white-space: pre-wrap',
    ),

    rule('.message-timestamp + .thinking-block .thinking-text, .message-timestamp + .thinking-block .thinking-collapsed',
        'padding-top: 0',
    ),

    rule('.thinking-collapsed',
        'display: none',
        'padding: var(--line-height)',
        'color: var(--thinkingText)',
        'font-style: italic',
    ),

    comment('Tool execution'),

    rule('.tool-execution',
        'padding: var(--line-height)',
        'border-radius: 4px',
    ),

    rule('.tool-execution + .tool-execution',
        'margin-top: var(--line-height)',
    ),

    rule('.assistant-text + .tool-execution',
        'margin-top: var(--line-height)',
    ),

    rule('.tool-execution.pending',
        'background: var(--toolPendingBg)',
    ),

    rule('.tool-execution.success',
        'background: var(--toolSuccessBg)',
    ),

    rule('.tool-execution.error',
        'background: var(--toolErrorBg)',
    ),

    rule('.tool-header, .tool-name',
        'font-weight: bold',
    ),

    rule('.tool-path',
        'color: var(--accent)',
        'word-break: break-all',
    ),

    rule('.line-numbers',
        'color: var(--warning)',
    ),

    rule('.line-count',
        'color: var(--dim)',
    ),

    rule('.tool-command',
        'font-weight: bold',
        'white-space: pre-wrap',
        'word-wrap: break-word',
        'overflow-wrap: break-word',
        'word-break: break-word',
    ),

    rule('.tool-output',
        'margin-top: var(--line-height)',
        'color: var(--toolOutput)',
        'word-wrap: break-word',
        'overflow-wrap: break-word',
        'word-break: break-word',
        'font-family: inherit',
        'overflow-x: auto',
    ),

    rule('.tool-output > div, .output-preview, .output-full',
        'margin: 0',
        'padding: 0',
        'line-height: var(--line-height)',
    ),

    rule('.tool-output pre',
        'margin: 0',
        'padding: 0',
        'font-family: inherit',
        'color: inherit',
        'white-space: pre-wrap',
        'word-wrap: break-word',
        'overflow-wrap: break-word',
    ),

    rule('.tool-output code',
        'padding: 0',
        'background: none',
        'color: var(--text)',
    ),

    rule('.tool-output.expandable',
        'cursor: pointer',
    ),

    rule('.tool-output.expandable:hover',
        'opacity: 0.9',
    ),

    rule('.tool-output.expandable .output-full',
        'display: none',
    ),

    rule('.tool-output.expandable.expanded .output-preview',
        'display: none',
    ),

    rule('.tool-output.expandable.expanded .output-full',
        'display: block',
    ),

    rule('.ansi-line',
        'white-space: pre-wrap',
    ),

    rule('.tool-images'),

    rule('.tool-image',
        'max-width: 100%',
        'max-height: 500px',
        'border-radius: 4px',
        'margin: var(--line-height) 0',
    ),

    rule('.expand-hint',
        'color: var(--toolOutput)',
    ),

    comment('Diff'),

    rule('.tool-diff',
        'font-size: 11px',
        'overflow-x: auto',
        'white-space: pre',
    ),

    rule('.diff-added',
        'color: var(--toolDiffAdded)',
    ),

    rule('.diff-removed',
        'color: var(--toolDiffRemoved)',
    ),

    rule('.diff-context',
        'color: var(--toolDiffContext)',
    ),

    comment('Model change'),

    rule('.model-change',
        'padding: 0 var(--line-height)',
        'color: var(--dim)',
        'font-size: 11px',
    ),

    rule('.model-name',
        'color: var(--borderAccent)',
        'font-weight: bold',
    ),

    comment('Compaction / Branch Summary - matches customMessage colors from TUI'),

    rule('.compaction',
        'background: var(--customMessageBg)',
        'border-radius: 4px',
        'padding: var(--line-height)',
        'cursor: pointer',
    ),

    rule('.compaction-label',
        'color: var(--customMessageLabel)',
        'font-weight: bold',
    ),

    rule('.compaction-collapsed',
        'color: var(--customMessageText)',
    ),

    rule('.compaction-content',
        'display: none',
        'color: var(--customMessageText)',
        'white-space: pre-wrap',
        'margin-top: var(--line-height)',
    ),

    rule('.compaction.expanded .compaction-collapsed',
        'display: none',
    ),

    rule('.compaction.expanded .compaction-content',
        'display: block',
    ),

    comment('System prompt'),

    rule('.system-prompt',
        'background: var(--customMessageBg)',
        'padding: var(--line-height)',
        'border-radius: 4px',
        'margin-bottom: var(--line-height)',
    ),

    rule('.system-prompt.expandable',
        'cursor: pointer',
    ),

    rule('.system-prompt-header',
        'font-weight: bold',
        'color: var(--customMessageLabel)',
    ),

    rule('.system-prompt-preview',
        'color: var(--customMessageText)',
        'white-space: pre-wrap',
        'word-wrap: break-word',
        'font-size: 11px',
        'margin-top: var(--line-height)',
    ),

    rule('.system-prompt-expand-hint',
        'color: var(--muted)',
        'font-style: italic',
        'margin-top: 4px',
    ),

    rule('.system-prompt-full',
        'display: none',
        'color: var(--customMessageText)',
        'white-space: pre-wrap',
        'word-wrap: break-word',
        'font-size: 11px',
        'margin-top: var(--line-height)',
    ),

    rule('.system-prompt.expanded .system-prompt-preview, .system-prompt.expanded .system-prompt-expand-hint',
        'display: none',
    ),

    rule('.system-prompt.expanded .system-prompt-full',
        'display: block',
    ),

    rule('.system-prompt.provider-prompt',
        'border-left: 3px solid var(--warning)',
    ),

    rule('.system-prompt-note',
        'font-size: 10px',
        'font-style: italic',
        'color: var(--muted)',
        'margin-top: 4px',
    ),

    comment('Tools list'),

    rule('.tools-list',
        'background: var(--customMessageBg)',
        'padding: var(--line-height)',
        'border-radius: 4px',
        'margin-bottom: var(--line-height)',
    ),

    rule('.tools-header',
        'font-weight: bold',
        'color: var(--customMessageLabel)',
        'margin-bottom: var(--line-height)',
    ),

    rule('.tool-item',
        'font-size: 11px',
    ),

    rule('.tool-item-name',
        'font-weight: bold',
        'color: var(--text)',
    ),

    rule('.tool-item-desc',
        'color: var(--dim)',
    ),

    rule('.tool-params-hint',
        'color: var(--muted)',
        'font-style: italic',
    ),

    rule('.tool-item:has(.tool-params-hint)',
        'cursor: pointer',
    ),

    rule('.tool-params-hint::after',
        'content: "[click to show parameters]"',
    ),

    rule('.tool-item.params-expanded .tool-params-hint::after',
        'content: "[hide parameters]"',
    ),

    rule('.tool-params-content',
        'display: none',
        'margin-top: 4px',
        'margin-left: 12px',
        'padding-left: 8px',
        'border-left: 1px solid var(--dim)',
    ),

    rule('.tool-item.params-expanded .tool-params-content',
        'display: block',
    ),

    rule('.tool-param',
        'margin-bottom: 4px',
        'font-size: 11px',
    ),

    rule('.tool-param-name',
        'font-weight: bold',
        'color: var(--text)',
    ),

    rule('.tool-param-type',
        'color: var(--dim)',
        'font-style: italic',
    ),

    rule('.tool-param-required',
        'color: var(--warning, #e8a838)',
        'font-size: 10px',
    ),

    rule('.tool-param-optional',
        'color: var(--dim)',
        'font-size: 10px',
    ),

    rule('.tool-param-desc',
        'color: var(--dim)',
        'margin-left: 8px',
    ),

    comment('Hook/custom messages'),

    rule('.hook-message',
        'background: var(--customMessageBg)',
        'color: var(--customMessageText)',
        'padding: var(--line-height)',
        'border-radius: 4px',
    ),

    rule('.hook-type',
        'color: var(--customMessageLabel)',
        'font-weight: bold',
    ),

    comment('Branch summary'),

    rule('.branch-summary',
        'background: var(--customMessageBg)',
        'padding: var(--line-height)',
        'border-radius: 4px',
    ),

    rule('.branch-summary-header',
        'font-weight: bold',
        'color: var(--borderAccent)',
    ),

    comment('Error'),

    rule('.error-text',
        'color: var(--error)',
        'padding: 0 var(--line-height)',
    ),

    rule('.tool-error',
        'color: var(--error)',
    ),

    comment('Images'),

    rule('.message-images',
        'margin-bottom: 12px',
    ),

    rule('.message-image',
        'max-width: 100%',
        'max-height: 400px',
        'border-radius: 4px',
        'margin: var(--line-height) 0',
    ),

    comment('Markdown content'),

    rule('.markdown-content h1, .markdown-content h2, .markdown-content h3, .markdown-content h4, .markdown-content h5, .markdown-content h6',
        'color: var(--mdHeading)',
        'margin: var(--line-height) 0 0 0',
        'font-weight: bold',
    ),

    rule('.markdown-content h1',
        'font-size: 1em',
    ),

    rule('.markdown-content h2',
        'font-size: 1em',
    ),

    rule('.markdown-content h3',
        'font-size: 1em',
    ),

    rule('.markdown-content h4',
        'font-size: 1em',
    ),

    rule('.markdown-content h5',
        'font-size: 1em',
    ),

    rule('.markdown-content h6',
        'font-size: 1em',
    ),

    rule('.markdown-content p',
        'margin: 0',
    ),

    rule('.markdown-content p + p',
        'margin-top: var(--line-height)',
    ),

    rule('.markdown-content a',
        'color: var(--mdLink)',
        'text-decoration: underline',
    ),

    rule('.markdown-content code',
        'background: rgba(128, 128, 128, 0.2)',
        'color: var(--mdCode)',
        'padding: 0 4px',
        'border-radius: 3px',
        'font-family: inherit',
    ),

    rule('.markdown-content pre',
        'background: transparent',
        'margin: var(--line-height) 0',
        'overflow-x: auto',
    ),

    rule('.markdown-content pre code',
        'display: block',
        'background: none',
        'color: var(--text)',
    ),

    rule('.markdown-content blockquote',
        'border-left: 3px solid var(--mdQuoteBorder)',
        'padding-left: var(--line-height)',
        'margin: var(--line-height) 0',
        'color: var(--mdQuote)',
        'font-style: italic',
    ),

    rule('.markdown-content ul, .markdown-content ol',
        'margin: var(--line-height) 0',
        'padding-left: calc(var(--line-height) * 2)',
    ),

    rule('.markdown-content li',
        'margin: 0',
    ),

    rule('.markdown-content li::marker',
        'color: var(--mdListBullet)',
    ),

    rule('.markdown-content hr',
        'border: none',
        'border-top: 1px solid var(--mdHr)',
        'margin: var(--line-height) 0',
    ),

    rule('.markdown-content table',
        'border-collapse: collapse',
        'margin: 0.5em 0',
        'width: 100%',
    ),

    rule('.markdown-content th, .markdown-content td',
        'border: 1px solid var(--mdCodeBlockBorder)',
        'padding: 6px 10px',
        'text-align: left',
    ),

    rule('.markdown-content th',
        'background: rgba(128, 128, 128, 0.1)',
        'font-weight: bold',
    ),

    rule('.markdown-content img',
        'max-width: 100%',
        'border-radius: 4px',
    ),

    comment('Syntax highlighting'),

    rule('.hljs',
        'background: transparent',
        'color: var(--text)',
    ),

    rule('.hljs-comment, .hljs-quote',
        'color: var(--syntaxComment)',
    ),

    rule('.hljs-keyword, .hljs-selector-tag',
        'color: var(--syntaxKeyword)',
    ),

    rule('.hljs-number, .hljs-literal',
        'color: var(--syntaxNumber)',
    ),

    rule('.hljs-string, .hljs-doctag',
        'color: var(--syntaxString)',
    ),

    comment('Function names: hljs v11 uses .hljs-title.function_ compound class'),

    rule('.hljs-function, .hljs-title, .hljs-title.function_, .hljs-section, .hljs-name',
        'color: var(--syntaxFunction)',
    ),

    comment('Types: hljs v11 uses .hljs-title.class_ for class names'),

    rule('.hljs-type, .hljs-class, .hljs-title.class_, .hljs-built_in',
        'color: var(--syntaxType)',
    ),

    rule('.hljs-attr, .hljs-variable, .hljs-variable.language_, .hljs-params, .hljs-property',
        'color: var(--syntaxVariable)',
    ),

    rule('.hljs-meta, .hljs-meta .hljs-keyword, .hljs-meta .hljs-string',
        'color: var(--syntaxKeyword)',
    ),

    rule('.hljs-operator',
        'color: var(--syntaxOperator)',
    ),

    rule('.hljs-punctuation',
        'color: var(--syntaxPunctuation)',
    ),

    rule('.hljs-subst',
        'color: var(--text)',
    ),

    comment('Footer'),

    rule('.footer',
        'margin-top: 48px',
        'padding: 20px',
        'text-align: center',
        'color: var(--dim)',
        'font-size: 10px',
    ),

    comment('Mobile'),

    rule('#hamburger',
        'display: none',
        'position: fixed',
        'top: 10px',
        'left: 10px',
        'z-index: 100',
        'padding: 3px 8px',
        'font-size: 12px',
        'font-family: inherit',
        'background: transparent',
        'color: var(--muted)',
        'border: 1px solid var(--dim)',
        'border-radius: 3px',
        'cursor: pointer',
    ),

    rule('#hamburger:hover',
        'color: var(--text)',
        'border-color: var(--text)',
    ),

    rule('#sidebar-overlay',
        'display: none',
        'position: fixed',
        'top: 0',
        'left: 0',
        'right: 0',
        'bottom: 0',
        'background: rgba(0, 0, 0, 0.5)',
        'z-index: 98',
    ),

    group('@media (max-width: 900px)', [
        rule('#sidebar',
            'position: fixed',
            'left: -400px',
            'width: 400px',
            'top: 0',
            'bottom: 0',
            'height: 100vh',
            'z-index: 99',
            'transition: left 0.3s',
        ),

        rule('#sidebar.open',
            'left: 0',
        ),

        rule('#sidebar-overlay.open',
            'display: block',
        ),

        rule('#hamburger',
            'display: block',
        ),

        rule('.sidebar-close',
            'display: block',
        ),

        rule('#content',
            'padding: var(--line-height) 16px',
        ),

        rule('#content > *',
            'max-width: 100%',
        ),
    ]),

    group('@media (max-width: 500px)', [
        rule('#sidebar',
            'width: 100vw',
            'left: -100vw',
        ),
    ]),

    group('@media print', [
        rule('#sidebar, #sidebar-toggle',
            'display: none !important',
        ),

        rule('body',
            'background: white',
            'color: black',
        ),

        rule('#content',
            'max-width: none',
        ),
    ]),
);

if @*ARGS.elems != 1 {
    die "Usage: {$*PROGRAM-NAME} OUTPUT.css\n";
}

my $document = @css.map({ render-node($_) }).join("\n") ~ "\n";
spurt @*ARGS[0], $document;
