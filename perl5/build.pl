#!/usr/bin/env perl
# abstraction-provenance: {"artifact_sha256": "6cd32c911ecac80b61515e1e0bd69efd335007bab2d1e9ae14260b1a98a48ff6", "source_sha256": "b57d840ae8f4e93873b629fba6fcf02bb0383bc628d421377cbb58e477d44a7e", "target_language": "perl5"}
# build.mjs — portiert nach perl5
# Quelle: javascript, Manager: build.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use strict;
use warnings;
use File::Path qw(make_path);
use File::Slurp;

# Lese die README.md Datei
my $readme = read_file('README.md');

# Funktion zum Escapen von HTML-Zeichen
sub escape {
    my $text = shift;
    $text =~ s/&/&amp;/g;
    $text =~ s/</&lt;/g;
    $text =~ s/>/&gt;/g;
    $text =~ s/"/&quot;/g;
    $text =~ s/'/&#39;/g;
    return $text;
}

# Erstelle den HTML-Inhalt
my $escaped_readme = escape($readme);

my $html = qq{<!doctype html>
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
  <h2>README</h2><pre>$escaped_readme</pre>
</main></body></html>};

# Erstelle das 'dist' Verzeichnis rekursiv
make_path('dist') or die "Fehler beim Erstellen des Verzeichnisses 'dist': $!";

# Schreibe die HTML-Datei in 'dist/index.html'
write_file('dist/index.html', $html);
