#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "bf758e912aa2dbfdd2ffac3c7bc5fdfb521d56655dad959c1c5034223e1b8e2e", "source_sha256": "db924e0690ebb1828086a3647ae073c3959f9a0ddf48814dea75068fb2038ce8", "target_language": "perl6"}
# components.css — portiert nach perl6
# Quelle: css, workspace@local:skills/github-clones/openclaw/ui/src/styles/components.css
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

class CssText {
    has Str $.text is required;

    method render(--> Str) {
        $!text
    }
}

class CssBlock {
    has Str $.prefix is required;
    has @.children;
    has Str $.suffix = '}';

    method render(--> Str) {
        $!prefix ~ '{' ~ @!children.map(*.render).join ~ $!suffix
    }
}

class CssParser {
    has Str $.source is required;
    has Int $!position = 0;

    method parse-sequence(Bool:D $nested = False --> Array) {
        my @nodes;
        my $plain = '';
        my $quote = '';
        my $escaped = False;
        my $paren-depth = 0;
        my $length = $!source.chars;

        while $!position < $length {
            my $char = $!source.substr($!position, 1);

            if $quote ne '' {
                $plain ~= $char;
                $!position++;

                if $escaped {
                    $escaped = False;
                } elsif $char eq '\\' {
                    $escaped = True;
                } elsif $char eq $quote {
                    $quote = '';
                }
                next;
            }

            if $char eq '/' && $!position + 1 < $length
                && $!source.substr($!position + 1, 1) eq '*' {
                my $end = $!source.index('*/', $!position + 2);
                die 'Nicht abgeschlossener CSS-Kommentar'
                    unless $end.defined;
                my $comment-end = $end + 2;
                $plain ~= $!source.substr(
                    $!position,
                    $comment-end - $!position
                );
                $!position = $comment-end;
                next;
            }

            if $char eq '"' || $char eq "'" {
                $quote = $char;
                $plain ~= $char;
                $!position++;
                next;
            }

            if $char eq '(' {
                $paren-depth++;
                $plain ~= $char;
                $!position++;
                next;
            }

            if $char eq ')' {
                $paren-depth-- if $paren-depth > 0;
                $plain ~= $char;
                $!position++;
                next;
            }

            if $paren-depth == 0 && $char eq '{' {
                @nodes.push(CssText.new(text => $plain)) if $plain ne '';
                $plain = '';
                $!position++;
                my @children = self.parse-sequence(True);
                @nodes.push(CssBlock.new(
                    prefix   => @nodes ?? '' !! '',
                    children => @children,
                ));
                my $block = @nodes.pop;
                my $prefix = '';
                if @nodes && @nodes[*-1] ~~ CssText {
                    $prefix = @nodes.pop.text;
                }
                @nodes.push(CssBlock.new(
                    prefix   => $prefix,
                    children => @children,
                ));
                next;
            }

            if $paren-depth == 0 && $char eq '}' {
                die 'Unerwartete schliessende CSS-Klammer' unless $nested;
                @nodes.push(CssText.new(text => $plain)) if $plain ne '';
                $!position++;
                return @nodes.Array;
            }

            $plain ~= $char;
            $!position++;
        }

        die 'Nicht abgeschlossener CSS-Block' if $nested;
        die 'Nicht abgeschlossene CSS-Zeichenkette' if $quote ne '';
        @nodes.push(CssText.new(text => $plain)) if $plain ne '';
        @nodes.Array
    }
}

die "Aufruf: raku components.raku AUSGABEDATEI [EINGABEDATEI]\n"
    unless @*ARGS.elems == 1 || @*ARGS.elems == 2;

my $output-path = @*ARGS[0];
my $input-path = @*ARGS.elems == 2 ?? @*ARGS[1] !! 'components.css';

my $source = $input-path.IO.slurp;
my $parser = CssParser.new(source => $source);
my @stylesheet = $parser.parse-sequence;

my $document = @stylesheet.map(*.render).join;
$output-path.IO.spurt($document);
