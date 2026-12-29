#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "1d70e2cb46e496d158783fd1d2dd8766f91d9c2cdc69e05398c373758623f0da", "source_sha256": "b88df9f02f19546f5017a166224fb0f62931a65cd0239064afc9de2e7c454027", "target_language": "perl6"}
# globals.css — portiert nach perl6
# Quelle: css, Onboarding@main:app/globals.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

sub statement(Str:D $text) {
    %(type => 'statement', text => $text)
}

sub rule(Str:D $selector, *@declarations) {
    %(
        type     => 'rule',
        selector => $selector,
        decls    => @declarations.Array
    )
}

sub block(Str:D $header, *@children) {
    %(
        type     => 'block',
        header   => $header,
        children => @children.Array
    )
}

sub emit-node($node, Int:D $level = 0 --> Str:D) {
    my $pad = '  ' x $level;

    if $node<type> eq 'statement' {
        return $pad ~ $node<text>;
    }

    if $node<type> eq 'rule' {
        my @lines = $pad ~ $node<selector> ~ ' {';
        for $node<decls>.list -> $declaration {
            @lines.push(
                $pad ~ '  ' ~ $declaration.key ~ ': ' ~ $declaration.value ~ ';'
            );
        }
        @lines.push($pad ~ '}');
        return @lines.join("\n");
    }

    if $node<type> eq 'block' {
        my @lines = $pad ~ $node<header> ~ ' {';
        for $node<children>.list -> $child {
            @lines.push(emit-node($child, $level + 1));
        }
        @lines.push($pad ~ '}');
        return @lines.join("\n");
    }

    die "Unbekannter CSS-Knotentyp: {$node<type>}";
}

