#!/usr/bin/perl
# abstraction-provenance: {"artifact_sha256": "248392817500cf01fd8ec54365543793992ebf233bdae48a0a2fe148d6a3f9d1", "source_sha256": "47d390b58fc734629c213c66e58cb7f0c68bbd896bac294215d12289e5e21c07", "target_language": "perl5"}
# gateway-styles.css — portiert nach perl5
# Quelle: css, OpenClaw@main:examples/gateway-styles.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;

# Erzeugt das OpenClaw-Gateway-Dashboard-Stylesheet.
# Aufruf: ./gateway-styles.pl [ausgabedatei]  (Standard: gateway-styles.css, "-" = STDOUT)

my $outfile = shift @ARGV;
$outfile = 'gateway-styles.css' unless defined $outfile && length $outfile;

# Aufbau des Stylesheets als nachvollziehbare Struktur:
#   { type => 'comment', text   => ... }
#   { type => 'rule', selectors => [...], decls => [[prop, wert], ...],
#     compact => 1  (einzeilig),  align => 1 (Werte spaltengleich) }
my @nodes = (
    { type => 'comment', text => 'OpenClaw Gateway Dashboard' },

    { type      => 'rule',
      selectors => [ '*', '*::before', '*::after' ],
      compact   => 1,
      decls     => [ [ 'box-sizing', 'border-box' ],
                     [ 'margin',     '0' ],
                     [ 'padding',    '0' ] ] },

    { type      => 'rule',
      selectors => [':root'],
      align     => 1,
      decls     => [ [ '--bg',      '#0d1117' ],
                     [ '--surface', '#161b22' ],
                     [ '--border',  '#30363d' ],
                     [ '--text',    '#e6edf3' ],
                     [ '--muted',   '#8b949e' ],
                     [ '--green',   '#3fb950' ],
                     [ '--yellow',  '#d29922' ],
                     [ '--red',     '#f85149' ],
                     [ '--accent',  '#58a6ff' ] ] },

    { type      => 'rule',
      selectors => ['body'],
      decls     => [ [ 'background',  'var(--bg)' ],
                     [ 'color',       'var(--text)' ],
                     [ 'font-family', '-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif' ],
                     [ 'min-height',  '100vh' ] ] },

    { type      => 'rule',
      selectors => ['header'],
      decls     => [ [ 'display',       'flex' ],
                     [ 'align-items',   'center' ],
                     [ 'gap',           '1rem' ],
                     [ 'padding',       '1.25rem 2rem' ],
                     [ 'border-bottom', '1px solid var(--border)' ],
                     [ 'background',    'var(--surface)' ] ] },

    { type      => 'rule',
      selectors => ['header h1'],
      compact   => 1,
      decls     => [ [ 'font-size', '1.25rem' ],
                     [ 'color',     'var(--accent)' ] ] },

    { type      => 'rule',
      selectors => ['.badge'],
      decls     => [ [ 'padding',      '.25rem .75rem' ],
                     [ 'border-radius', '999px' ],
                     [ 'font-size',    '.75rem' ],
                     [ 'font-weight',  '600' ],
                     [ 'background',   'var(--border)' ],
                     [ 'color',        'var(--muted)' ] ] },

    { type      => 'rule',
      selectors => ['.badge.ok'],
      compact   => 1,
      decls     => [ [ 'background', '#1a3a2a' ],
                     [ 'color',      'var(--green)' ] ] },

    { type      => 'rule',
      selectors => ['.badge.warn'],
      compact   => 1,
      decls     => [ [ 'background', '#3a2e0a' ],
                     [ 'color',      'var(--yellow)' ] ] },

    { type      => 'rule',
      selectors => ['.badge.error'],
      compact   => 1,
      decls     => [ [ 'background', '#3a1010' ],
                     [ 'color',      'var(--red)' ] ] },

    { type      => 'rule',
      selectors => ['main'],
      compact   => 1,
      decls     => [ [ 'padding',   '2rem' ],
                     [ 'max-width', '960px' ],
                     [ 'margin',    '0 auto' ] ] },

    { type      => 'rule',
      selectors => ['.grid'],
      decls     => [ [ 'display',               'grid' ],
                     [ 'grid-template-columns', 'repeat(auto-fit, minmax(260px, 1fr))' ],
                     [ 'gap',                   '1rem' ],
                     [ 'margin-bottom',         '2rem' ] ] },

    { type      => 'rule',
      selectors => ['.card'],
      decls     => [ [ 'background',    'var(--surface)' ],
                     [ 'border',        '1px solid var(--border)' ],
                     [ 'border-radius', '8px' ],
                     [ 'padding',       '1.25rem' ],
                     [ 'position',      'relative' ] ] },

    { type      => 'rule',
      selectors => ['.card h2'],
      compact   => 1,
      decls     => [ [ 'font-size',     '1rem' ],
                     [ 'margin-bottom', '.25rem' ] ] },

    { type      => 'rule',
      selectors => ['.card .endpoint'],
      compact   => 1,
      decls     => [ [ 'font-size', '.8rem' ],
                     [ 'color',     'var(--muted)' ] ] },

    { type      => 'rule',
      selectors => ['.status-dot'],
      decls     => [ [ 'position',      'absolute' ],
                     [ 'top',           '1.25rem' ],
                     [ 'right',         '1.25rem' ],
                     [ 'width',         '10px' ],
                     [ 'height',        '10px' ],
                     [ 'border-radius', '50%' ],
                     [ 'background',    'var(--border)' ] ] },

    { type      => 'rule',
      selectors => ['.status-dot.green'],
      compact   => 1,
      decls     => [ [ 'background', 'var(--green)' ],
                     [ 'box-shadow', '0 0 6px var(--green)' ] ] },

    { type      => 'rule',
      selectors => ['.status-dot.red'],
      compact   => 1,
      decls     => [ [ 'background', 'var(--red)' ],
                     [ 'box-shadow', '0 0 6px var(--red)' ] ] },

    { type      => 'rule',
      selectors => ['.metrics h2'],
      compact   => 1,
      decls     => [ [ 'font-size',     '1rem' ],
                     [ 'margin-bottom', '1rem' ] ] },

    { type      => 'rule',
      selectors => ['table'],
      decls     => [ [ 'width',           '100%' ],
                     [ 'border-collapse', 'collapse' ],
                     [ 'font-size',       '.875rem' ] ] },

    { type      => 'rule',
      selectors => [ 'th', 'td' ],
      decls     => [ [ 'padding',       '.625rem 1rem' ],
                     [ 'text-align',    'left' ],
                     [ 'border-bottom', '1px solid var(--border)' ] ] },

    { type      => 'rule',
      selectors => ['th'],
      compact   => 1,
      decls     => [ [ 'color',       'var(--muted)' ],
                     [ 'font-weight', '500' ] ] },

    { type      => 'rule',
      selectors => ['tr:last-child td'],
      compact   => 1,
      decls     => [ [ 'border-bottom', 'none' ] ] },
);

