#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "1ab7b2d257c659ae497f9ec0871d0113f7c29051e039f10614e4a6f266c646b8", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "perl5"}
# template.html — portiert nach perl5
# Quelle: html, Manager: template.html
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;

use open qw(:std :encoding(UTF-8));

@ARGV == 1 or die "Usage: $0 OUTPUT_FILE\n";
my $output_path = $ARGV[0];

sub element {
    my ($tag, $attrs, @children) = @_;
    return {
        type     => 'element',
        tag      => $tag,
        attrs    => $attrs,
        children => \@children,
    };
}

sub text {
    return { type => 'text', value => $_[0] };
}

sub raw {
    return { type => 'raw', value => $_[0] };
}

sub comment {
    return { type => 'comment', value => $_[0] };
}

sub escape_text {
    my ($value) = @_;
    $value =~ s/&/&amp;/g;
    $value =~ s/</&lt;/g;
    $value =~ s/>/&gt;/g;
    return $value;
}

sub escape_attr {
    my ($value) = @_;
    $value = escape_text($value);
    $value =~ s/"/&quot;/g;
    return $value;
}

my %void_elements = map { $_ => 1 } qw(area base br col embed hr img input link meta param source track wbr);

sub render {
    my ($node) = @_;

    return escape_text($node->{value}) if $node->{type} eq 'text';
    return $node->{value}             if $node->{type} eq 'raw';
    return '<!--' . $node->{value} . '-->' if $node->{type} eq 'comment';

    if ($node->{type} eq 'element') {
        my $tag = $node->{tag};
        my $html = "<$tag";

        for my $attr (@{$node->{attrs}}) {
            my ($name, $value) = @$attr;
            $html .= ' ' . $name . '="' . escape_attr($value) . '"';
        }

        $html .= '>';
        return $html if $void_elements{$tag};

        $html .= join('', map { render($_) } @{$node->{children}});
        $html .= "</$tag>";
        return $html;
    }

    die "Unknown node type: $node->{type}\n";
}

my $document = [
    raw('<!doctype html>'),
    element('html', [['lang', 'en']],
        element('head', [],
            element('meta', [['charset', 'UTF-8']],),
            element('meta', [
                ['name', 'viewport'],
                ['content', 'width=device-width, initial-scale=1.0'],
            ],),
            element('title', [], text('Session Export')),
            element('style', [], raw('{{CSS}}')),
        ),
        element('body', [],
            element('button', [['id', 'hamburger'], ['title', 'Open sidebar']],
                element('svg', [
                    ['width', '14'],
                    ['height', '14'],
                    ['viewBox', '0 0 24 24'],
                    ['fill', 'currentColor'],
                    ['stroke', 'none'],
                ],
                    element('circle', [['cx', '6'], ['cy', '6'], ['r', '2.5']],),
                    element('circle', [['cx', '6'], ['cy', '18'], ['r', '2.5']],),
                    element('circle', [['cx', '18'], ['cy', '12'], ['r', '2.5']],),
                    element('rect', [['x', '5'], ['y', '6'], ['width', '2'], ['height', '12']],),
                    element('path', [['d', 'M6 12h10c1 0 2 0 2-2V8']],),
                ),
            ),
            element('div', [['id', 'sidebar-overlay']],),
            element('div', [['id', 'app']],
                element('aside', [['id', 'sidebar']],
                    element('div', [['class', 'sidebar-header']],
                        element('div', [['class', 'sidebar-controls']],
                            element('input', [
                                ['type', 'text'],
                                ['class', 'sidebar-search'],
                                ['id', 'tree-search'],
                                ['placeholder', 'Search...'],
                            ],),
                        ),
                        element('div', [['class', 'sidebar-filters']],
                            element('button', [
                                ['class', 'filter-btn active'],
                                ['data-filter', 'default'],
                                ['title', 'Hide settings entries'],
                            ], text('Default')),
                            element('button', [
                                ['class', 'filter-btn'],
                                ['data-filter', 'no-tools'],
                                ['title', 'Default minus tool results'],
                            ], text('No-tools')),
                            element('button', [
                                ['class', 'filter-btn'],
                                ['data-filter', 'user-only'],
                                ['title', 'Only user messages'],
                            ], text('User')),
                            element('button', [
                                ['class', 'filter-btn'],
                                ['data-filter', 'labeled-only'],
                                ['title', 'Only labeled entries'],
                            ], text('Labeled')),
                            element('button', [
                                ['class', 'filter-btn'],
                                ['data-filter', 'all'],
                                ['title', 'Show everything'],
                            ], text('All')),
                            element('button', [
                                ['class', 'sidebar-close'],
                                ['id', 'sidebar-close'],
                                ['title', 'Close'],
                            ], text('✕')),
                        ),
                    ),
                    element('div', [['class', 'tree-container'], ['id', 'tree-container']],),
                    element('div', [['class', 'tree-status'], ['id', 'tree-status']],),
                ),
                element('main', [['id', 'content']],
                    element('div', [['id', 'header-container']],),
                    element('div', [['id', 'messages']],),
                ),
                element('div', [['id', 'image-modal'], ['class', 'image-modal']],
                    element('img', [['id', 'modal-image'], ['src', ''], ['alt', '']],),
                ),
            ),
            element('script', [
                ['id', 'session-data'],
                ['type', 'application/json'],
            ], raw('{{SESSION_DATA}}')),
            comment(' Vendored libraries '),
            element('script', [],
                raw("\n      {\n        {\n          MARKED_JS;\n        }\n      }\n    "),
            ),
            comment(' highlight.js '),
            element('script', [],
                raw("\n      {\n        {\n          HIGHLIGHT_JS;\n        }\n      }\n    "),
            ),
            comment(' Main application code '),
            element('script', [],
                raw("\n      {\n        {\n          JS;\n        }\n      }\n    "),
            ),
        ),
    ),
];

my $html = join('', map { render($_) } @$document);

open my $fh, '>:encoding(UTF-8)', $output_path
    or die "Cannot open '$output_path' for writing: $!\n";
print {$fh} $html
    or die "Cannot write to '$output_path': $!\n";
close $fh
    or die "Cannot close '$output_path': $!\n";
