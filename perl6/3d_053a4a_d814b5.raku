#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "59b527c6b2413013c46d9df3f0aa0e08d545ceb454b57fc1fba9713150d19c1a", "source_sha256": "d814b5fa581b3080572e19531ba742ecaaed31a441357b0bd0b5136aaeffef55", "target_language": "perl6"}
# 3d_053a4a.css — portiert nach perl6
# Quelle: css, Projects@abstractions:css/3d_053a4a.css
# Erzeugt: 2027-01-01 durch ABSTRACTIONS_MANAGER.py

use v6;

# 3d.html — portiert nach css
# Quelle: html, Projects@python-hardener:public/3d.html
# Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py

# Erzeugt eine CSS-Regel aus Selektor und Deklarationsliste (Pair-Liste).
sub css-rule(Str $selector, @decls --> Str) {
    my @lines = @decls.map: -> $d { '  ' ~ $d.key ~ ':' ~ $d.value ~ ';' };
    return $selector ~ '{' ~ "\n" ~ @lines.join("\n") ~ "\n}";
}

# Rueckt einen Block um $n Leerzeichen ein.
sub shift-in(Str $text, Int $n --> Str) {
    my $pad = ' ' x $n;
    return $text.lines.map({ $pad ~ $_ }).join("\n");
}

# Erzeugt einen At-Rule-Block (@media ...) mit eingerueckten Innenbloecken.
sub css-at(Str $head, @blocks --> Str) {
    my @inner = @blocks.map: -> $b { shift-in($b, 2) };
    return $head ~ '{' ~ "\n" ~ @inner.join("\n") ~ "\n}";
}

my @blocks;

# :root — Farbvariablen (hell)
@blocks.push: css-rule(':root', [
    '--bg'        => '#fbfaf7',
    '--panel'     => '#fff',
    '--line'      => '#e6e3dc',
    '--text'      => '#16191d',
    '--muted'     => '#5f6773',
    '--ac'        => '#b45309',
    '--buehne'    => '#0e1420',
    '--buehne-line' => '#1d2739',
    'color-scheme' => 'light',
]);

# :root — dunkles Farbschema
@blocks.push: css-at('@media (prefers-color-scheme: dark)', [
    css-rule(':root', [
        '--bg'        => '#0f1115',
        '--panel'     => '#171a21',
        '--line'      => '#262b36',
        '--text'      => '#f2f4f8',
        '--muted'     => '#9aa3b2',
        'color-scheme' => 'dark',
    ]),
]);

@blocks.push: css-rule('*', [
    'box-sizing' => 'border-box',
]);

@blocks.push: css-rule('body', [
    'margin' => '0',
    'background' => 'var(--bg)',
    'color' => 'var(--text)',
    'font' => '15px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif',
]);

@blocks.push: css-rule('.wrap', [
    'max-width' => '1240px',
    'margin' => '0 auto',
    'padding' => '34px 22px 60px',
]);

@blocks.push: css-rule('.technik', [
    'font-size' => '12px',
    'font-weight' => '700',
    'letter-spacing' => '.1em',
    'text-transform' => 'uppercase',
    'color' => 'var(--ac)',
    'margin' => '0 0 10px',
]);

@blocks.push: css-rule('h1', [
    'font-size' => 'clamp(30px,5vw,52px)',
    'line-height' => '1.05',
    'margin' => '0 0 14px',
    'letter-spacing' => '-.03em',
]);

@blocks.push: css-rule('.lede', [
    'font-size' => '16.5px',
    'color' => 'var(--muted)',
    'max-width' => '62ch',
    'margin' => '0 0 26px',
]);

@blocks.push: css-rule('.raster', [
    'display' => 'grid',
    'grid-template-columns' => 'minmax(0,1fr) 288px',
    'gap' => '18px',
    'align-items' => 'start',
]);

@blocks.push: css-at('@media (max-width:880px)', [
    css-rule('.raster', [
        'grid-template-columns' => '1fr',
    ]),
]);

@blocks.push: css-rule('.buehne', [
    'position' => 'relative',
    'background' => 'var(--buehne)',
    'border-radius' => '14px',
    'overflow' => 'hidden',
    'min-height' => '520px',
    'aspect-ratio' => '16/11',
]);

@blocks.push: css-rule('.buehne canvas', [
    'display' => 'block',
    'width' => '100%',
    'height' => '100%',
]);

