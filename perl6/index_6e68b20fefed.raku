#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "329c7802070e1875855e21a2e63bd2e4f8a64bfa10888fc68e46fcb3936c6f7c", "source_sha256": "daf22c296c801d3d533083361cc59fbdc22e5bfe528aa4bad1973b54cc5448a4", "target_language": "perl6"}
# index.css — portiert nach perl6
# Quelle: css, OpenClaw@main:src/index.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

# Erzeugt das CSS-Dokument (index.css) strukturell und schreibt es in die
# als Parameter uebergebene Datei.

constant MAX-LINE    = 80;
constant INDENT      = '  ';
constant CONT-INDENT = '    ';

# Eine einzelne CSS-Deklaration: Eigenschaft plus Wertteile.
# Mehrere Wertteile werden als Komma-Liste ausgegeben (z. B. font-family).
class Declaration {
    has Str $.property;
    has Str @.parts;
}

# Eine CSS-Regel: Selektor plus Liste von Deklarationen.
class Rule {
    has Str $.selector;
    has Declaration @.declarations;
}

# Formatiert eine Deklaration inklusive Zeilenumbruch der Werteliste.
sub render-declaration(Declaration $decl --> Str) {
    my @parts = $decl.parts;
    my $prefix = INDENT ~ $decl.property ~ ': ';

    my @lines;
    my $line = $prefix;
    my $has-item = False;

    for @parts.kv -> $i, $part {
        my $last = ($i == @parts.end);
        my $text = $last ?? $part !! ($part ~ ',');
        my $piece = $has-item ?? (' ' ~ $text) !! $text;
        my $extra = $last ?? 1 !! 0;   # das abschliessende Semikolon

        if $has-item && ($line.chars + $piece.chars + $extra) > MAX-LINE {
            @lines.push($line);
            $line = CONT-INDENT ~ $text;
        }
        else {
            $line = $line ~ $piece;
        }
        $has-item = True;
    }

    @lines.push($line ~ ';');
    return @lines.join("\n");
}

# Formatiert eine komplette Regel mit geschweiften Klammern.
sub render-rule(Rule $rule --> Str) {
    my @lines = ($rule.selector ~ ' {');
    for $rule.declarations -> $decl {
        @lines.push(render-declaration($decl));
    }
    @lines.push('}');
    return @lines.join("\n");
}

# Formatiert das gesamte Stylesheet; Regeln werden durch Leerzeilen getrennt.
sub render-stylesheet(@rules --> Str) {
    return @rules.map({ render-rule($_) }).join("\n\n") ~ "\n";
}

my @stylesheet =
    Rule.new(
        selector     => 'body',
        declarations => [
            Declaration.new(
                property => 'margin',
                parts    => ['0'],
            ),
            Declaration.new(
                property => 'font-family',
                parts    => [
                    '-apple-system', 'BlinkMacSystemFont', "'Segoe UI'", "'Roboto'",
                    "'Oxygen'", "'Ubuntu'", "'Cantarell'", "'Fira Sans'",
                    "'Droid Sans'", "'Helvetica Neue'", 'sans-serif',
                ],
            ),
            Declaration.new(
                property => '-webkit-font-smoothing',
                parts    => ['antialiased'],
            ),
            Declaration.new(
                property => '-moz-osx-font-smoothing',
                parts    => ['grayscale'],
            ),
        ],
    ),
    Rule.new(
        selector     => 'code',
        declarations => [
            Declaration.new(
                property => 'font-family',
                parts    => [
                    'source-code-pro', 'Menlo', 'Monaco', 'Consolas',
                    "'Courier New'", 'monospace',
                ],
            ),
        ],
    );

# Parameter: Zieldatei (Standard: index.css)
sub MAIN(Str $file = 'index.css') {
    $file.IO.spurt(render-stylesheet(@stylesheet));
}
