#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "ed2db3ac4a2ce48eb0418a765760b9cdf5e53808656b0cf545e1a74b0912cb92", "source_sha256": "63aefcaed5736baa675c1711ca9e943a6a6ab62c564c553403bbd1cca8a84a8a", "target_language": "perl6"}
# eval-review.css — portiert nach perl6
# Quelle: css, Projects@abstractions:css/eval-review.css
# Erzeugt: 2026-12-29 durch ABSTRACTIONS_MANAGER.py

sub add-comment(Str $text) {
    @*RULES.push({ comment => $text });
}

sub add-rule(Str $selector, *@declarations) {
    @*RULES.push({
        selector     => $selector,
        declarations => @declarations.Array,
    });
}

my @*RULES;

add-comment(q[abstraction-provenance: {"artifact_sha256": "d20cc8b68fe5b1b7d37694b7d7255c60a870b7de1e05b672f4f91c9dec72f7a1", "source_sha256": "32c553ff84db01353f38346d4062c20eca53266e73641dd91fab7299527d9d37", "target_language": "css"}]);
add-comment(q[eval-review.html — portiert nach css]);
add-comment(q[Quelle: html, Projects@python-hardener:python-hardener/eval-review.html]);
add-comment(q[Erzeugt: 2026-11-26 durch ABSTRACTIONS_MANAGER.py]);

