#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "1cfbf98d35d8227b2bbce739d0f79728a1d0cae9ee39cad9dafe0bc6f3886c65", "source_sha256": "2740e97cee85e0083e80c70f1e4156341b17fda711b7f6f6ed7d93c5e6c2beab", "target_language": "perl6"}
# template.html — portiert nach perl6
# Quelle: html, workspace@local:skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# auch in: openclaw-css@local:workspace/skills/github-clones/openclaw/src/auto-reply/reply/export-html/template.html
# Erzeugt: 2026-12-30 durch ABSTRACTIONS_MANAGER.py

sub element(Str:D $tag, Hash:D $attrs, *@children --> Hash) {
    %(kind => 'element', tag => $tag, attrs => $attrs, children => @children.Array)
}

sub text(Str:D $value --> Hash) {
    %(kind => 'text', value => $value)
}

sub raw(Str:D $value --> Hash) {
    %(kind => 'raw', value => $value)
}

sub comment(Str:D $value --> Hash) {
    %(kind => 'comment', value => $value)
}

sub escape-html(Str:D $value --> Str) {
    $value.subst('&', '&amp;', :g)
          .subst('<', '&lt;', :g)
          .subst('>', '&gt;', :g)
}

sub escape-attribute(Str:D $value --> Str) {
    escape-html($value).subst('"', '&quot;', :g)
}

sub render($node --> Str) {
    given $node<kind> {
        when 'text' {
            escape-html($node<value>)
        }
        when 'raw' {
            $node<value>
        }
        when 'comment' {
            '<!--' ~ $node<value> ~ '-->'
        }
        when 'element' {
            my $tag = $node<tag>;
            my $attributes = $node<attrs>.pairs.map({
                ' ' ~ .key ~ '="' ~ escape-attribute(.value.Str) ~ '"'
            }).join;
            my $opening = '<' ~ $tag ~ $attributes;

            if $tag eq 'meta' || $tag eq 'input' || $tag eq 'img' {
                $opening ~ ' />'
            } else {
                $opening ~ '>' ~ $node<children>.map({ render($_) }).join ~ '</' ~ $tag ~ '>'
            }
        }
        default {
            die "Unknown document node type";
        }
    }
}

die "Usage: template.raku OUTPUT_FILE\n" unless @*ARGS.elems == 1;

my $document = element('html', { lang => 'en' },
    element('head', {},
        element('meta', { charset => 'UTF-8' }),
        element('meta', { name => 'viewport', content => 'width=device-width, initial-scale=1.0' }),
        element('title', {}, text('Session Export')),
        element('style', {}, raw('{{CSS}}'))
    ),
    element('body', {},
        element('button', { id => 'hamburger', title => 'Open sidebar' },
            element('svg', {
                width => '14',
                height => '14',
                viewBox => '0 0 24 24',
                fill => 'currentColor',
                stroke => 'none'
            },
                element('circle', { cx => '6', cy => '6', r => '2.5' }),
                element('circle', { cx => '6', cy => '18', r => '2.5' }),
                element('circle', { cx => '18', cy => '12', r => '2.5' }),
                element('rect', { x => '5', y => '6', width => '2', height => '12' }),
                element('path', { d => 'M6 12h10c1 0 2 0 2-2V8' })
            )
        ),
        element('div', { id => 'sidebar-overlay' }),
        element('div', { id => 'app' },
            element('aside', { id => 'sidebar' },
                element('div', { class => 'sidebar-header' },
                    element('div', { class => 'sidebar-controls' },
                        element('input', {
                            type => 'text',
                            class => 'sidebar-search',
                            id => 'tree-search',
                            placeholder => 'Search...'
                        })
                    ),
                    element('div', { class => 'sidebar-filters' },
                        element('button', {
                            class => 'filter-btn active',
                            'data-filter' => 'default',
                            title => 'Hide settings entries'
                        }, text('Default')),
                        element('button', {
                            class => 'filter-btn',
                            'data-filter' => 'no-tools',
                            title => 'Default minus tool results'
                        }, text('No-tools')),
                        element('button', {
                            class => 'filter-btn',
                            'data-filter' => 'user-only',
                            title => 'Only user messages'
                        }, text('User')),
                        element('button', {
                            class => 'filter-btn',
                            'data-filter' => 'labeled-only',
                            title => 'Only labeled entries'
                        }, text('Labeled')),
                        element('button', {
                            class => 'filter-btn',
                            'data-filter' => 'all',
                            title => 'Show everything'
                        }, text('All')),
                        element('button', {
                            class => 'sidebar-close',
                            id => 'sidebar-close',
                            title => 'Close'
                        }, text('✕'))
                    )
                ),
                element('div', { class => 'tree-container', id => 'tree-container' }),
                element('div', { class => 'tree-status', id => 'tree-status' })
            ),
            element('main', { id => 'content' },
                element('div', { id => 'header-container' }),
                element('div', { id => 'messages' })
            ),
            element('div', { id => 'image-modal', class => 'image-modal' },
                element('img', { id => 'modal-image', src => '', alt => '' })
            )
        ),
        element('script', { id => 'session-data', type => 'application/json' },
            raw('{{SESSION_DATA}}')
        ),
        comment(' Vendored libraries '),
        element('script', {},
            raw('{ { MARKED_JS; } }')
        ),
        comment(' highlight.js '),
        element('script', {},
            raw('{ { HIGHLIGHT_JS; } }')
        ),
        comment(' Main application code '),
        element('script', {},
            raw('{ { JS; } }')
        )
    )
);

spurt @*ARGS[0], '<!doctype html>' ~ render($document);