# Deklarationen eines Blocks rendern; optional die Werte spaltengleich ausrichten.
sub render_declarations {
    my ( $decls, $align ) = @_;

    if ($align) {
        my $width = 0;
        for my $d (@$decls) {
            my $len = length $d->[0];
            $width = $len if $len > $width;
        }
        my $out = '';
        for my $d (@$decls) {
            my ( $prop, $value ) = @$d;
            my $pad = ' ' x ( $width - length($prop) + 2 );
            $out .= "  $prop:$pad$value;\n";
        }
        return $out;
    }

    my $out = '';
    for my $d (@$decls) {
        $out .= "  $d->[0]: $d->[1];\n";
    }
    return $out;
}

# Einen Regelblock rendern (einzeilig oder mehrzeilig).
sub render_rule {
    my ($rule) = @_;
    my $selector = join( ', ', @{ $rule->{selectors} } );

    if ( $rule->{compact} ) {
        my $body = join( ' ', map { "$_->[0]: $_->[1];" } @{ $rule->{decls} } );
        return "$selector { $body }\n";
    }

    return "$selector {\n"
        . render_declarations( $rule->{decls}, $rule->{align} )
        . "}\n";
}

# Dokument zusammensetzen: Bloecke durch Leerzeilen getrennt.
my @chunks;
for my $node (@nodes) {
    if ( $node->{type} eq 'comment' ) {
        push @chunks, "/* $node->{text} */\n";
    }
    else {
        push @chunks, render_rule($node);
    }
}
my $css = join( "\n", @chunks );

# Ausgabe in die uebergebene Datei schreiben.
if ( $outfile eq '-' ) {
    print $css;
}
else {
    open my $fh, '>', $outfile
        or die "Kann '$outfile' nicht zum Schreiben oeffnen: $!\n";
    print {$fh} $css
        or die "Schreibfehler in '$outfile': $!\n";
    close $fh
        or die "Kann '$outfile' nicht schliessen: $!\n";
}

exit 0;
