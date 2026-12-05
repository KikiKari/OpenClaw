#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "202b83856852e9354a36c0d2bdfc68fddff7145908fa92fbf167d926366b84b4", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "perl5"}
# App.css — portiert nach perl5
# Quelle: css, OpenClaw@main:src/App.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

my $output_file = shift @ARGV;
if (!defined $output_file || $output_file eq '') {
    die "Usage: $0 <output-file>\n";
}

my @rules = (
    {
        selectors => [':root'],
        declarations => [
            ['color-scheme', 'dark'],
            ['font-family', 'Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif'],
            ['background', '#0b1020'],
            ['color', '#eef2ff'],
        ],
    },
    {
        selectors => ['*'],
        declarations => [
            ['box-sizing', 'border-box'],
        ],
    },
    {
        selectors => ['body'],
        declarations => [
            ['margin', '0'],
            ['min-width', '320px'],
            ['min-height', '100vh'],
            ['background', [
                'radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem)',
                'radial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem)',
                'linear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)',
            ]],
        ],
    },
    {
        selectors => ['.page-shell'],
        declarations => [
            ['min-height', '100vh'],
            ['display', 'grid'],
            ['place-items', 'center'],
            ['padding', '2rem'],
        ],
    },
    {
        selectors => ['.hero-card'],
        declarations => [
            ['width', 'min(100%, 56rem)'],
            ['padding', 'clamp(2rem, 6vw, 4.5rem)'],
            ['border', '1px solid rgba(148, 163, 184, 0.28)'],
            ['border-radius', '2rem'],
            ['background', 'rgba(15, 23, 42, 0.72)'],
            ['box-shadow', '0 2rem 6rem rgba(0, 0, 0, 0.35)'],
            ['backdrop-filter', 'blur(18px)'],
        ],
    },
    {
        selectors => ['.eyebrow'],
        declarations => [
            ['margin', '0 0 1rem'],
            ['color', '#67e8f9'],
            ['font-size', '0.8rem'],
            ['font-weight', '700'],
            ['letter-spacing', '0.18em'],
            ['text-transform', 'uppercase'],
        ],
    },
    {
        selectors => ['h1'],
        declarations => [
            ['margin', '0'],
            ['max-width', '12ch'],
            ['font-size', 'clamp(2.75rem, 8vw, 6rem)'],
            ['line-height', '0.95'],
            ['letter-spacing', '-0.06em'],
        ],
    },
    {
        selectors => ['.lead'],
        declarations => [
            ['margin', '1.5rem 0 0'],
            ['max-width', '42rem'],
            ['color', '#cbd5e1'],
            ['font-size', 'clamp(1.05rem, 2vw, 1.35rem)'],
            ['line-height', '1.65'],
        ],
    },
    {
        selectors => ['.link-grid'],
        declarations => [
            ['display', 'grid'],
            ['gap', '0.85rem'],
            ['margin-top', '2rem'],
        ],
    },
    {
        selectors => ['.link-grid a'],
        declarations => [
            ['display', 'flex'],
            ['align-items', 'center'],
            ['justify-content', 'space-between'],
            ['gap', '1rem'],
            ['padding', '1rem 1.15rem'],
            ['border', '1px solid rgba(148, 163, 184, 0.25)'],
            ['border-radius', '1rem'],
            ['color', '#f8fafc'],
            ['text-decoration', 'none'],
            ['background', 'rgba(255, 255, 255, 0.06)'],
        ],
    },
    {
        selectors => ['.link-grid a:hover', '.link-grid a:focus-visible'],
        declarations => [
            ['border-color', 'rgba(103, 232, 249, 0.75)'],
            ['outline', 'none'],
            ['background', 'rgba(103, 232, 249, 0.12)'],
        ],
    },
);

sub render_declaration {
    my ($declaration) = @_;
    my ($property, $value) = @$declaration;
    my $text = '';

    if (ref($value) eq 'ARRAY') {
        $text .= "  $property:\n";
        my $last = $#$value;
        for my $i (0 .. $last) {
            $text .= '    ' . $value->[$i];
            $text .= ',' if $i < $last;
            $text .= ';' if $i == $last;
            $text .= "\n";
        }
    } else {
        $text .= "  $property: $value;\n";
    }

    return $text;
}

sub render_rule {
    my ($rule) = @_;
    my $text = join(",\n", @{ $rule->{selectors} }) . " {\n";

    for my $declaration (@{ $rule->{declarations} }) {
        $text .= render_declaration($declaration);
    }

    $text .= "}\n";
    return $text;
}

my $css = '';
for my $i (0 .. $#rules) {
    $css .= "\n" if $i > 0;
    $css .= render_rule($rules[$i]);
}

open my $fh, '>', $output_file or die "Cannot open '$output_file' for writing: $!\n";
print {$fh} $css;
close $fh or die "Cannot close '$output_file': $!\n";

exit 0;