@blocks.push: css-rule('.knoepfe', [
    'position' => 'absolute',
    'top' => '14px',
    'right' => '14px',
    'display' => 'flex',
    'gap' => '8px',
    'z-index' => '2',
]);

@blocks.push: css-rule('button', [
    'font' => 'inherit',
    'font-size' => '14px',
    'font-weight' => '650',
    'padding' => '9px 14px',
    'border-radius' => '9px',
    'border' => '1px solid var(--line)',
    'background' => 'var(--panel)',
    'color' => 'var(--text)',
    'cursor' => 'pointer',
]);

@blocks.push: css-rule('button:hover', [
    'border-color' => 'var(--ac)',
]);

@blocks.push: css-rule('button[aria-pressed="true"]', [
    'background' => 'var(--ac)',
    'border-color' => 'var(--ac)',
    'color' => '#fff',
]);

@blocks.push: css-rule('.karte', [
    'background' => 'var(--panel)',
    'border' => '1px solid var(--line)',
    'border-radius' => '14px',
    'padding' => '20px',
]);

@blocks.push: css-rule('.karte h2', [
    'font-size' => '11px',
    'font-weight' => '700',
    'letter-spacing' => '.09em',
    'text-transform' => 'uppercase',
    'color' => 'var(--muted)',
    'margin' => '0 0 12px',
]);

@blocks.push: css-rule('.karte h3', [
    'font-size' => '23px',
    'margin' => '0 0 4px',
    'letter-spacing' => '-.02em',
]);

@blocks.push: css-rule('.karte .sub', [
    'color' => 'var(--muted)',
    'margin' => '0 0 18px',
    'font-size' => '14.5px',
]);

@blocks.push: css-rule('.feld', [
    'border-top' => '1px solid var(--line)',
    'padding' => '12px 0 0',
    'margin' => '0 0 12px',
]);

@blocks.push: css-rule('.feld dt', [
    'font-size' => '11px',
    'font-weight' => '700',
    'letter-spacing' => '.08em',
    'text-transform' => 'uppercase',
    'color' => 'var(--muted)',
    'margin' => '0 0 3px',
]);

@blocks.push: css-rule('.feld dd', [
    'margin' => '0',
    'font-weight' => '650',
]);

@blocks.push: css-rule('.blaettern', [
    'display' => 'flex',
    'gap' => '8px',
    'margin-top' => '16px',
]);

@blocks.push: css-rule('.blaettern button', [
    'flex' => '1',
    'text-align' => 'center',
    'line-height' => '1.25',
    'padding' => '11px 8px',
]);

@blocks.push: css-rule('.legende', [
    'display' => 'flex',
    'gap' => '22px',
    'flex-wrap' => 'wrap',
    'margin' => '16px 0 0',
    'font-size' => '13.5px',
    'color' => 'var(--muted)',
]);

@blocks.push: css-rule('.legende span', [
    'display' => 'inline-flex',
    'align-items' => 'center',
    'gap' => '9px',
]);

@blocks.push: css-rule('.strich', [
    'width' => '30px',
    'height' => '0',
    'border-top-width' => '3px',
    'border-top-style' => 'solid',
    'display' => 'inline-block',
]);

@blocks.push: css-rule('.fuss', [
    'margin' => '14px 0 0',
    'font-size' => '13px',
    'color' => 'var(--muted)',
    'max-width' => '80ch',
]);

@blocks.push: css-rule('.fehler', [
    'padding' => '40px',
    'text-align' => 'center',
    'color' => 'var(--muted)',
]);

@blocks.push: css-rule('a', [
    'color' => 'var(--ac)',
]);

# Kopfkommentar mit Herkunftsnachweis
my $kopf = q{/* abstraction-provenance: {"artifact_sha256": "39cdf1facfd3e19cbdc0a91042ca5c2d9248515a0591722e7c3e16b8d47a2712", "source_sha256": "053a4a25365c46b29ec10a81cfe903f6e9ea862724535da32839a93d5c3823f8", "target_language": "css"} */}
    ~ "\n" ~ '/* 3d.html — portiert nach css */'
    ~ "\n" ~ '/* Quelle: html, Projects@python-hardener:public/3d.html */'
    ~ "\n" ~ '/* Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py */';

my $css = $kopf ~ "\n\n" ~ @blocks.join("\n\n") ~ "\n";

my $ziel = @*ARGS[0] // '3d_053a4a.css';
spurt $ziel, $css;

say "geschrieben: $ziel (" ~ $css.chars ~ " Zeichen)";
