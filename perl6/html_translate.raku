#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "931ba1ba6caab12d9566ea0ef73582d9c3a41b7c7f2b10a21b8e9adeb67c8de0", "source_sha256": "04efde297083102c20b5caf33f76d4e5638a8f6b50c3d7c5e9b15e889a91b227", "target_language": "perl6"}
# html_translate.go — portiert nach perl6
# Quelle: go, workspace@local:skills/github-clones/openclaw/scripts/docs-i18n/html_translate.go
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

sub is-ascii-alpha(Str:D $char --> Bool) {
    return False unless $char.chars;
    my $code = $char.ord;
    return ($code >= 65 && $code <= 90) || ($code >= 97 && $code <= 122);
}

sub find-html-tag(Str:D $source, Int:D $start --> Mu) {
    return Nil unless $start < $source.chars && $source.substr($start, 1) eq '<';

    my $pos = $start + 1;
    my $closing = False;

    if $pos < $source.chars && $source.substr($pos, 1) eq '/' {
        $closing = True;
        $pos++;
    }

    return Nil unless $pos < $source.chars && is-ascii-alpha($source.substr($pos, 1));

    my $name-start = $pos;
    while $pos < $source.chars {
        my $char = $source.substr($pos, 1);
        last unless $char ~~ /<[A..Z a..z 0..9 : _ -]>/;
        $pos++;
    }

    my $name = $source.substr($name-start, $pos - $name-start);
    my $quote = '';

    while $pos < $source.chars {
        my $char = $source.substr($pos, 1);

        if $quote.chars {
            $quote = '' if $char eq $quote;
        } elsif $char eq '"' || $char eq "'" {
            $quote = $char;
        } elsif $char eq '>' {
            my $kind = $closing ?? 'end' !! 'start';
            my $before-close = $pos - 1;
            while $before-close >= $start && $source.substr($before-close, 1) ~~ /\s/ {
                $before-close--;
            }
            if !$closing && $before-close >= $start && $source.substr($before-close, 1) eq '/' {
                $kind = 'self';
            }

            return [$kind, $name.lc, $pos + 1];
        }

        $pos++;
    }

    return Nil;
}

sub find-special-html-token(Str:D $source, Int:D $start --> Mu) {
    my $remaining = $source.substr($start);

    for ['<!--', '-->', 'comment'],
        ['<![CDATA[', ']]>', 'declaration'],
        ['<?', '?>', 'declaration'] -> $spec {
        my ($prefix, $terminator, $kind) = $spec.list;
        if $remaining.starts-with($prefix) {
            my $end = $source.index($terminator, $start + $prefix.chars);
            return [$kind, $end < 0 ?? $source.chars !! $end + $terminator.chars]
                if $end < 0 || $end >= 0;
        }
    }

    if $remaining.starts-with('<!') {
        my $pos = $start + 2;
        my $quote = '';
        while $pos < $source.chars {
            my $char = $source.substr($pos, 1);
            if $quote.chars {
                $quote = '' if $char eq $quote;
            } elsif $char eq '"' || $char eq "'" {
                $quote = $char;
            } elsif $char eq '>' {
                return ['declaration', $pos + 1];
            }
            $pos++;
        }
        return ['declaration', $source.chars];
    }

    return Nil;
}

sub find-html-token-at(Str:D $source, Int:D $start --> Mu) {
    my $special = find-special-html-token($source, $start);
    return $special if $special.defined;
    return find-html-tag($source, $start);
}

sub html-lines(Str:D $body --> Array) {
    my @lines;
    my $pos = 0;
    my $length = $body.chars;

    while $pos < $length {
        my $newline = $body.index("\n", $pos);
        if $newline >= 0 {
            my $text = $body.substr($pos, $newline - $pos);
            $text = $text.substr(0, $text.chars - 1) if $text.ends-with("\r");
            @lines.push({
                start => $pos,
                stop  => $newline + 1,
                text  => $text
            });
            $pos = $newline + 1;
        } else {
            my $text = $body.substr($pos);
            $text = $text.substr(0, $text.chars - 1) if $text.ends-with("\r");
            @lines.push({
                start => $pos,
                stop  => $length,
                text  => $text
            });
            $pos = $length;
        }
    }

    return @lines;
}

sub html-block-kind(Str:D $line, %block-tags --> Mu) {
    my $indent = 0;
    while $indent < $line.chars && $indent < 4 && $line.substr($indent, 1) eq ' ' {
        $indent++;
    }
    return Nil if $indent > 3;

    my $rest = $line.substr($indent);

    if $rest.starts-with('<!--') {
        return ['comment', ''];
    }
    if $rest.starts-with('<?') {
        return ['processing', ''];
    }
    if $rest.starts-with('<![CDATA[') {
        return ['cdata', ''];
    }
    if $rest.starts-with('<!') && $rest.chars > 2 {
        my $char = $rest.substr(2, 1);
        return ['declaration', ''] if $char ge 'A' && $char le 'Z';
    }

    my $tag = find-html-tag($rest, 0);
    if $tag.defined {
        my $kind = $tag[0];
        my $name = $tag[1];
        if $kind ne 'self' && ($name eq 'script' || $name eq 'pre' || $name eq 'style' || $name eq 'textarea') {
            return ['raw', $name] if $kind eq 'start';
        }
        return ['block-tag', $name] if %block-tags{$name}:exists;
        return ['tag', $name];
    }

    return Nil;
}