my @document = (
    statement('@import "tailwindcss";'),

    rule(':root',
        '--bg'             => '#faf8f4',
        '--surface'        => '#ffffff',
        '--surface-2'      => '#f1eee7',
        '--ink'            => '#1b1a17',
        '--ink-2'           => '#3c3a34',
        '--muted'          => '#6e6a61',
        '--line'           => '#e5e1d8',
        '--line-strong'    => '#d4cfc3',
        '--accent'         => '#a8542f',
        '--accent-press'   => '#8e4526',
        '--accent-tint'    => '#f1e5dd',
        '--on-accent'      => '#ffffff',
        '--accent-2'       => '#2e7d7b',
        '--accent-2-press' => '#225e5b',
        '--accent-3'       => '#c77d2e',
        '--footer-bg'      => '#191815',
        '--footer-fg'      => '#efeae0',
        '--footer-muted'   => '#9a958a',
        '--success'        => '#2e7d5b',
        '--danger'         => '#9e3f32',
        '--font-display'   => '"Iowan Old Style", "Palatino Linotype", Georgia, "Times New Roman", serif',
        '--font-sans'      => '"Segoe UI", Inter, system-ui, -apple-system, sans-serif',
        '--font-mono'      => '"Cascadia Code", "SFMono-Regular", Consolas, ui-monospace, monospace',
        '--space-1'        => '0.25rem',
        '--space-2'        => '0.5rem',
        '--space-3'        => '0.75rem',
        '--space-4'        => '1rem',
        '--space-5'        => '1.25rem',
        '--space-6'        => '1.5rem',
        '--space-8'        => '2rem',
        '--space-10'       => '2.5rem',
        '--space-12'       => '3rem',
        '--space-16'       => '4rem',
        '--space-20'       => '5rem',
        '--space-24'       => '6rem',
        '--space-30'       => '7.5rem',
        '--radius-sm'      => '0.375rem',
        '--radius-md'      => '0.625rem',
        '--radius-lg'      => '1.125rem',
        '--radius-pill'    => '999px',
        '--shadow-sm'      => '0 1px 2px rgb(27 26 23 / 6%)',
        '--shadow-md'      => '0 10px 30px -16px rgb(27 26 23 / 22%)',
        '--shadow-lg'      => '0 34px 70px -34px rgb(27 26 23 / 32%)',
        '--container'      => '75rem',
        '--motion-fast'    => '180ms',
        '--motion-base'    => '350ms',
        '--motion-slow'    => '800ms',
        '--ease-out'       => 'cubic-bezier(0.22, 0.61, 0.36, 1)'
    ),

    block('@theme inline',
        rule(':root',
            '--color-bg'          => 'var(--bg)',
            '--color-surface'     => 'var(--surface)',
            '--color-surface-2'   => 'var(--surface-2)',
            '--color-ink'         => 'var(--ink)',
            '--color-ink-2'       => 'var(--ink-2)',
            '--color-muted'       => 'var(--muted)',
            '--color-line'        => 'var(--line)',
            '--color-line-strong' => 'var(--line-strong)',
            '--color-accent'      => 'var(--accent)',
            '--color-accent-2'    => 'var(--accent-2)',
            '--color-accent-3'    => 'var(--accent-3)',
            '--font-display'      => 'var(--font-display)',
            '--font-sans'         => 'var(--font-sans)',
            '--font-mono'         => 'var(--font-mono)'
        )
    ),

    rule('*', 'box-sizing' => 'border-box'),
    rule('html', 'scroll-behavior' => 'smooth'),
    rule('body',
        'margin'                 => '0',
        'background'             => 'var(--bg)',
        'color'                  => 'var(--ink)',
        'font-family'            => 'var(--font-sans)',
        'line-height'            => '1.5',
        '-webkit-font-smoothing' => 'antialiased'
    ),
    rule('a', 'color' => 'inherit'),
    rule('button, input, textarea', 'font' => 'inherit'),
    rule('::selection',
        'background' => 'var(--accent-tint)',
        'color'      => 'var(--ink)'
    ),

    rule('.display',
        'font-family'    => 'var(--font-display)',
        'font-weight'    => '400',
        'letter-spacing' => '-0.022em'
    ),
    rule('.eyebrow',
        'font-family'    => 'var(--font-mono)',
        'font-size'      => '0.75rem',
        'letter-spacing' => '0.16em',
        'text-transform' => 'uppercase'
    ),
    rule('.focus-ring:focus-visible',
        'outline'        => '2px solid var(--accent)',
        'outline-offset' => '4px'
    ),
    rule('.content-auto',
        'content-visibility'       => 'auto',
        'contain-intrinsic-size'   => '1px 800px'
    ),

    block('@media (prefers-reduced-motion: reduce)',
        rule('html', 'scroll-behavior' => 'auto'),
        rule('*, *::before, *::after',
            'animation-duration'        => '0.01ms !important',
            'animation-iteration-count' => '1 !important',
            'scroll-behavior'           => 'auto !important',
            'transition-duration'       => '0.01ms !important'
        )
    ),

    statement('/* Header ausblenden solange PondExperience aktiv ist (data-hero-immersive) */'),
    rule(
        'body[data-hero-immersive="true"] > header, body[data-hero-immersive="true"] header[data-site-header]',
        'opacity'        => '0',
        'pointer-events' => 'none',
        'transition'     => 'opacity 0.4s ease-out'
    ),

    statement('/* Wassertropfen die frontal am Screen herunterlaufen (Splash-Overlay) */'),
    block('@keyframes dropfall',
        rule('0%',
            'transform' => 'translateY(0)',
            'opacity'   => '0'
        ),
        rule('10%', 'opacity' => '0.9'),
        rule('90%', 'opacity' => '0.7'),
        rule('100%',
            'transform' => 'translateY(110vh)',
            'opacity'   => '0'
        )
    )
);

die @*ARGS.elems == 1
    or die "Verwendung: raku globals.raku <Ausgabedatei>\n";

my $css = @document.map({ emit-node($_) }).join("\n\n") ~ "\n";
spurt @*ARGS[0], $css;
