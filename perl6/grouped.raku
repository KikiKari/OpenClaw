#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "10d1b54b1e5165e2447da478432a09aeb48549f559801901f9311d7e137e2fca", "source_sha256": "be7071091b8a4e461f665879c436317756f6591f0bcf132f78e03c8b0bb8eb0d", "target_language": "perl6"}
# grouped.css — portiert nach perl6
# Quelle: css, Manager: grouped.css
# Erzeugt: 2026-12-31 durch ABSTRACTIONS_MANAGER.py

class CssComment {
    has Str $.text is required;
}

class CssRule {
    has Str $.selector is required;
    has @.declarations;
}

class CssContainer {
    has Str $.header is required;
    has @.children;
}

sub comment(Str $text) {
    CssComment.new(text => $text)
}

sub rule(Str $selector, *@declarations) {
    CssRule.new(selector => $selector, declarations => @declarations)
}

sub container(Str $header, *@children) {
    CssContainer.new(header => $header, children => @children)
}

sub render-node($node, Int $level = 0 --> Str) {
    my $indent = '  ' x $level;

    if $node ~~ CssComment {
        return $indent ~ $node.text;
    }

    if $node ~~ CssRule {
        my @lines = ($indent ~ $node.selector ~ ' {');
        for $node.declarations -> $declaration {
            my $value = $declaration.value.Str;
            if $value.contains("\n") {
                @lines.push($indent ~ '  ' ~ $declaration.key ~ ':');
                my @parts = $value.split("\n");
                for @parts.kv -> $index, $part {
                    @lines.push(
                        $indent ~ '    ' ~ $part
                        ~ ($index == @parts.end ?? ';' !! '')
                    );
                }
            } else {
                @lines.push(
                    $indent ~ '  ' ~ $declaration.key ~ ': ' ~ $value ~ ';'
                );
            }
        }
        @lines.push($indent ~ '}');
        return @lines.join("\n");
    }

    if $node ~~ CssContainer {
        my @lines = ($indent ~ $node.header ~ ' {');
        for $node.children -> $child {
            @lines.push(render-node($child, $level + 1));
        }
        @lines.push($indent ~ '}');
        return @lines.join("\n");
    }

    die "Unbekannter CSS-Knoten";
}

die "Verwendung: grouped.raku AUSGABEDATEI\n" unless @*ARGS;

