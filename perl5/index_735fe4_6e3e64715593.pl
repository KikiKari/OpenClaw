#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "8ec3c222232f822d342c5dcbb82d55c8d16e14786041ae64809fe3e7d948607d", "source_sha256": "735fe4b2c74b10f265f715cd4e85d574f46a7132d2e592703b5e712888470105", "target_language": "perl5"}
# index.html — portiert nach perl5
# Quelle: html, OpenClaw@main:index.html
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use utf8;

sub escape_attr {
    my ($value) = @_;
    $value =~ s/&/&amp;/g;
    $value =~ s/"/&quot;/g;
    $value =~ s/</&lt;/g;
    $value =~ s/>/&gt;/g;
    return $value;
}

sub escape_text {
    my ($value) = @_;
    $value =~ s/&/&amp;/g;
    $value =~ s/</&lt;/g;
    $value =~ s/>/&gt;/g;
    return $value;
}

sub attr_string {
    my (@pairs) = @_;
    my @attrs;
    while (@pairs) {
        my $name = shift @pairs;
        my $value = shift @pairs;
        push @attrs, $name . '="' . escape_attr($value) . '"';
    }
    return @attrs ? ' ' . join(' ', @attrs) : '';
}

sub open_tag {
    my ($indent, $name, @pairs) = @_;
    return (' ' x $indent) . '<' . $name . attr_string(@pairs) . '>';
}

sub close_tag {
    my ($indent, $name) = @_;
    return (' ' x $indent) . '</' . $name . '>';
}

sub void_element {
    my ($indent, $name, @pairs) = @_;
    return (' ' x $indent) . '<' . $name . attr_string(@pairs) . ' />';
}

sub multiline_void_element {
    my ($indent, $name, @pairs) = @_;
    my @lines;
    push @lines, (' ' x $indent) . '<' . $name;
    while (@pairs) {
        my $attr_name = shift @pairs;
        my $attr_value = shift @pairs;
        push @lines, (' ' x ($indent + 2)) . $attr_name . '="' . escape_attr($attr_value) . '"';
    }
    push @lines, (' ' x $indent) . '/>';
    return @lines;
}

sub element {
    my ($indent, $name, $content, @pairs) = @_;
    return (' ' x $indent) . '<' . $name . attr_string(@pairs) . '>'
        . escape_text($content)
        . '</' . $name . '>';
}

sub comment_block {
    my ($indent, @lines) = @_;
    my @out;
    push @out, (' ' x $indent) . '<!--';
    for my $line (@lines) {
        if ($line eq '') {
            push @out, '';
        } else {
            push @out, (' ' x ($indent + 2)) . $line;
        }
    }
    push @out, (' ' x $indent) . '-->';
    return @out;
}

die "Usage: $0 <output-file>\n" unless @ARGV == 1;
my $outfile = shift @ARGV;

my @lines;
push @lines, '<!DOCTYPE html>';
push @lines, open_tag(0, 'html', lang => 'de');
push @lines, open_tag(2, 'head');
push @lines, void_element(4, 'meta', charset => 'utf-8');
push @lines, void_element(4, 'link', rel => 'icon', href => '/favicon.ico');
push @lines, void_element(4, 'meta', name => 'viewport', content => 'width=device-width, initial-scale=1');
push @lines, void_element(4, 'meta', name => 'theme-color', content => '#0b1020');
push @lines, multiline_void_element(
    4,
    'meta',
    name => 'description',
    content => 'OpenClaw Startseite für Repository, Dokumentation und Frontend-Branch.'
);
push @lines, void_element(4, 'link', rel => 'apple-touch-icon', href => '/logo192.png');
push @lines, comment_block(
    4,
    'manifest.json provides metadata used when your web app is installed on a',
    "user's mobile device or desktop. See https://developers.google.com/web/fundamentals/web-app-manifest/"
);
push @lines, void_element(4, 'link', rel => 'manifest', href => '/manifest.json');
push @lines, element(4, 'title', 'OpenClaw');
push @lines, close_tag(2, 'head');
push @lines, open_tag(2, 'body');
push @lines, element(4, 'noscript', 'You need to enable JavaScript to run this app.');
push @lines, element(4, 'div', '', id => 'root');
push @lines, comment_block(
    4,
    'This HTML file is a template.',
    'If you open it directly in the browser, you will see an empty page.',
    '',
    'You can add webfonts, meta tags, or analytics to this file.',
    'The build step will place the bundled scripts into the <body> tag.',
    '',
    'To begin the development, run `npm start` or `yarn start`.',
    'To create a production bundle, use `npm run build` or `yarn build`.'
);
push @lines, close_tag(2, 'body');
push @lines, element(2, 'script', '', type => 'module', src => '/src/index.jsx');
push @lines, close_tag(0, 'html');

open my $fh, '>:encoding(UTF-8)', $outfile
    or die "Cannot open $outfile: $!\n";
print {$fh} join("\n", @lines), "\n";
close $fh
    or die "Cannot close $outfile: $!\n";
