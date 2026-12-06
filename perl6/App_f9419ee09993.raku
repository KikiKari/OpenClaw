#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "67f3b6d95e71ee8bc942198f6b53472da42804c9c9f150b39633b7d9ec18561b", "source_sha256": "08fdd65a33a6ec90261b4ce48be82ca8338400da1b321dfc70a57bedabfa45aa", "target_language": "perl6"}
# App.css — portiert nach perl6
# Quelle: css, OpenClaw@main:src/App.css
# Erzeugt: 2026-12-05 durch ABSTRACTIONS_MANAGER.py

use v6;

# Beschreibung der Stilregeln als Datenstruktur
my @rules = (
    %(
        selector => ':root',
        decls    => [
            %( prop => 'color-scheme', value => 'dark' ),
            %( prop => 'font-family',  value => 'Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif' ),
            %( prop => 'background',   value => '#0b1020' ),
            %( prop => 'color',        value => '#eef2ff' ),
        ],
    ),
    %(
        selector => '*',
        decls    => [
            %( prop => 'box-sizing', value => 'border-box' ),
        ],
    ),
    %(
        selector => 'body',
        decls    => [
            %( prop => 'margin',     value => '0' ),
            %( prop => 'min-width',  value => '320px' ),
            %( prop => 'min-height', value => '100vh' ),
            %( prop => 'background', value => "radial-gradient(circle at 20% 20%, rgba(56, 189, 248, 0.22), transparent 30rem),\nradial-gradient(circle at 80% 10%, rgba(168, 85, 247, 0.2), transparent 28rem),\nlinear-gradient(135deg, #050816 0%, #111827 55%, #172033 100%)" ),
        ],
    ),
    %(
        selector => '.page-shell',
        decls    => [
            %( prop => 'min-height',  value => '100vh' ),
            %( prop => 'display',     value => 'grid' ),
            %( prop => 'place-items', value => 'center' ),
            %( prop => 'padding',     value => '2rem' ),
        ],
    ),
    %(
        selector => '.hero-card',
        decls    => [
            %( prop => 'width',           value => 'min(100%, 56rem)' ),
            %( prop => 'padding',         value => 'clamp(2rem, 6vw, 4.5rem)' ),
            %( prop => 'border',          value => '1px solid rgba(148, 163, 184, 0.28)' ),
            %( prop => 'border-radius',   value => '2rem' ),
            %( prop => 'background',      value => 'rgba(15, 23, 42, 0.72)' ),
            %( prop => 'box-shadow',      value => '0 2rem 6rem rgba(0, 0, 0, 0.35)' ),
            %( prop => 'backdrop-filter', value => 'blur(18px)' ),
        ],
    ),
    %(
        selector => '.eyebrow',
        decls    => [
            %( prop => 'margin',           value => '0 0 1rem' ),
            %( prop => 'color',            value => '#67e8f9' ),
            %( prop => 'font-size',        value => '0.8rem' ),
            %( prop => 'font-weight',      value => '700' ),
            %( prop => 'letter-spacing',   value => '0.18em' ),
            %( prop => 'text-transform',   value => 'uppercase' ),
        ],
    ),
    %(
        selector => 'h1',
        decls    => [
            %( prop => 'margin',         value => '0' ),
            %( prop => 'max-width',      value => '12ch' ),
            %( prop => 'font-size',      value => 'clamp(2.75rem, 8vw, 6rem)' ),
            %( prop => 'line-height',    value => '0.95' ),
            %( prop => 'letter-spacing', value => '-0.06em' ),
        ],
    ),
    %(
        selector => '.lead',
        decls    => [
            %( prop => 'margin',      value => '1.5rem 0 0' ),
            %( prop => 'max-width',   value => '42rem' ),
            %( prop => 'color',       value => '#cbd5e1' ),
            %( prop => 'font-size',   value => 'clamp(1.05rem, 2vw, 1.35rem)' ),
            %( prop => 'line-height', value => '1.65' ),
        ],
    ),
    %(
        selector => '.link-grid',
        decls    => [
            %( prop => 'display',    value => 'grid' ),
            %( prop => 'gap',        value => '0.85rem' ),
            %( prop => 'margin-top', value => '2rem' ),
        ],
    ),
    %(
        selector => '.link-grid a',
        decls    => [
            %( prop => 'display',         value => 'flex' ),
            %( prop => 'align-items',     value => 'center' ),
            %( prop => 'justify-content', value => 'space-between' ),
            %( prop => 'gap',             value => '1rem' ),
            %( prop => 'padding',         value => '1rem 1.15rem' ),
            %( prop => 'border',          value => '1px solid rgba(148, 163, 184, 0.25)' ),
            %( prop => 'border-radius',   value => '1rem' ),
            %( prop => 'color',           value => '#f8fafc' ),
            %( prop => 'text-decoration', value => 'none' ),
            %( prop => 'background',      value => 'rgba(255, 255, 255, 0.06)' ),
        ],
    ),
    %(
        selector => ".link-grid a:hover,\n.link-grid a:focus-visible",
        decls    => [
            %( prop => 'border-color', value => 'rgba(103, 232, 249, 0.75)' ),
            %( prop => 'outline',      value => 'none' ),
            %( prop => 'background',   value => 'rgba(103, 232, 249, 0.12)' ),
        ],
    ),
);

sub render-css(--> Str) {
    my @blocks;

    for @rules -> %rule {
        my @lines = %rule<selector>.split("\n");
        @lines.push('{');

        for %rule<decls>.list -> %decl {
            my $prop  = %decl<prop>;
            my @parts = %decl<value>.split("\n");

            if @parts.elems == 1 {
                @lines.push("  $prop: {@parts[0]};");
            }
            else {
                @lines.push("  $prop:");
                for @parts.kv -> $i, $part {
                    my $suffix = $i == @parts.end ?? ';' !! ',';
                    @lines.push("    $part$suffix");
                }
            }
        }

        @lines.push('}');
        @blocks.push(@lines.join("\n"));
    }

    return @blocks.join("\n\n") ~ "\n";
}

sub MAIN(Str $file = 'App.css') {
    spurt $file, render-css();
}
