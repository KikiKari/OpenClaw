#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "b5d32aac43de31a8177f87474ec36c03d551a1f8d2753b64fbaac760170beac3", "source_sha256": "96e8663e926f71c6b1a355b794bf7ff5344b02ff0653455b4248fc26545b5836", "target_language": "perl6"}
# OnboardingandProjects_canvablock.html — portiert nach perl6
# Quelle: html, Manager: OnboardingandProjects_canvablock.html
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

class HtmlNode {
    has Str $.kind;
    has Str $.raw = '';
    has Str $.tag = '';
    has @.children;
}

sub tag-name(Str:D $raw --> Str) {
    return '' unless $raw.starts-with('<');

    my $rest = $raw.substr(1).trim-leading;
    $rest = $rest.substr(1).trim-leading if $rest.starts-with('/');

    my $name = '';
    for $rest.comb -> $char {
        last if $char eq ' ' || $char eq "\t" || $char eq "\r"
            || $char eq "\n" || $char eq '/' || $char eq '>';
        $name ~= $char;
    }
    $name.lc
}

sub tag-end(Str:D $source, Int:D $start --> Mu) {
    my $quote = '';
    for $start ..^ $source.chars -> $position {
        my $char = $source.substr($position, 1);

        if $quote ne '' {
            $quote = '' if $char eq $quote;
        }
        elsif $char eq '"' || $char eq "'" {
            $quote = $char;
        }
        elsif $char eq '>' {
            return $position;
        }
    }
    Nil
}

sub serialize(HtmlNode:D $node --> Str) {
    return $node.raw unless $node.kind eq 'root';
    join '', $node.children.map({ serialize($_) })
}

sub build-document(Str:D $source --> HtmlNode) {
    my $root = HtmlNode.new(kind => 'root');
    my @stack = $root;
    my $position = 0;
    my %void-tags = (
        area => True, base => True, br => True, col => True, embed => True,
        hr => True, img => True, input => True, link => True, meta => True,
        param => True, source => True, track => True, wbr => True
    );

    while $position < $source.chars {
        if $source.substr($position, 4) eq '<!--' {
            my $end = $source.index('-->', $position + 4);
            my $after = $end.defined ?? $end + 3 !! $source.chars;
            my $raw = $source.substr($position, $after - $position);
            @stack[*-1].children.push(
                HtmlNode.new(kind => 'comment', raw => $raw)
            );
            $position = $after;
            next;
        }

        unless $source.substr($position, 1) eq '<' {
            my $next = $source.index('<', $position) // $source.chars;
            my $raw = $source.substr($position, $next - $position);
            @stack[*-1].children.push(
                HtmlNode.new(kind => 'text', raw => $raw)
            );
            $position = $next;
            next;
        }

        my $end = tag-end($source, $position);
        unless $end.defined {
            my $raw = $source.substr($position);
            @stack[*-1].children.push(
                HtmlNode.new(kind => 'text', raw => $raw)
            );
            last;
        }

        my $raw = $source.substr($position, $end - $position + 1);

        if $raw.starts-with('<!') || $raw.starts-with('<?') {
            @stack[*-1].children.push(
                HtmlNode.new(kind => 'declaration', raw => $raw)
            );
            $position = $end + 1;
            next;
        }

        my $name = tag-name($raw);
        if $raw.substr(0, 2) eq '</' {
            my $match = -1;
            for ^@stack.elems -> $index {
                if @stack[$index].tag eq $name {
                    $match = $index;
                }
            }

            if $match >= 0 {
                @stack[$match].children.push(
                    HtmlNode.new(kind => 'tag-end', raw => $raw, tag => $name)
                );
                while @stack.elems > $match + 1 {
                    @stack.pop;
                }
            }
            else {
                @stack[*-1].children.push(
                    HtmlNode.new(kind => 'tag-end', raw => $raw, tag => $name)
                );
            }

            $position = $end + 1;
            next;
        }

        my $element = HtmlNode.new(
            kind => 'element',
            raw => $raw,
            tag => $name
        );
        @stack[*-1].children.push($element);
        $position = $end + 1;

        my $inside = $raw.chars > 2
            ?? $raw.substr(1, $raw.chars - 2).trim-trailing
            !! '';
        my $self-closing = $inside.ends-with('/');
        next if $self-closing || %void-tags{$name};

        @stack.push($element);

        if $name eq 'script' || $name eq 'style' {
            my $close = $source.index('</' ~ $name, $position);
            my $body-end = $close.defined ?? $close !! $source.chars;
            if $body-end > $position {
                @stack[*-1].children.push(
                    HtmlNode.new(
                        kind => 'raw-text',
                        raw => $source.substr($position, $body-end - $position)
                    )
                );
            }
            $position = $body-end;
        }
    }

    $root
}

die "Aufruf: raku generator.raku AUSGABEDATEI [QUELLDATEI]\n"
    unless @*ARGS.elems >= 1;

my $output-path = @*ARGS[0];
my $input-path = @*ARGS[1] // 'OnboardingandProjects_canvablock.html';

my $source = $input-path.IO.slurp(:enc<utf8>);
my $tree = build-document($source);
$output-path.IO.spurt(serialize($tree), :enc<utf8>);
