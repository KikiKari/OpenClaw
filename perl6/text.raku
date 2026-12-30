#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "6651d90fa59fa2aba8be0a79c3a423c8aa48952c74d73e2692146e9e2a903136", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "perl6"}
# text.css — portiert nach perl6
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

sub comment(Str $text) {
    { type => 'comment', text => $text }
}

sub rule(Str $selector, *@declarations) {
    {
        type         => 'rule',
        selector     => $selector,
        declarations => @declarations.Array,
    }
}

sub media(Str $query, *@children) {
    {
        type     => 'media',
        query    => $query,
        children => @children.Array,
    }
}

sub render-node($node, Int $level = 0 --> Str) {
    my $indent = '  ' x $level;

    given $node<type> {
        when 'comment' {
            return $indent ~ '/* ' ~ $node<text> ~ ' */' ~ "\n";
        }
        when 'rule' {
            my $output = $indent ~ $node<selector> ~ ' {' ~ "\n";
            for $node<declarations> -> $declaration {
                $output ~= $indent ~ '  '
                    ~ $declaration.key ~ ': '
                    ~ $declaration.value ~ ';' ~ "\n";
            }
            $output ~= $indent ~ '}' ~ "\n";
            return $output;
        }
        when 'media' {
            my $output = $indent ~ '@media ' ~ $node<query> ~ ' {' ~ "\n";
            for $node<children> -> $child {
                $output ~= render-node($child, $level + 1);
            }
            $output ~= $indent ~ '}' ~ "\n";
            return $output;
        }
        default {
            die "Unknown stylesheet node type: {$node<type>}";
        }
    }
}

my @document = (
    comment("=============================================\n   CHAT TEXT STYLING\n   ============================================="),

    rule('.chat-thinking',
        'margin-bottom' => '10px',
        'padding' => '10px 12px',
        'border-radius' => 'var(--radius-md)',
        'border' => '1px dashed rgba(255, 255, 255, 0.18)',
        'background' => 'rgba(255, 255, 255, 0.04)',
        'color' => 'var(--muted)',
        'font-size' => '12px',
        'line-height' => '1.4',
    ),

    rule(':root[data-theme-mode="light"] .chat-thinking',
        'border-color' => 'rgba(16, 24, 40, 0.25)',
        'background' => 'rgba(16, 24, 40, 0.04)',
    ),

    rule('.chat-text',
        'font-size' => '14px',
        'line-height' => '1.5',
        'word-wrap' => 'break-word',
        'overflow-wrap' => 'break-word',
    ),

    rule('.chat-text :where(p, ul, ol, pre, blockquote, table)',
        'margin' => '0',
    ),

    rule('.chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)',
        'margin-top' => '0.75em',
    ),

    rule('.chat-text :where(ul, ol)',
        'padding-left' => '1.5em',
    ),

    rule('.chat-text :where(li + li)',
        'margin-top' => '0.25em',
    ),

    rule('.chat-text :where(a)',
        'color' => 'var(--accent)',
        'text-decoration' => 'underline',
        'text-underline-offset' => '2px',
    ),

    rule('.chat-text :where(a:hover)',
        'opacity' => '0.8',
    ),

    rule('.chat-text :where(code)',
        'font-family' => 'var(--mono)',
        'font-size' => '0.9em',
    ),

    rule('.chat-text :where(.markdown-inline-image)',
        'display' => 'block',
        'max-width' => 'min(100%, 420px)',
        'max-height' => '320px',
        'width' => 'auto',
        'height' => 'auto',
        'margin-top' => '0.75em',
        'border' => '1px solid var(--border)',
        'border-radius' => 'var(--radius-md)',
        'background' => 'color-mix(in srgb, var(--secondary) 70%, transparent)',
        'object-fit' => 'contain',
    ),

    rule('.chat-text :where(:not(pre) > code)',
        'background' => 'rgba(0, 0, 0, 0.15)',
        'padding' => '0.15em 0.4em',
        'border-radius' => 'var(--radius-sm)',
        'overflow-wrap' => 'normal',
        'word-break' => 'keep-all',
    ),

    rule('.chat-text :where(pre)',
        'background' => 'rgba(0, 0, 0, 0.15)',
        'border-radius' => 'var(--radius-sm)',
        'padding' => '10px 12px',
        'overflow-x' => 'auto',
    ),

    rule('.chat-text :where(pre code)',
        'background' => 'none',
        'padding' => '0',
    ),

    rule('.chat-text :where(blockquote)',
        'border-left' => '3px solid var(--border-strong)',
        'padding-left' => '12px',
        'margin-left' => '0',
        'color' => 'var(--muted)',
        'background' => 'rgba(255, 255, 255, 0.02)',
        'padding' => '8px 12px',
        'border-radius' => '0 var(--radius-sm) var(--radius-sm) 0',
    ),

    rule('.chat-text :where(blockquote blockquote)',
        'margin-top' => '8px',
        'border-left-color' => 'var(--border-hover)',
        'background' => 'rgba(255, 255, 255, 0.03)',
    ),

    rule('.chat-text :where(blockquote blockquote blockquote)',
        'border-left-color' => 'var(--muted-strong)',
        'background' => 'rgba(255, 255, 255, 0.04)',
    ),

    rule(':root[data-theme-mode="light"] .chat-text :where(blockquote)',
        'background' => 'rgba(0, 0, 0, 0.03)',
    ),

    rule(':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)',
        'background' => 'rgba(0, 0, 0, 0.05)',
    ),

    rule(':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)',
        'background' => 'rgba(0, 0, 0, 0.04)',
    ),

    rule(':root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)',
        'background' => 'rgba(0, 0, 0, 0.08)',
        'border' => '1px solid rgba(0, 0, 0, 0.1)',
    ),

    rule(':root[data-theme-mode="light"] .chat-text :where(pre)',
        'background' => 'rgba(0, 0, 0, 0.05)',
        'border' => '1px solid rgba(0, 0, 0, 0.1)',
    ),

    rule('.chat-text :where(hr)',
        'border' => 'none',
        'border-top' => '1px solid var(--border)',
        'margin' => '1em 0',
    ),

    comment("=============================================\n   RTL (Right-to-Left) SUPPORT\n   ============================================="),

    rule('.chat-text[dir="rtl"]',
        'text-align' => 'right',
    ),

    rule('.chat-text[dir="rtl"] :where(ul, ol)',
        'padding-left' => '0',
        'padding-right' => '1.5em',
    ),

    rule('.chat-text[dir="rtl"] :where(blockquote)',
        'border-left' => 'none',
        'border-right' => '3px solid var(--border)',
        'padding-left' => '0',
        'padding-right' => '1em',
    ),

    media('(max-width: 640px)',
        rule('.chat-text :where(pre)',
            'padding' => '8px 10px',
            'font-size' => '12px',
            'border-radius' => 'var(--radius-sm)',
        ),

        rule('.chat-text :where(.markdown-inline-image)',
            'max-width' => '100%',
            'max-height' => '240px',
        ),

        rule('.chat-text :where(blockquote)',
            'padding' => '6px 10px',
        ),
    ),
);

my $output-path = @*ARGS[0] // die "Usage: {$*PROGRAM-NAME} <output-file>\n";
my $css = @document.map({ render-node($_) }).join;
$output-path.IO.spurt($css);
