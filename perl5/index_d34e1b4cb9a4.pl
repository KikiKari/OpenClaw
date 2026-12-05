#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "ea7be0acb1d452af57d98f7dc6acea6cc85c68965495b5143f9a2725c4e3d1f3", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "perl5"}
# index.css — portiert nach perl5
# Quelle: css, OpenClaw@main:src/index.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# Das Stylesheet wird als Datenstruktur beschrieben:
# Jede Regel besteht aus einem Selektor und einer Liste von Deklarationen.
# Eine Deklaration ist ein Paar [Eigenschaft, Wert]. Ein Wert ist entweder
# eine Zeichenkette oder eine Liste von Teilen, die mit Komma und
# eingeruecktem Zeilenumbruch verbunden werden.

my @rules = (
    {
        selector     => 'body',
        declarations => [
            [ 'margin', '0' ],
            [ 'font-family', [
                '-apple-system',
                'BlinkMacSystemFont',
                "'Segoe UI'",
                "'Roboto'",
                "'Oxygen'",
                "'Ubuntu'",
                "'Cantarell'",
                "'Fira Sans'",
                "'Droid Sans'",
                "'Helvetica Neue'",
                'sans-serif',
            ] ],
            [ '-webkit-font-smoothing', 'antialiased' ],
            [ '-moz-osx-font-smoothing', 'grayscale' ],
        ],
    },
    {
        selector     => 'code',
        declarations => [
            [ 'font-family', [
                'source-code-pro',
                'Menlo',
                'Monaco',
                'Consolas',
                "'Courier New'",
                'monospace',
            ] ],
        ],
    },
);

sub render_value {
    my ($value) = @_;
    return $value if ref $value ne 'ARRAY';
    return join(",\n    ", @{$value});
}

sub render_rule {
    my ($rule) = @_;
    my $css = $rule->{selector} . " {\n";
    for my $decl (@{ $rule->{declarations} }) {
        my ($property, $value) = @{$decl};
        $css .= '  ' . $property . ': ' . render_value($value) . ";\n";
    }
    $css .= "}\n";
    return $css;
}

sub render_stylesheet {
    my (@rules) = @_;
    return join("\n", map { render_rule($_) } @rules);
}

my $filename = shift @ARGV;
if (!defined $filename) {
    die "Aufruf: $0 <ausgabedatei>\n";
}

my $css = render_stylesheet(@rules);

open my $fh, '>', $filename
    or die "Kann '$filename' nicht zum Schreiben oeffnen: $!\n";
print {$fh} $css
    or die "Fehler beim Schreiben nach '$filename': $!\n";
close $fh
    or die "Fehler beim Schliessen von '$filename': $!\n";

exit 0;
