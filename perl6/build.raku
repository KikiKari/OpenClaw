#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "d0ebc705c887dece5c8ce4307ba8e831fe1a7fa08d324f673a4542a80c5a9025", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "perl6"}
# build.mjs — portiert nach perl6
# Quelle: javascript, OpenClaw@gateway1:.web/build.mjs
# Erzeugt: 2026-12-01 durch ABSTRACTIONS_MANAGER.py

use v6;

# Read the README file
my $readme = slurp('README.md', :enc<utf8>);

# Escape function for HTML entities
sub escape(Str $text) {
    return $text
        .subst('&', '&amp;', :g)
        .subst('<', '&lt;', :g)
        .subst('>', '&gt;', :g)
        .subst('"', '&quot;', :g)
        .subst("'", '&#39;', :g);
}

# Generate the HTML content
my $html = q:to/END_HTML/;
<!doctype html>
<html lang="de">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>OpenClaw · Gateway 1</title>
  <style>
    body{font:16px/1.6 system-ui,sans-serif;background:#0b1422;color:#e9eef7;margin:0}
    main{max-width:1000px;margin:auto;padding:2rem}
    nav{display:flex;gap:1rem;flex-wrap:wrap}
    a{color:#8ee6da}
    pre{white-space:pre-wrap;overflow-wrap:anywhere;font:inherit;background:#142238;border:1px solid #304158;border-radius:8px;padding:1.5rem}
  </style>
</head>
<body><main>
  <h1>OpenClaw · Gateway 1</h1>
  <nav aria-label="Branches">
    <a href="https://github.com/KikiKari/OpenClaw/tree/main">main</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1">gateway1</a>
    <a href="https://github.com/KikiKari/OpenClaw/tree/gateway1-abstractions">gateway1-abstractions</a>
  </nav>
  <h2>README</h2><pre>{escape($readme)}</pre>
</main></body></html>
END_HTML

# Create dist directory and write the HTML file
mkdir('dist', :!p) unless 'dist'.IO ~~ :d;
spurt('dist/index.html', $html, :enc<utf8>);
