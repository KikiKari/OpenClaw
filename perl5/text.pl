#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "e556b045325b6f3dfc36fc10844e5cc0df0f2b7eaba6c62710b10a9d9467150f", "source_sha256": "1a6f547024d44aa1c6ef7cfac921644043b72e7b828735a3abcdb0a2832faa79", "target_language": "perl5"}
# text.css — portiert nach perl5
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/chat/text.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

@ARGV == 1 or die "Usage: $0 output-file\n";
my $output_file = $ARGV[0];

my $document = [
    {
        type  => 'comment',
        lines => [
            '/* =============================================',
            '   CHAT TEXT STYLING',
            '   ============================================= */',
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-thinking',
        declarations => [
            ['margin-bottom', '10px'],
            ['padding', '10px 12px'],
            ['border-radius', 'var(--radius-md)'],
            ['border', '1px dashed rgba(255, 255, 255, 0.18)'],
            ['background', 'rgba(255, 255, 255, 0.04)'],
            ['color', 'var(--muted)'],
            ['font-size', '12px'],
            ['line-height', '1.4'],
        ],
    },
    {
        type   => 'rule',
        selector => ':root[data-theme-mode="light"] .chat-thinking',
        declarations => [
            ['border-color', 'rgba(16, 24, 40, 0.25)'],
            ['background', 'rgba(16, 24, 40, 0.04)'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text',
        declarations => [
            ['font-size', '14px'],
            ['line-height', '1.5'],
            ['word-wrap', 'break-word'],
            ['overflow-wrap', 'break-word'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(p, ul, ol, pre, blockquote, table)',
        declarations => [
            ['margin', '0'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(p + p, p + ul, p + ol, p + pre, p + blockquote)',
        declarations => [
            ['margin-top', '0.75em'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(ul, ol)',
        declarations => [
            ['padding-left', '1.5em'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(li + li)',
        declarations => [
            ['margin-top', '0.25em'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(a)',
        declarations => [
            ['color', 'var(--accent)'],
            ['text-decoration', 'underline'],
            ['text-underline-offset', '2px'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(a:hover)',
        declarations => [
            ['opacity', '0.8'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(code)',
        declarations => [
            ['font-family', 'var(--mono)'],
            ['font-size', '0.9em'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(.markdown-inline-image)',
        declarations => [
            ['display', 'block'],
            ['max-width', 'min(100%, 420px)'],
            ['max-height', '320px'],
            ['width', 'auto'],
            ['height', 'auto'],
            ['margin-top', '0.75em'],
            ['border', '1px solid var(--border)'],
            ['border-radius', 'var(--radius-md)'],
            ['background', 'color-mix(in srgb, var(--secondary) 70%, transparent)'],
            ['object-fit', 'contain'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(:not(pre) > code)',
        declarations => [
            ['background', 'rgba(0, 0, 0, 0.15)'],
            ['padding', '0.15em 0.4em'],
            ['border-radius', 'var(--radius-sm)'],
            ['overflow-wrap', 'normal'],
            ['word-break', 'keep-all'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(pre)',
        declarations => [
            ['background', 'rgba(0, 0, 0, 0.15)'],
            ['border-radius', 'var(--radius-sm)'],
            ['padding', '10px 12px'],
            ['overflow-x', 'auto'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(pre code)',
        declarations => [
            ['background', 'none'],
            ['padding', '0'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(blockquote)',
        declarations => [
            ['border-left', '3px solid var(--border-strong)'],
            ['padding-left', '12px'],
            ['margin-left', '0'],
            ['color', 'var(--muted)'],
            ['background', 'rgba(255, 255, 255, 0.02)'],
            ['padding', '8px 12px'],
            ['border-radius', '0 var(--radius-sm) var(--radius-sm) 0'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(blockquote blockquote)',
        declarations => [
            ['margin-top', '8px'],
            ['border-left-color', 'var(--border-hover)'],
            ['background', 'rgba(255, 255, 255, 0.03)'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(blockquote blockquote blockquote)',
        declarations => [
            ['border-left-color', 'var(--muted-strong)'],
            ['background', 'rgba(255, 255, 255, 0.04)'],
        ],
    },
    {
        type   => 'rule',
        selector => ':root[data-theme-mode="light"] .chat-text :where(blockquote)',
        declarations => [
            ['background', 'rgba(0, 0, 0, 0.03)'],
        ],
    },
    {
        type   => 'rule',
        selector => ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote)',
        declarations => [
            ['background', 'rgba(0, 0, 0, 0.05)'],
        ],
    },
    {
        type   => 'rule',
        selector => ':root[data-theme-mode="light"] .chat-text :where(blockquote blockquote blockquote)',
        declarations => [
            ['background', 'rgba(0, 0, 0, 0.04)'],
        ],
    },
    {
        type   => 'rule',
        selector => ':root[data-theme-mode="light"] .chat-text :where(:not(pre) > code)',
        declarations => [
            ['background', 'rgba(0, 0, 0, 0.08)'],
            ['border', '1px solid rgba(0, 0, 0, 0.1)'],
        ],
    },
    {
        type   => 'rule',
        selector => ':root[data-theme-mode="light"] .chat-text :where(pre)',
        declarations => [
            ['background', 'rgba(0, 0, 0, 0.05)'],
            ['border', '1px solid rgba(0, 0, 0, 0.1)'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text :where(hr)',
        declarations => [
            ['border', 'none'],
            ['border-top', '1px solid var(--border)'],
            ['margin', '1em 0'],
        ],
    },
    {
        type  => 'comment',
        lines => [
            '/* =============================================',
            '   RTL (Right-to-Left) SUPPORT',
            '   ============================================= */',
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text[dir="rtl"]',
        declarations => [
            ['text-align', 'right'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text[dir="rtl"] :where(ul, ol)',
        declarations => [
            ['padding-left', '0'],
            ['padding-right', '1.5em'],
        ],
    },
    {
        type   => 'rule',
        selector => '.chat-text[dir="rtl"] :where(blockquote)',
        declarations => [
            ['border-left', 'none'],
            ['border-right', '3px solid var(--border)'],
            ['padding-left', '0'],
            ['padding-right', '1em'],
        ],
    },
    {
        type     => 'media',
        condition => '(max-width: 640px)',
        children => [
            {
                type   => 'rule',
                selector => '.chat-text :where(pre)',
                declarations => [
                    ['padding', '8px 10px'],
                    ['font-size', '12px'],
                    ['border-radius', 'var(--radius-sm)'],
                ],
            },
            {
                type   => 'rule',
                selector => '.chat-text :where(.markdown-inline-image)',
                declarations => [
                    ['max-width', '100%'],
                    ['max-height', '240px'],
                ],
            },
            {
                type   => 'rule',
                selector => '.chat-text :where(blockquote)',
                declarations => [
                    ['padding', '6px 10px'],
                ],
            },
        ],
    },
];

sub render_nodes {
    my ($nodes, $indent) = @_;
    my $text = '';
    my $prefix = ' ' x $indent;

    for my $index (0 .. $#$nodes) {
        $text .= "\n" if $index > 0;
        my $node = $nodes->[$index];

        if ($node->{type} eq 'comment') {
            $text .= $prefix . $_ . "\n" for @{ $node->{lines} };
        }
        elsif ($node->{type} eq 'rule') {
            $text .= $prefix . $node->{selector} . " {\n";
            for my $declaration (@{ $node->{declarations} }) {
                $text .= (' ' x ($indent + 2))
                    . $declaration->[0] . ': '
                    . $declaration->[1] . ";\n";
            }
            $text .= $prefix . "}\n";
        }
        elsif ($node->{type} eq 'media') {
            $text .= $prefix . '@media ' . $node->{condition} . " {\n";
            $text .= render_nodes($node->{children}, $indent + 2);
            $text .= $prefix . "}\n";
        }
        else {
            die "Unknown document node type: $node->{type}\n";
        }
    }

    return $text;
}

open my $fh, '>:encoding(UTF-8)', $output_file
    or die "Cannot open '$output_file' for writing: $!\n";
print {$fh} render_nodes($document, 0)
    or die "Cannot write to '$output_file': $!\n";
close $fh
    or die "Cannot close '$output_file': $!\n";