add-rule(':root',
    q[--bg: #faf9f5;],
    q[--surface: #ffffff;],
    q[--border: #e8e6dc;],
    q[--text: #141413;],
    q[--text-muted: #b0aea5;],
    q[--accent: #d97757;],
    q[--accent-hover: #c4613f;],
    q[--green: #788c5d;],
    q[--green-bg: #eef2e8;],
    q[--red: #c44;],
    q[--red-bg: #fceaea;],
    q[--header-bg: #141413;],
    q[--header-text: #faf9f5;],
    q[--radius: 6px;],
);

add-rule('*',
    q[box-sizing: border-box;],
    q[margin: 0;],
    q[padding: 0;],
);

add-rule('body',
    q[font-family: 'Lora', Georgia, serif;],
    q[background: var(--bg);],
    q[color: var(--text);],
    q[height: 100vh;],
    q[display: flex;],
    q[flex-direction: column;],
);

add-comment(q[---- Header ----]);
add-rule('.header',
    q[background: var(--header-bg);],
    q[color: var(--header-text);],
    q[padding: 1rem 2rem;],
    q[display: flex;],
    q[justify-content: space-between;],
    q[align-items: center;],
    q[flex-shrink: 0;],
);
add-rule('.header h1',
    q[font-family: 'Poppins', sans-serif;],
    q[font-size: 1.25rem;],
    q[font-weight: 600;],
);
add-rule('.header .instructions',
    q[font-size: 0.8rem;],
    q[opacity: 0.7;],
    q[margin-top: 0.25rem;],
);
add-rule('.header .progress',
    q[font-size: 0.875rem;],
    q[opacity: 0.8;],
    q[text-align: right;],
);

add-comment(q[---- Main content ----]);
add-rule('.main',
    q[flex: 1;],
    q[overflow-y: auto;],
    q[padding: 1.5rem 2rem;],
    q[display: flex;],
    q[flex-direction: column;],
    q[gap: 1.25rem;],
);

add-comment(q[---- Sections ----]);
add-rule('.section',
    q[background: var(--surface);],
    q[border: 1px solid var(--border);],
    q[border-radius: var(--radius);],
    q[flex-shrink: 0;],
);
add-rule('.section-header',
    q[font-family: 'Poppins', sans-serif;],
    q[padding: 0.75rem 1rem;],
    q[font-size: 0.75rem;],
    q[font-weight: 500;],
    q[text-transform: uppercase;],
    q[letter-spacing: 0.05em;],
    q[color: var(--text-muted);],
    q[border-bottom: 1px solid var(--border);],
    q[background: var(--bg);],
);
add-rule('.section-body',
    q[padding: 1rem;],
);

add-comment(q[---- Config badge ----]);
add-rule('.config-badge',
    q[display: inline-block;],
    q[padding: 0.2rem 0.625rem;],
    q[border-radius: 9999px;],
    q[font-family: 'Poppins', sans-serif;],
    q[font-size: 0.6875rem;],
    q[font-weight: 600;],
    q[text-transform: uppercase;],
    q[letter-spacing: 0.03em;],
    q[margin-left: 0.75rem;],
    q[vertical-align: middle;],
);
add-rule('.config-badge.config-primary',
    q[background: rgba(33, 150, 243, 0.12);],
    q[color: #1976d2;],
);
add-rule('.config-badge.config-baseline',
    q[background: rgba(255, 193, 7, 0.15);],
    q[color: #f57f17;],
);

add-comment(q[---- Prompt ----]);
add-rule('.prompt-text',
    q[white-space: pre-wrap;],
    q[font-size: 0.9375rem;],
    q[line-height: 1.6;],
);

add-comment(q[---- Outputs ----]);
add-rule('.output-file',
    q[border: 1px solid var(--border);],
    q[border-radius: var(--radius);],
    q[overflow: hidden;],
);
add-rule('.output-file + .output-file',
    q[margin-top: 1rem;],
);
add-rule('.output-file-header',
    q[padding: 0.5rem 0.75rem;],
    q[font-size: 0.8rem;],
    q[font-weight: 600;],
    q[color: var(--text-muted);],
    q[background: var(--bg);],
    q[border-bottom: 1px solid var(--border);],
    q[font-family: 'SF Mono', SFMono-Regular, Consolas, 'Liberation Mono', Menlo, monospace;],
    q[display: flex;],
    q[justify-content: space-between;],
    q[align-items: center;],
);
add-rule('.output-file-header .dl-btn',
    q[font-size: 0.7rem;],
    q[color: var(--accent);],
    q[text-decoration: none;],
    q[cursor: pointer;],
    q[font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;],
    q[font-weight: 500;],
    q[opacity: 0.8;],
);
add-rule('.output-file-header .dl-btn:hover',
    q[opacity: 1;],
    q[text-decoration: underline;],
);
add-rule('.output-file-content',
    q[padding: 0.75rem;],
    q[overflow-x: auto;],
);
add-rule('.output-file-content pre',
    q[font-size: 0.8125rem;],
    q[line-height: 1.5;],
    q[white-space: pre-wrap;],
    q[word-break: break-word;],
    q[font-family: 'SF Mono', SFMono-Regular, Consolas, 'Liberation Mono', Menlo, monospace;],
);
add-rule('.output-file-content img',
    q[max-width: 100%;],
    q[height: auto;],
    q[border-radius: 4px;],
);
add-rule('.output-file-content iframe',
    q[width: 100%;],
    q[height: 600px;],
    q[border: none;],
);
add-rule('.output-file-content table',
    q[border-collapse: collapse;],
    q[font-size: 0.8125rem;],
    q[width: 100%;],
);
add-rule('.output-file-content table td, .output-file-content table th',
    q[border: 1px solid var(--border);],
    q[padding: 0.375rem 0.5rem;],
    q[text-align: left;],
);
add-rule('.output-file-content table th',
    q[background: var(--bg);],
    q[font-weight: 600;],
);
add-rule('.output-file-content .download-link',
    q[display: inline-flex;],
    q[align-items: center;],
    q[gap: 0.5rem;],
    q[padding: 0.5rem 1rem;],
    q[background: var(--bg);],
    q[border: 1px solid var(--border);],
    q[border-radius: 4px;],
    q[color: var(--accent);],
    q[text-decoration: none;],
    q[font-size: 0.875rem;],
    q[cursor: pointer;],
);
add-rule('.output-file-content .download-link:hover',
    q[background: var(--border);],
);
add-rule('.empty-state',
    q[color: var(--text-muted);],
    q[font-style: italic;],
    q[padding: 2rem;],
    q[text-align: center;],
);

add-comment(q[---- Feedback ----]);
add-rule('.prev-feedback',
    q[background: var(--bg);],
    q[border: 1px solid var(--border);],
    q[border-radius: 4px;],
    q[padding: 0.625rem 0.75rem;],
    q[margin-top: 0.75rem;],
    q[font-size: 0.8125rem;],
    q[color: var(--text-muted);],
    q[line-height: 1.5;],
);
add-rule('.prev-feedback-label',
    q[font-size: 0.7rem;],
    q[font-weight: 600;],
    q[text-transform: uppercase;],
    q[letter-spacing: 0.04em;],
    q[margin-bottom: 0.25rem;],
    q[color: var(--text-muted);],
);
add-rule('.feedback-textarea',
    q[width: 100%;],
    q[min-height: 100px;],
    q[padding: 0.75rem;],
    q[border: 1px solid var(--border);],
    q[border-radius: 4px;],
    q[font-family: inherit;],
    q[font-size: 0.9375rem;],
    q[line-height: 1.5;],
    q[resize: vertical;],
    q[color: var(--text);],
);
add-rule('.feedback-textarea:focus',
    q[outline: none;],
    q[border-color: var(--accent);],
    q[box-shadow: 0 0 0 3px rgba(37, 99, 235, 0.1);],
);
add-rule('.feedback-status',
    q[font-size: 0.75rem;],
    q[color: var(--text-muted);],
    q[margin-top: 0.5rem;],
    q[min-height: 1.1em;],
);

add-comment(q[---- Grades (collapsible) ----]);
add-rule('.grades-toggle',
    q[display: flex;],
    q[align-items: center;],
    q[cursor: pointer;],
    q[user-select: none;],
);
add-rule('.grades-toggle:hover',
    q[color: var(--accent);],
);
add-rule('.grades-toggle .arrow',
    q[margin-right: 0.5rem;],
    q[transition: transform 0.15s;],
    q[font-size: 0.75rem;],
);
add-rule('.grades-toggle .arrow.open',
    q[transform: rotate(90deg);],
);
add-rule('.grades-content',
    q[display: none;],
    q[margin-top: 0.75rem;],
);
add-rule('.grades-content.open',
    q[display: block;],
);
add-rule('.grades-summary',
    q[font-size: 0.875rem;],
    q[margin-bottom: 0.75rem;],
    q[display: flex;],
    q[align-items: center;],
    q[gap: 0.5rem;],
);
add-rule('.grade-badge',
    q[display: inline-block;],
    q[padding: 0.125rem 0.5rem;],
    q[border-radius: 9999px;],
    q[font-size: 0.75rem;],
    q[font-weight: 600;],
);
add-rule('.grade-pass',
    q[background: var(--green-bg);],
    q[color: var(--green);],
);
add-rule('.grade-fail',
    q[background: var(--red-bg);],
    q[color: var(--red);],
);
add-rule('.assertion-list',
    q[list-style: none;],
);
add-rule('.assertion-item',
    q[padding: 0.625rem 0;],
    q[border-bottom: 1px solid var(--border);],
    q[font-size: 0.8125rem;],
);
add-rule('.assertion-item:last-child',
    q[border-bottom: none;],
);
add-rule('.assertion-status',
    q[font-weight: 600;],
    q[margin-right: 0.5rem;],
);
add-rule('.assertion-status.pass',
    q[color: var(--green);],
);
add-rule('.assertion-status.fail',
    q[color: var(--red);],
);
add-rule('.assertion-evidence',
    q[color: var(--text-muted);],
    q[font-size: 0.75rem;],
    q[margin-top: 0.25rem;],
    q[padding-left: 1.5rem;],
);

add-comment(q[---- View tabs ----]);
add-rule('.view-tabs',
    q[display: flex;],
    q[gap: 0;],
    q[padding: 0 2rem;],
    q[background: var(--bg);],
    q[border-bottom: 1px solid var(--border);],
    q[flex-shrink: 0;],
);
add-rule('.view-tab',
    q[font-family: 'Poppins', sans-serif;],
    q[padding: 0.625rem 1.25rem;],
    q[font-size: 0.8125rem;],
    q[font-weight: 500;],
    q[cursor: pointer;],
    q[border: none;],
    q[background: none;],
    q[color: var(--text-muted);],
    q[border-bottom: 2px solid transparent;],
    q[transition: all 0.15s;],
);
add-rule('.view-tab:hover',
    q[color: var(--text);],
);
add-rule('.view-tab.active',
    q[color: var(--accent);],
    q[border-bottom-color: var(--accent);],
);
add-rule('.view-panel',
    q[display: none;],
);
add-rule('.view-panel.active',
    q[display: flex;],
    q[flex-direction: column;],
    q[flex: 1;],
    q[overflow: hidden;],
);

add-comment(q[---- Benchmark view ----]);
add-rule('.benchmark-view',
    q[padding: 1.5rem 2rem;],
    q[overflow-y: auto;],
    q[flex: 1;],
);
add-rule('.benchmark-table',
    q[border-collapse: collapse;],
    q[background: var(--surface);],
    q[border: 1px solid var(--border);],
    q[border-radius: var(--radius);],
    q[font-size: 0.8125rem;],
    q[width: 100%;],
    q[margin-bottom: 1.5rem;],
);
add-rule('.benchmark-table th, .benchmark-table td',
    q[padding: 0.625rem 0.75rem;],
    q[text-align: left;],
    q[border: 1px solid var(--border);],
);
add-rule('.benchmark-table th',
    q[font-family: 'Poppins', sans-serif;],
    q[background: var(--header-bg);],
    q[color: var(--header-text);],
    q[font-weight: 500;],
    q[font-size: 0.75rem;],
    q[text-transform: uppercase;],
    q[letter-spacing: 0.04em;],
);
add-rule('.benchmark-table tr:hover',
    q[background: var(--bg);],
);
add-rule('.benchmark-table tr.benchmark-row-with',
    q[background: rgba(33, 150, 243, 0.06);],
);
add-rule('.benchmark-table tr.benchmark-row-without',
    q[background: rgba(255, 193, 7, 0.06);],
);
add-rule('.benchmark-table tr.benchmark-row-with:hover',
    q[background: rgba(33, 150, 243, 0.12);],
);
add-rule('.benchmark-table tr.benchmark-row-without:hover',
    q[background: rgba(255, 193, 7, 0.12);],
);
add-rule('.benchmark-table tr.benchmark-row-avg',
    q[font-weight: 600;],
    q[border-top: 2px solid var(--border);],
);
add-rule('.benchmark-table tr.benchmark-row-avg.benchmark-row-with',
    q[background: rgba(33, 150, 243, 0.12);],
);
add-rule('.benchmark-table tr.benchmark-row-avg.benchmark-row-without',
    q[background: rgba(255, 193, 7, 0.12);],
);
add-rule('.benchmark-delta-positive',
    q[color: var(--green);],
    q[font-weight: 600;],
);
add-rule('.benchmark-delta-negative',
    q[color: var(--red);],
    q[font-weight: 600;],
);
add-rule('.benchmark-notes',
    q[background: var(--surface);],
    q[border: 1px solid var(--border);],
    q[border-radius: var(--radius);],
    q[padding: 1rem;],
);
add-rule('.benchmark-notes h3',
    q[font-family: 'Poppins', sans-serif;],
    q[font-size: 0.875rem;],
    q[margin-bottom: 0.75rem;],
);
add-rule('.benchmark-notes ul',
    q[list-style: disc;],
    q[padding-left: 1.25rem;],
);
add-rule('.benchmark-notes li',
    q[font-size: 0.8125rem;],
    q[line-height: 1.6;],
    q[margin-bottom: 0.375rem;],
);
add-rule('.benchmark-empty',
    q[color: var(--text-muted);],
    q[font-style: italic;],
    q[text-align: center;],
    q[padding: 3rem;],
);

add-comment(q[---- Navigation ----]);
add-rule('.nav',
    q[display: flex;],
    q[justify-content: space-between;],
    q[align-items: center;],
    q[padding: 1rem 2rem;],
    q[border-top: 1px solid var(--border);],
    q[background: var(--surface);],
    q[flex-shrink: 0;],
);
add-rule('.nav-btn',
    q[font-family: 'Poppins', sans-serif;],
    q[padding: 0.5rem 1.25rem;],
    q[border: 1px solid var(--border);],
    q[border-radius: var(--radius);],
    q[background: var(--surface);],
    q[cursor: pointer;],
    q[font-size: 0.875rem;],
    q[font-weight: 500;],
    q[color: var(--text);],
    q[transition: all 0.15s;],
);
add-rule('.nav-btn:hover:not(:disabled)',
    q[background: var(--bg);],
    q[border-color: var(--text-muted);],
);
add-rule('.nav-btn:disabled',
    q[opacity: 0.4;],
    q[cursor: not-allowed;],
);
add-rule('.done-btn',
    q[font-family: 'Poppins', sans-serif;],
    q[padding: 0.5rem 1.5rem;],
    q[border: 1px solid var(--border);],
    q[border-radius: var(--radius);],
    q[background: var(--surface);],
    q[color: var(--text);],
    q[cursor: pointer;],
    q[font-size: 0.875rem;],
    q[font-weight: 500;],
    q[transition: all 0.15s;],
);
add-rule('.done-btn:hover',
    q[background: var(--bg);],
    q[border-color: var(--text-muted);],
);
add-rule('.done-btn.ready',
    q[border: none;],
    q[background: var(--accent);],
    q[color: white;],
    q[font-weight: 600;],
);
add-rule('.done-btn.ready:hover',
    q[background: var(--accent-hover);],
);

add-comment(q[---- Done overlay ----]);
add-rule('.done-overlay',
    q[display: none;],
    q[position: fixed;],
    q[inset: 0;],
    q[background: rgba(0, 0, 0, 0.5);],
    q[z-index: 100;],
    q[justify-content: center;],
    q[align-items: center;],
);
add-rule('.done-overlay.visible',
    q[display: flex;],
);
add-rule('.done-card',
    q[background: var(--surface);],
    q[border-radius: 12px;],
    q[padding: 2rem 3rem;],
    q[text-align: center;],
    q[box-shadow: 0 20px 60px rgba(0, 0, 0, 0.3);],
    q[max-width: 500px;],
);
add-rule('.done-card h2',
    q[font-size: 1.5rem;],
    q[margin-bottom: 0.5rem;],
);
add-rule('.done-card p',
    q[color: var(--text-muted);],
    q[margin-bottom: 1.5rem;],
    q[line-height: 1.5;],
);
add-rule('.done-card .btn-row',
    q[display: flex;],
    q[gap: 0.5rem;],
    q[justify-content: center;],
);
add-rule('.done-card button',
    q[padding: 0.5rem 1.25rem;],
    q[border: 1px solid var(--border);],
    q[border-radius: var(--radius);],
    q[background: var(--surface);],
    q[cursor: pointer;],
    q[font-size: 0.875rem;],
);
add-rule('.done-card button:hover',
    q[background: var(--bg);],
);

add-comment(q[---- Toast ----]);
add-rule('.toast',
    q[position: fixed;],
    q[bottom: 5rem;],
    q[left: 50%;],
    q[transform: translateX(-50%);],
    q[background: var(--header-bg);],
    q[color: var(--header-text);],
    q[padding: 0.625rem 1.25rem;],
    q[border-radius: var(--radius);],
    q[font-size: 0.875rem;],
    q[opacity: 0;],
    q[transition: opacity 0.3s;],
    q[pointer-events: none;],
    q[z-index: 200;],
);
add-rule('.toast.visible',
    q[opacity: 1;],
);

@*ARGS.elems == 1 or die "Usage: eval-review.raku OUTPUT.css\n";

my @output;
for @*RULES -> %entry {
    if %entry<comment>:exists {
        @output.push('');
        @output.push('/* ' ~ %entry<comment> ~ ' */');
        @output.push('');
    }
    else {
        @output.push(%entry<selector> ~ ' {');
        for %entry<declarations>.list -> $declaration {
            @output.push('  ' ~ $declaration);
        }
        @output.push('}');
        @output.push('');
    }
}

@output.pop while @output && @output[*-1] eq '';
@*ARGS[0].IO.spurt(@output.join("\n") ~ "\n");