my @nodes = (
    comment("/* =============================================\n   GROUPED CHAT LAYOUT (Slack-style)\n   ============================================= */"),

    comment("/* Chat Group Layout - default (assistant/other on left) */"),
    rule('.chat-group',
        'display' => 'flex',
        'gap' => '10px',
        'align-items' => 'flex-start',
        'margin-bottom' => '14px',
        'margin-left' => '4px',
        'margin-right' => '16px',
    ),

    comment("/* User messages on right */"),
    rule('.chat-group.user',
        'flex-direction' => 'row-reverse',
        'justify-content' => 'flex-start',
    ),

    rule('.chat-group-messages',
        'display' => 'flex',
        'flex-direction' => 'column',
        'gap' => '2px',
        'flex' => '1 1 auto',
        'max-width' => 'min(900px, 68%)',
        'align-items' => 'flex-start',
    ),

    comment("/* User messages align content right */"),
    rule('.chat-group.user .chat-group-messages',
        'align-items' => 'flex-end',
    ),

    rule('.chat-group.user .chat-group-footer',
        'justify-content' => 'flex-end',
    ),

    comment("/* Footer at bottom of message group (role + time) */"),
    rule('.chat-group-footer',
        'display' => 'flex',
        'gap' => '8px',
        'align-items' => 'baseline',
        'margin-top' => '6px',
    ),

    rule('.chat-sender-name',
        'font-weight' => '500',
        'font-size' => '12px',
        'color' => 'var(--muted)',
    ),

    rule('.chat-group-timestamp',
        'font-size' => '11px',
        'color' => 'var(--muted)',
        'opacity' => '0.7',
    ),

    comment("/* ── Group footer action buttons (TTS, delete) ── */"),
    rule('.chat-group-footer button',
        'background' => 'none',
        'border' => 'none',
        'cursor' => 'pointer',
        'padding' => '4px',
        'min-width' => '24px',
        'min-height' => '24px',
        'border-radius' => 'var(--radius-sm, 4px)',
        'color' => 'var(--muted)',
        'opacity' => '0',
        'pointer-events' => 'none',
        'transition' => "opacity 120ms ease-out,\ncolor 120ms ease-out,\nbackground 120ms ease-out",
        'display' => 'inline-flex',
        'align-items' => 'center',
        'justify-content' => 'center',
    ),

    rule('.chat-group:hover .chat-group-footer button',
        'opacity' => '0.6',
        'pointer-events' => 'auto',
    ),

    rule('.chat-group-footer button:hover',
        'opacity' => '1 !important',
        'background' => 'var(--bg-hover, rgba(255, 255, 255, 0.08))',
    ),

    rule('.chat-group-footer button svg',
        'width' => '14px',
        'height' => '14px',
        'fill' => 'none',
        'stroke' => 'currentColor',
        'stroke-width' => '2',
        'stroke-linecap' => 'round',
        'stroke-linejoin' => 'round',
    ),

    rule('.chat-tts-btn--active',
        'opacity' => '1 !important',
        'pointer-events' => 'auto !important',
        'color' => 'var(--accent)',
    ),

    rule('.chat-group-delete:hover',
        'color' => 'var(--danger) !important',
    ),

    comment("/* Chat divider (e.g., compaction marker) */"),
    rule('.chat-divider',
        'display' => 'flex',
        'align-items' => 'center',
        'gap' => '10px',
        'margin' => '18px 8px',
        'color' => 'var(--muted)',
        'font-size' => '11px',
        'letter-spacing' => '0.08em',
        'text-transform' => 'uppercase',
        'user-select' => 'none',
    ),

    rule('.chat-divider__line',
        'flex' => '1 1 0',
        'height' => '1px',
        'background' => 'var(--border)',
        'opacity' => '0.9',
    ),

    rule('.chat-divider__label',
        'padding' => '2px 10px',
        'border' => '1px solid var(--border)',
        'border-radius' => 'var(--radius-full)',
        'background' => 'rgba(255, 255, 255, 0.02)',
    ),

    comment("/* Avatar Styles */"),
    rule('.chat-avatar',
        'width' => '36px',
        'height' => '36px',
        'border-radius' => 'var(--radius-md)',
        'background' => 'var(--panel-strong)',
        'display' => 'grid',
        'place-items' => 'center',
        'font-weight' => '600',
        'font-size' => '13px',
        'flex-shrink' => '0',
        'align-self' => 'flex-end',
        'margin-bottom' => '4px',
        'border' => '1px solid var(--border)',
    ),

    rule('.chat-avatar.user',
        'background' => 'var(--accent-subtle)',
        'color' => 'var(--accent)',
        'border-color' => 'color-mix(in srgb, var(--accent) 20%, transparent)',
    ),

    rule('.chat-avatar.assistant',
        'background' => 'var(--secondary)',
        'color' => 'var(--muted)',
    ),

    rule('.chat-avatar.other',
        'background' => 'var(--secondary)',
        'color' => 'var(--muted)',
    ),

    rule('.chat-avatar.tool',
        'background' => 'var(--secondary)',
        'color' => 'var(--muted)',
    ),

    comment("/* Image avatar support */"),
    rule('img.chat-avatar',
        'display' => 'block',
        'object-fit' => 'cover',
        'object-position' => 'center',
    ),

    comment("/* Minimal Bubble Design - dynamic width based on content */"),
    rule('.chat-bubble',
        'position' => 'relative',
        'display' => 'block',
        'border' => '1px solid var(--border)',
        'background' => 'var(--card)',
        'border-radius' => 'var(--radius-lg)',
        'padding' => '10px 14px',
        'box-shadow' => 'none',
        'transition' => "background var(--duration-fast) ease-out,\nborder-color var(--duration-fast) ease-out",
        'width' => 'auto',
        'max-width' => '100%',
        'box-sizing' => 'border-box',
        'word-wrap' => 'break-word',
    ),

    rule('.chat-bubble.has-copy',
        'padding-right' => '70px',
    ),

    rule('.chat-bubble-actions',
        'position' => 'absolute',
        'top' => '6px',
        'right' => '8px',
        'display' => 'flex',
        'gap' => '4px',
        'opacity' => '0',
        'pointer-events' => 'none',
        'transition' => 'opacity 120ms ease-out',
    ),

    rule('.chat-bubble:hover .chat-bubble-actions',
        'opacity' => '1',
        'pointer-events' => 'auto',
    ),

    container('@media (hover: none)',
        rule('.chat-bubble-actions',
            'opacity' => '1',
            'pointer-events' => 'auto',
        ),
    ),

    rule('.chat-copy-btn, .chat-expand-btn',
        'background' => 'var(--bg)',
        'color' => 'var(--muted)',
    ),

    rule('.chat-copy-btn__icon',
        'display' => 'inline-flex',
        'width' => '14px',
        'height' => '14px',
        'position' => 'relative',
    ),

    rule('.chat-copy-btn__icon svg, .chat-expand-btn__icon svg',
        'width' => '14px',
        'height' => '14px',
    ),

    rule('.chat-copy-btn__icon-copy, .chat-copy-btn__icon-check',
        'position' => 'absolute',
        'top' => '0',
        'left' => '0',
        'transition' => 'opacity 150ms ease',
    ),

    rule('.chat-copy-btn__icon-check',
        'opacity' => '0',
    ),

    rule('.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-copy',
        'opacity' => '0',
    ),

    rule('.chat-copy-btn[data-copied="1"] .chat-copy-btn__icon-check',
        'opacity' => '1',
    ),

    rule('.chat-copy-btn[data-copying="1"]',
        'opacity' => '0',
        'pointer-events' => 'none',
    ),

    rule('.chat-copy-btn[data-error="1"]',
        'border-color' => 'var(--danger-subtle)',
        'background' => 'var(--danger-subtle)',
        'color' => 'var(--danger)',
    ),

    rule('.chat-copy-btn[data-copied="1"]',
        'border-color' => 'var(--ok-subtle)',
        'background' => 'var(--ok-subtle)',
        'color' => 'var(--ok)',
    ),

    rule('.chat-copy-btn:focus-visible, .chat-expand-btn:focus-visible',
        'outline' => '2px solid var(--accent)',
        'outline-offset' => '2px',
    ),

    rule('.chat-expand-btn__icon',
        'display' => 'inline-flex',
        'width' => '14px',
        'height' => '14px',
    ),

    comment("/* Light mode: restore borders */"),
    container(':root[data-theme-mode="light"]',
        rule('.chat-bubble',
            'border-color' => 'var(--border)',
            'box-shadow' => 'inset 0 1px 0 var(--card-highlight)',
        ),
    ),

    rule('.chat-bubble:hover',
        'background' => 'var(--bg-hover)',
    ),

    comment("/* User bubbles have different styling */"),
    rule('.chat-group.user .chat-bubble',
        'background' => 'var(--accent-subtle)',
        'border-color' => 'transparent',
    ),

    container(':root[data-theme-mode="light"] .chat-group.user',
        rule('.chat-bubble',
            'border-color' => 'color-mix(in srgb, var(--accent) 20%, transparent)',
            'background' => 'var(--accent-subtle)',
        ),
    ),

    rule('.chat-group.user .chat-bubble:hover',
        'background' => 'color-mix(in srgb, var(--accent) 20%, transparent)',
    ),

    comment("/* Streaming animation */"),
    rule('.chat-bubble.streaming',
        'animation' => 'pulsing-border 1.5s ease-out infinite',
    ),

    container('@keyframes pulsing-border',
        rule('0%, 100%',
            'border-color' => 'var(--border)',
        ),
        rule('50%',
            'border-color' => 'var(--accent)',
        ),
    ),

    comment("/* Fade-in animation for new messages */"),
    rule('.chat-bubble.fade-in',
        'animation' => 'fade-in 200ms ease-out',
    ),

    container('@keyframes fade-in',
        rule('from',
            'opacity' => '0',
            'transform' => 'translateY(4px)',
        ),
        rule('to',
            'opacity' => '1',
            'transform' => 'translateY(0)',
        ),
    ),

    comment("/* ── Message metadata (tokens, cost, model, context %) ── */"),
    rule('.msg-meta',
        'display' => 'inline-flex',
        'align-items' => 'center',
        'gap' => '8px',
        'font-size' => '11px',
        'line-height' => '1',
        'color' => 'var(--muted)',
        'margin-top' => '4px',
        'flex-wrap' => 'wrap',
    ),

    rule('.msg-meta__tokens, .msg-meta__cache, .msg-meta__cost, .msg-meta__ctx, .msg-meta__model',
        'display' => 'inline-flex',
        'align-items' => 'center',
        'gap' => '2px',
        'white-space' => 'nowrap',
    ),

    rule('.msg-meta__model',
        'background' => 'var(--bg-hover, rgba(255, 255, 255, 0.06))',
        'padding' => '1px 6px',
        'border-radius' => 'var(--radius-sm, 4px)',
        'font-family' => 'var(--font-mono, monospace)',
    ),

    rule('.msg-meta__cost',
        'color' => 'var(--ok)',
    ),

    rule('.msg-meta__ctx--warn',
        'color' => 'var(--warn)',
    ),

    rule('.msg-meta__ctx--danger',
        'color' => 'var(--danger)',
    ),

    comment("/* ── Delete confirmation popover ── */"),
    rule('.chat-delete-wrap',
        'position' => 'relative',
        'display' => 'inline-flex',
    ),

    rule('.chat-delete-confirm',
        'position' => 'absolute',
        'bottom' => 'calc(100% + 6px)',
        'background' => 'var(--card, #1a1a1a)',
        'border' => '1px solid var(--border, rgba(255, 255, 255, 0.1))',
        'border-radius' => 'var(--radius-md, 8px)',
        'padding' => '12px',
        'min-width' => '200px',
        'max-width' => 'calc(100vw - 48px)',
        'box-shadow' => '0 8px 24px rgba(0, 0, 0, 0.4)',
        'z-index' => '100',
        'animation' => 'scale-in 0.15s ease-out',
    ),

    rule('.chat-delete-confirm--left',
        'right' => '0',
    ),

    rule('.chat-delete-confirm--right',
        'left' => '0',
    ),

    rule('.chat-delete-confirm__text',
        'margin' => '0 0 8px',
        'font-size' => '13px',
        'font-weight' => '500',
        'color' => 'var(--fg, #fff)',
    ),

    rule('.chat-delete-confirm__remember',
        'display' => 'flex',
        'align-items' => 'center',
        'gap' => '6px',
        'font-size' => '11px',
        'color' => 'var(--muted, #888)',
        'margin-bottom' => '10px',
        'cursor' => 'pointer',
        'user-select' => 'none',
    ),

    rule('.chat-delete-confirm__check',
        'width' => '14px',
        'height' => '14px',
        'accent-color' => 'var(--accent)',
        'cursor' => 'pointer',
    ),

    rule('.chat-delete-confirm__actions',
        'display' => 'flex',
        'gap' => '6px',
        'justify-content' => 'flex-end',
    ),

    rule('.chat-delete-confirm__cancel, .chat-delete-confirm__yes',
        'border' => 'none',
        'border-radius' => 'var(--radius-sm, 4px)',
        'padding' => '4px 12px',
        'font-size' => '12px',
        'font-weight' => '500',
        'cursor' => 'pointer',
        'transition' => 'background 120ms ease-out',
    ),

    rule('.chat-delete-confirm__cancel',
        'background' => 'var(--bg-hover, rgba(255, 255, 255, 0.08))',
        'color' => 'var(--muted, #888)',
    ),

    rule('.chat-delete-confirm__cancel:hover',
        'background' => 'rgba(255, 255, 255, 0.12)',
    ),

    rule('.chat-delete-confirm__yes',
        'background' => 'var(--danger)',
        'color' => '#fff',
    ),

    rule('.chat-delete-confirm__yes:hover',
        'background' => '#dc2626',
    ),

    container('@media (max-width: 768px)',
        rule('.chat-group',
            'margin-left' => '0',
            'margin-right' => '0',
        ),
        rule('.chat-group-messages',
            'max-width' => '82%',
        ),
    ),

    container('@media (max-width: 400px)',
        rule('.chat-group-messages',
            'max-width' => '100%',
        ),
        rule('.chat-avatar, img.chat-avatar',
            'display' => 'none',
        ),
    ),
);

my $css = @nodes.map({ render-node($_) }).join("\n") ~ "\n";
spurt @*ARGS[0], $css;