sub find-html-block-spans(Str:D $body --> Array) {
    my %block-tags;
    %block-tags{$_} = True for <
        address article aside base basefont blockquote body caption center col colgroup
        dd details dialog dir div dl dt fieldset figcaption figure footer form frame
        frameset h1 h2 h3 h4 h5 h6 head header hr html iframe legend li link main menu
        menuitem meta nav noframes ol optgroup option p param search section summary
        table tbody td tfoot th thead title tr track ul
    >;

    my @lines = html-lines($body);
    my @spans;
    my $index = 0;

    while $index < @lines.elems {
        my $line = @lines[$index]<text>;
        my $kind-info = html-block-kind($line, %block-tags);
        unless $kind-info.defined {
            $index++;
            next;
        }

        my $kind = $kind-info[0];
        my $name = $kind-info[1];
        my $end-index = $index;

        if $kind eq 'raw' {
            my $close = '</' ~ $name;
            while $end-index < @lines.elems {
                my $current = @lines[$end-index]<text>.lc;
                if $current.index($close) >= 0 {
                    last;
                }
                $end-index++;
            }
            $end-index = @lines.elems - 1 if $end-index >= @lines.elems;
        } elsif $kind eq 'comment' || $kind eq 'processing' || $kind eq 'cdata' || $kind eq 'declaration' {
            my $terminator = $kind eq 'comment' ?? '-->' !!
                $kind eq 'processing' ?? '?>' !!
                $kind eq 'cdata' ?? ']]>' !! '>';
            while $end-index < @lines.elems {
                last if @lines[$end-index]<text>.index($terminator) >= 0;
                $end-index++;
            }
            $end-index = @lines.elems - 1 if $end-index >= @lines.elems;
        } else {
            $end-index++;
            while $end-index < @lines.elems && @lines[$end-index]<text>.trim.chars > 0 {
                $end-index++;
            }
            $end-index-- if $end-index >= @lines.elems || @lines[$end-index]<text>.trim.chars == 0;
        }

        if $end-index >= $index && $end-index < @lines.elems {
            @spans.push([
                @lines[$index]<start>,
                @lines[$end-index]<stop>
            ]);
        }

        $index = $end-index + 1;
    }

    return @spans;
}

sub shouldTranslateHTMLText(Int:D $skip-depth, Str:D $text --> Bool) {
    return False if $text.trim.chars == 0;
    return $skip-depth == 0;
}

sub isSkipTag(Str:D $tag --> Bool) {
    return $tag eq 'code' || $tag eq 'pre' || $tag eq 'script' || $tag eq 'style';
}

sub translateHTMLBlock($ctx, $translator, Str:D $html-text, Str:D $src-lang, Str:D $tgt-lang --> Str) {
    my $out = '';
    my $skip-depth = 0;
    my $pos = 0;
    my $length = $html-text.chars;

    while $pos < $length {
        my $token = find-html-token-at($html-text, $pos);

        unless $token.defined {
            my $next = $pos + 1;
            while $next < $length && !find-html-token-at($html-text, $next).defined {
                $next++;
            }
            $out ~= $html-text.substr($pos, $next - $pos);
            $pos = $next;
            next;
        }

        if $token[0] eq 'comment' || $token[0] eq 'declaration' {
            my $raw = $html-text.substr($pos, $token[1] - $pos);
            $out ~= $raw;
            $pos = $token[1];
            next;
        }

        my $tag = find-html-tag($html-text, $pos);
        unless $tag.defined {
            $out ~= $html-text.substr($pos, 1);
            $pos++;
            next;
        }

        my $raw = $html-text.substr($pos, $tag[2] - $pos);
        if $tag[0] eq 'start' {
            $out ~= $raw;
            $skip-depth++ if isSkipTag($tag[1]);
        } elsif $tag[0] eq 'end' {
            $out ~= $raw;
            $skip-depth-- if isSkipTag($tag[1]) && $skip-depth > 0;
        } else {
            $out ~= $raw;
        }
        $pos = $tag[2];

        if $pos < $length && $html-text.substr($pos, 1) ne '<' {
            my $text-start = $pos;
            while $pos < $length && $html-text.substr($pos, 1) ne '<' {
                $pos++;
            }
            my $text = $html-text.substr($text-start, $pos - $text-start);
            if shouldTranslateHTMLText($skip-depth, $text) {
                $out ~= $translator.Translate($ctx, $text, $src-lang, $tgt-lang);
            } else {
                $out ~= $text;
            }
        }
    }

    return $out;
}

sub applyHTMLReplacements(Str:D $body, @replacements --> Str) {
    return $body unless @replacements.elems;

    my @sorted = @replacements.sort({ $^a[0] <=> $^b[0] });
    my $out = '';
    my $last = 0;

    for @sorted -> $replacement {
        my ($start, $stop, $value) = $replacement.list;
        next if $start < $last;
        $out ~= $body.substr($last, $start - $last);
        $out ~= $value;
        $last = $stop;
    }

    $out ~= $body.substr($last);
    return $out;
}

sub translateHTMLBlocks($ctx, $translator, Str:D $body, Str:D $src-lang, Str:D $tgt-lang --> Str) {
    my @spans = find-html-block-spans($body);
    return $body unless @spans.elems;

    my @replacements;
    for @spans -> $span {
        my $start = $span[0];
        my $stop = $span[1];
        next if $start >= $stop;

        my $html-text = $body.substr($start, $stop - $start);
        my $translated = translateHTMLBlock($ctx, $translator, $html-text, $src-lang, $tgt-lang);
        @replacements.push([$start, $stop, $translated]);
    }

    return applyHTMLReplacements($body, @replacements);
}
