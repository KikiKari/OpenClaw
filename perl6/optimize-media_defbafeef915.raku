#!/usr/bin/env raku
# abstraction-provenance: {"artifact_sha256": "ea7b774c6a8d6c18a1e12f1f67be50641548242e0c1c379e985f5c754b008115", "source_sha256": "01865e120d0e52b50fea21a5f976ac63af413e6829f861a5d31d7898bd4dbaf4", "target_language": "perl6"}
# optimize-media.mjs — portiert nach perl6
# Quelle: javascript, Onboarding@main:scripts/optimize-media.mjs
# Erzeugt: 2027-01-02 durch ABSTRACTIONS_MANAGER.py

use v6;

# Verzeichnis ../public/media/ relativ zur Skriptdatei
my $directory = $*PROGRAM.absolute.IO.parent.parent.add('public', 'media');

for $directory.dir -> $file {
    next unless $file.extension eq 'png';
    my $stem = $file.basename.subst(/\.png$/, '');
    my $webp = $directory.add("$stem.webp");
    my $avif = $directory.add("$stem.avif");
    run 'cwebp', '-quiet', '-q', '84', $file.Str, '-o', $webp.Str;
    run 'avifenc', '-q', '58', $file.Str, $avif.Str;
}

say "WebP- und AVIF-Derivate erzeugt.";
